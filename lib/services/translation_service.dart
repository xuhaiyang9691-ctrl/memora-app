import 'dart:convert';

import 'package:http/http.dart' as http;

import 'word_pool_service.dart';

/// 翻译引擎工作模式
enum TranslateEngineMode {
  auto('智能（在线优先）'),
  online('仅在线翻译'),
  offline('仅离线翻译');

  final String label;
  const TranslateEngineMode(this.label);
}

/// 翻译支持语种
enum TranslateLang {
  auto('auto', '自动检测', 'en-US', 'en_US'),
  zh('zh-CN', '中文', 'zh-CN', 'zh_CN'),
  en('en', '英语', 'en-US', 'en_US'),
  ja('ja', '日语', 'ja-JP', 'ja_JP'),
  fr('fr', '法语', 'fr-FR', 'fr_FR'),
  es('es', '西班牙语', 'es-ES', 'es_ES');

  final String code;
  final String label;
  final String ttsLocale;
  final String sttLocale;

  const TranslateLang(this.code, this.label, this.ttsLocale, this.sttLocale);
}

/// 逐词离线拆解对照项（方便用户把翻译出的生词直接收藏）
class WordBreakdownItem {
  final String source;
  final String meaning;
  final String phonetic;

  const WordBreakdownItem({
    required this.source,
    required this.meaning,
    this.phonetic = '',
  });
}

/// 翻译结果
class TranslationResult {
  final String sourceText;
  final String translatedText;
  final TranslateLang sourceLang;
  final TranslateLang targetLang;

  /// 实际使用的引擎标签（如「在线翻译」「本地离线词典引擎」）
  final String engineUsed;
  final bool isOffline;
  final List<WordBreakdownItem> breakdowns;

  const TranslationResult({
    required this.sourceText,
    required this.translatedText,
    required this.sourceLang,
    required this.targetLang,
    required this.engineUsed,
    required this.isOffline,
    this.breakdowns = const [],
  });
}

/// 双模翻译服务（在线高精多线路容灾 + 10,000 词本地离线词典断网翻译）
class TranslationService {
  final http.Client _client;
  final WordPoolService _wordPool;

  Map<String, WordPoolEntry>? _enToZh;
  Map<String, WordPoolEntry>? _jaToZh;
  Map<String, WordPoolEntry>? _zhToEn;
  Map<String, WordPoolEntry>? _zhToJa;

  TranslationService({
    http.Client? client,
    WordPoolService? wordPool,
  })  : _client = client ?? http.Client(),
        _wordPool = wordPool ?? WordPoolService();

  /// 自动检测源文本语种
  static TranslateLang detectLanguage(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return TranslateLang.en;
    if (RegExp(r'[\u3040-\u30ff]').hasMatch(trimmed)) {
      return TranslateLang.ja;
    }
    if (RegExp(r'[\u4e00-\u9fff]').hasMatch(trimmed)) {
      return TranslateLang.zh;
    }
    return TranslateLang.en;
  }

  /// 执行翻译（自动根据 mode 在在线/离线间切换）
  Future<TranslationResult> translate({
    required String text,
    required TranslateLang from,
    required TranslateLang to,
    required TranslateEngineMode mode,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      throw const FormatException('请输入需要翻译的内容');
    }

    final resolvedFrom = from == TranslateLang.auto
        ? detectLanguage(cleaned)
        : from;
    final resolvedTo = to == TranslateLang.auto
        ? (resolvedFrom == TranslateLang.zh ? TranslateLang.en : TranslateLang.zh)
        : to;

    if (resolvedFrom == resolvedTo) {
      return TranslationResult(
        sourceText: cleaned,
        translatedText: cleaned,
        sourceLang: resolvedFrom,
        targetLang: resolvedTo,
        engineUsed: '原语种一致',
        isOffline: true,
      );
    }

    if (mode == TranslateEngineMode.offline) {
      return _translateOffline(cleaned, resolvedFrom, resolvedTo);
    }

    // 在线优先模式 / 仅在线模式
    try {
      final onlineText = await _translateOnline(cleaned, resolvedFrom, resolvedTo);
      final breakdowns = await _extractOfflineBreakdowns(cleaned, resolvedFrom);
      return TranslationResult(
        sourceText: cleaned,
        translatedText: onlineText,
        sourceLang: resolvedFrom,
        targetLang: resolvedTo,
        engineUsed: '在线翻译引擎',
        isOffline: false,
        breakdowns: breakdowns,
      );
    } catch (e) {
      if (mode == TranslateEngineMode.online) {
        throw FormatException('在线翻译暂时不可用，可切换为「智能」或「离线」模式重试（$e）');
      }
      // 智能模式：断网/超时无缝回退到本地离线词典翻译
      final offlineRes = await _translateOffline(cleaned, resolvedFrom, resolvedTo);
      return TranslationResult(
        sourceText: offlineRes.sourceText,
        translatedText: offlineRes.translatedText,
        sourceLang: offlineRes.sourceLang,
        targetLang: offlineRes.targetLang,
        engineUsed: '网络不可用 · 已自动切换本地离线翻译',
        isOffline: true,
        breakdowns: offlineRes.breakdowns,
      );
    }
  }

  Future<String> _translateOnline(
    String text,
    TranslateLang from,
    TranslateLang to,
  ) async {
    // 线路 1：MyMemory 公共免费翻译接口（国内直连稳定、免 Key）
    try {
      final uri = Uri.https('api.mymemory.translated.net', '/get', {
        'q': text,
        'langpair': '${from.code}|${to.code}',
      });
      final resp = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes))
            as Map<String, dynamic>;
        final data = decoded['responseData'] as Map<String, dynamic>?;
        final translated = data?['translatedText']?.toString().trim() ?? '';
        if (translated.isNotEmpty &&
            !translated.toUpperCase().contains('MYMEMORY WARNING')) {
          return translated;
        }
      }
    } catch (_) {
      // 回退到线路 2
    }

    // 线路 2：Google Translate 公共端点
    final gUri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': from.code,
      'tl': to.code,
      'dt': 't',
      'q': text,
    });
    final gResp = await _client.get(gUri).timeout(const Duration(seconds: 8));
    if (gResp.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(gResp.bodyBytes)) as List<dynamic>;
      final sentences = decoded.first as List<dynamic>;
      final buffer = StringBuffer();
      for (final seg in sentences) {
        if (seg is List && seg.isNotEmpty && seg.first != null) {
          buffer.write(seg.first.toString());
        }
      }
      final result = buffer.toString().trim();
      if (result.isNotEmpty) return result;
    }

    throw const FormatException('在线翻译节点响应超时');
  }

  /// 初始化离线双语索引（基于内置 10,000+ 英语/词组/日语词池）
  Future<void> _ensureOfflineIndex() async {
    if (_enToZh != null) return;
    final enMap = <String, WordPoolEntry>{};
    final jaMap = <String, WordPoolEntry>{};
    final zhEn = <String, WordPoolEntry>{};
    final zhJa = <String, WordPoolEntry>{};

    // 常用高频功能词离线补齐，大幅提升英文整句断网可读性
    const coreFuncWords = <String, String>{
      'i': '我', 'you': '你', 'he': '他', 'she': '她', 'it': '它', 'we': '我们',
      'they': '他们', 'me': '我', 'my': '我的', 'your': '你的', 'his': '他的',
      'her': '她的', 'our': '我们的', 'their': '他们的', 'this': '这', 'that': '那',
      'these': '这些', 'those': '那些', 'am': '是', 'is': '是', 'are': '是',
      'was': '曾是', 'were': '曾是', 'be': '成为', 'have': '有', 'has': '有',
      'had': '曾有', 'do': '做', 'does': '做', 'did': '做了', 'will': '将',
      'would': '会', 'can': '能', 'could': '可以', 'should': '应该', 'must': '必须',
      'not': '不', 'no': '不', 'yes': '是', 'and': '和', 'or': '或', 'but': '但是',
      'if': '如果', 'because': '因为', 'so': '所以', 'for': '为了', 'with': '与',
      'without': '没有', 'in': '在…里', 'on': '在…上', 'at': '在', 'to': '到',
      'from': '从', 'of': '的', 'by': '通过', 'about': '关于', 'very': '非常',
      'really': '真的', 'today': '今天', 'tomorrow': '明天', 'yesterday': '昨天',
      'every': '每个', 'day': '天', 'good': '好', 'new': '新', 'time': '时间',
      'want': '想要', 'need': '需要', 'like': '喜欢', 'love': '爱', 'learn': '学习',
      'study': '学习', 'word': '单词', 'words': '单词', 'english': '英语',
      'japanese': '日语', 'chinese': '中文', 'thank': '谢谢', 'thanks': '谢谢',
      'hello': '你好', 'please': '请', 'sorry': '抱歉', 'help': '帮助',
    };
    coreFuncWords.forEach((k, v) {
      enMap[k] = WordPoolEntry(word: k, phonetic: '', partOfSpeech: '', meaning: v);
      zhEn.putIfAbsent(v, () => enMap[k]!);
    });

    try {
      final pools = await Future.wait([
        _wordPool.loadPool(WordPoolService.english6000Asset),
        _wordPool.loadPool(WordPoolService.englishPhrasesAsset),
        _wordPool.loadPool(WordPoolService.japaneseCommonAsset),
      ]);

      for (final e in [...pools[1], ...pools[0]]) {
        final k = e.word.trim().toLowerCase();
        enMap[k] = e;
        for (final part in _splitChineseGlosses(e.meaning)) {
          zhEn.putIfAbsent(part, () => e);
        }
      }
      for (final e in pools[2]) {
        final k = e.word.trim();
        jaMap[k] = e;
        if (e.phonetic.contains('·')) {
          final kana = e.phonetic.split('·').first.trim();
          if (kana.isNotEmpty) jaMap.putIfAbsent(kana, () => e);
        }
        for (final part in _splitChineseGlosses(e.meaning)) {
          zhJa.putIfAbsent(part, () => e);
        }
      }
    } catch (_) {
      // 使用内置基础映射兜底
    }

    _enToZh = enMap;
    _jaToZh = jaMap;
    _zhToEn = zhEn;
    _zhToJa = zhJa;
  }

  List<String> _splitChineseGlosses(String meaning) {
    final cleaned = meaning
        .replaceAll(RegExp(r'^[a-z]{1,5}\.\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'（[^）]*）|\([^)]*\)'), '');
    return cleaned
        .split(RegExp(r'[；;，,、/]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s.length <= 12)
        .toList();
  }

  String _shortGloss(String meaning) {
    final parts = _splitChineseGlosses(meaning);
    return parts.isNotEmpty ? parts.first : meaning;
  }

  WordPoolEntry? _lookupEnglishOffline(String rawToken) {
    final map = _enToZh!;
    final w = rawToken.toLowerCase();
    if (map.containsKey(w)) return map[w];
    if (w.endsWith('ies') && w.length > 4) {
      final base = '${w.substring(0, w.length - 3)}y';
      if (map.containsKey(base)) return map[base];
    }
    if (w.endsWith('es') && w.length > 3) {
      final base = w.substring(0, w.length - 2);
      if (map.containsKey(base)) return map[base];
    }
    if (w.endsWith('s') && w.length > 3) {
      final base = w.substring(0, w.length - 1);
      if (map.containsKey(base)) return map[base];
    }
    if (w.endsWith('ed') && w.length > 4) {
      final b1 = w.substring(0, w.length - 2);
      final b2 = w.substring(0, w.length - 1);
      if (map.containsKey(b1)) return map[b1];
      if (map.containsKey(b2)) return map[b2];
    }
    if (w.endsWith('ing') && w.length > 5) {
      final b1 = w.substring(0, w.length - 3);
      final b2 = '${b1}e';
      if (map.containsKey(b1)) return map[b1];
      if (map.containsKey(b2)) return map[b2];
    }
    return null;
  }

  Future<List<WordBreakdownItem>> _extractOfflineBreakdowns(
    String text,
    TranslateLang from,
  ) async {
    await _ensureOfflineIndex();
    final items = <WordBreakdownItem>[];
    final seen = <String>{};

    if (from == TranslateLang.en) {
      final words = RegExp(r"[A-Za-z][A-Za-z'-]*")
          .allMatches(text)
          .map((m) => m.group(0)!)
          .toList();
      int i = 0;
      while (i < words.length && items.length < 12) {
        // 先尝试 3 词与 2 词短语最长匹配
        WordPoolEntry? phraseHit;
        int matchedLen = 1;
        for (int len = 3; len >= 2; len--) {
          if (i + len <= words.length) {
            final cand = words.sublist(i, i + len).join(' ').toLowerCase();
            if (_enToZh!.containsKey(cand)) {
              phraseHit = _enToZh![cand];
              matchedLen = len;
              break;
            }
          }
        }
        if (phraseHit != null) {
          final k = phraseHit.word.toLowerCase();
          if (seen.add(k)) {
            items.add(
              WordBreakdownItem(
                source: phraseHit.word,
                meaning: phraseHit.meaning,
                phonetic: phraseHit.phonetic,
              ),
            );
          }
          i += matchedLen;
          continue;
        }
        final hit = _lookupEnglishOffline(words[i]);
        if (hit != null && hit.word.length >= 3 && seen.add(hit.word.toLowerCase())) {
          items.add(
            WordBreakdownItem(
              source: hit.word,
              meaning: hit.meaning,
              phonetic: hit.phonetic,
            ),
          );
        }
        i += 1;
      }
    }
    return items;
  }

  Future<TranslationResult> _translateOffline(
    String text,
    TranslateLang from,
    TranslateLang to,
  ) async {
    await _ensureOfflineIndex();
    final breakdowns = <WordBreakdownItem>[];

    // 1. 英 -> 中离线翻译（支持词组最长匹配 + 词形还原 + 整句逐段译）
    if (from == TranslateLang.en && to == TranslateLang.zh) {
      final direct = _lookupEnglishOffline(text.trim());
      if (direct != null) {
        return TranslationResult(
          sourceText: text,
          translatedText: direct.meaning,
          sourceLang: from,
          targetLang: to,
          engineUsed: '本地 10,000 词离线词典引擎',
          isOffline: true,
          breakdowns: [
            WordBreakdownItem(
              source: direct.word,
              meaning: direct.meaning,
              phonetic: direct.phonetic,
            ),
          ],
        );
      }

      final words = RegExp(r"[A-Za-z][A-Za-z'-]*")
          .allMatches(text)
          .map((m) => m.group(0)!)
          .toList();
      final parts = <String>[];
      int i = 0;
      while (i < words.length) {
        WordPoolEntry? phraseHit;
        int matchedLen = 1;
        for (int len = 3; len >= 2; len--) {
          if (i + len <= words.length) {
            final cand = words.sublist(i, i + len).join(' ').toLowerCase();
            if (_enToZh!.containsKey(cand)) {
              phraseHit = _enToZh![cand];
              matchedLen = len;
              break;
            }
          }
        }
        if (phraseHit != null) {
          parts.add(_shortGloss(phraseHit.meaning));
          breakdowns.add(
            WordBreakdownItem(
              source: phraseHit.word,
              meaning: phraseHit.meaning,
              phonetic: phraseHit.phonetic,
            ),
          );
          i += matchedLen;
          continue;
        }
        final hit = _lookupEnglishOffline(words[i]);
        if (hit != null) {
          parts.add(_shortGloss(hit.meaning));
          if (hit.word.length >= 3) {
            breakdowns.add(
              WordBreakdownItem(
                source: hit.word,
                meaning: hit.meaning,
                phonetic: hit.phonetic,
              ),
            );
          }
        } else {
          parts.add(words[i]);
        }
        i += 1;
      }

      return TranslationResult(
        sourceText: text,
        translatedText: parts.isEmpty ? '离线词库未收录该内容，请联网使用在线翻译' : parts.join(' '),
        sourceLang: from,
        targetLang: to,
        engineUsed: '本地 10,000 词离线词典引擎',
        isOffline: true,
        breakdowns: breakdowns,
      );
    }

    // 2. 中 -> 英离线翻译
    if (from == TranslateLang.zh && to == TranslateLang.en) {
      final exact = _zhToEn![text.trim()];
      if (exact != null) {
        return TranslationResult(
          sourceText: text,
          translatedText: exact.word,
          sourceLang: from,
          targetLang: to,
          engineUsed: '本地 10,000 词离线词典引擎',
          isOffline: true,
          breakdowns: [
            WordBreakdownItem(
              source: exact.word,
              meaning: exact.meaning,
              phonetic: exact.phonetic,
            ),
          ],
        );
      }
      // 模糊匹配中文子串
      final hits = _enToZh!.values
          .where((e) => e.meaning.contains(text.trim()))
          .take(5)
          .toList();
      if (hits.isNotEmpty) {
        return TranslationResult(
          sourceText: text,
          translatedText: hits.map((e) => e.word).join(' / '),
          sourceLang: from,
          targetLang: to,
          engineUsed: '本地 10,000 词离线词典引擎',
          isOffline: true,
          breakdowns: hits
              .map(
                (e) => WordBreakdownItem(
                  source: e.word,
                  meaning: e.meaning,
                  phonetic: e.phonetic,
                ),
              )
              .toList(),
        );
      }
    }

    // 3. 日 -> 中 / 中 -> 日离线翻译
    if (from == TranslateLang.ja && to == TranslateLang.zh) {
      final exact = _jaToZh![text.trim()];
      if (exact != null) {
        return TranslationResult(
          sourceText: text,
          translatedText: exact.meaning,
          sourceLang: from,
          targetLang: to,
          engineUsed: '本地 3,000 日语离线词典引擎',
          isOffline: true,
          breakdowns: [
            WordBreakdownItem(
              source: exact.word,
              meaning: exact.meaning,
              phonetic: exact.phonetic,
            ),
          ],
        );
      }
      // 扫描句子里出现的日语词条
      final found = <WordPoolEntry>[];
      for (final entry in _jaToZh!.values) {
        if (entry.word.length >= 2 && text.contains(entry.word)) {
          found.add(entry);
          if (found.length >= 8) break;
        }
      }
      if (found.isNotEmpty) {
        return TranslationResult(
          sourceText: text,
          translatedText: found.map((e) => '${e.word}(${_shortGloss(e.meaning)})').join(' · '),
          sourceLang: from,
          targetLang: to,
          engineUsed: '本地 3,000 日语离线词典引擎',
          isOffline: true,
          breakdowns: found
              .map(
                (e) => WordBreakdownItem(
                  source: e.word,
                  meaning: e.meaning,
                  phonetic: e.phonetic,
                ),
              )
              .toList(),
        );
      }
    }

    if (from == TranslateLang.zh && to == TranslateLang.ja) {
      final exact = _zhToJa![text.trim()];
      if (exact != null) {
        return TranslationResult(
          sourceText: text,
          translatedText: '${exact.word}（${exact.phonetic}）',
          sourceLang: from,
          targetLang: to,
          engineUsed: '本地 3,000 日语离线词典引擎',
          isOffline: true,
          breakdowns: [
            WordBreakdownItem(
              source: exact.word,
              meaning: exact.meaning,
              phonetic: exact.phonetic,
            ),
          ],
        );
      }
    }

    return TranslationResult(
      sourceText: text,
      translatedText: '离线词典未收录该长句或语种，请联网切换「智能/在线」模式进行整句翻译。',
      sourceLang: from,
      targetLang: to,
      engineUsed: '本地离线词典引擎',
      isOffline: true,
    );
  }
}
