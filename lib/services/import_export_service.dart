import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/study_stats.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../utils/csv_codec.dart';

/// 解析导入后的结构化结果
class ImportPayload {
  final List<VocabDeck> decks;
  final List<VocabCard> cards;
  final Map<String, DailyStudyStat>? stats;
  final String summary;

  const ImportPayload({
    required this.decks,
    required this.cards,
    this.stats,
    required this.summary,
  });
}

/// 词库与卡片的 JSON / CSV 导入导出服务
class ImportExportService {
  static const List<String> csvHeaders = [
    'word',
    'phonetic',
    'partOfSpeech',
    'meaning',
    'example',
    'exampleTranslation',
    'note',
    'tags',
  ];

  /// 导出单个词库为格式化 JSON 字符串
  static String exportDeckToJson(VocabDeck deck, List<VocabCard> cards) {
    final payload = {
      'format': 'vocab_deck_v1',
      'exportedAt': DateTime.now().toIso8601String(),
      'deck': deck.toJson(),
      'cards': cards.map((c) => c.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 导出全量应用备份为 JSON 字符串
  static String exportFullBackupToJson({
    required List<VocabDeck> decks,
    required List<VocabCard> cards,
    required Map<String, DailyStudyStat> stats,
  }) {
    final payload = {
      'format': 'vocab_deck_backup_v1',
      'exportedAt': DateTime.now().toIso8601String(),
      'decks': decks.map((d) => d.toJson()).toList(),
      'cards': cards.map((c) => c.toJson()).toList(),
      'stats': stats.map((k, v) => MapEntry(k, v.toJson())),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 导出卡片列表为标准 CSV 字符串
  static String exportCardsToCsv(List<VocabCard> cards) {
    final rows = <List<String>>[
      csvHeaders,
      ...cards.map(
        (c) => [
          c.word,
          c.phonetic,
          c.partOfSpeech,
          c.meaning,
          c.example,
          c.exampleTranslation,
          c.note,
          c.tags.join(';'),
        ],
      ),
    ];
    return CsvCodec.encode(rows, includeBom: true);
  }

  /// 提供 CSV 导入示例模板，方便用户参考或批量整理
  static String sampleCsvTemplate() {
    return CsvCodec.encode([
      csvHeaders,
      [
        'serendipity',
        '/ˌserənˈdɪpəti/',
        'n.',
        '意外发现珍奇事物的运气；机缘巧合',
        'Finding that little café in the alley was pure serendipity.',
        '在小巷里偶遇那家咖啡馆纯属意外之喜。',
        '高频文学与雅思词汇',
        '英语;进阶',
      ],
      [
        '一期一会',
        'いちごいちえ · ichigo ichie',
        '名',
        '一生仅有一次的相会（珍惜当下每一次相遇）',
        '茶道では一期一会の心を大切にします。',
        '茶道中十分珍视“一期一会”的心境。',
        '日本文化经典四字熟语',
        '日语;文化',
      ],
    ]);
  }

  /// 自动识别并解析 JSON 或 CSV 文本
  static ImportPayload parseText(
    String rawText, {
    required String targetDeckId,
    String? fallbackDeckName,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('导入内容为空，请粘贴或选择有效的 JSON / CSV 文件。');
    }

    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return _parseJson(trimmed, targetDeckId: targetDeckId);
    }
    return _parseCsv(
      trimmed,
      targetDeckId: targetDeckId,
      fallbackDeckName: fallbackDeckName,
    );
  }

  static ImportPayload _parseJson(
    String rawJson, {
    required String targetDeckId,
  }) {
    final dynamic decoded = jsonDecode(rawJson);
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // 情况 1：纯卡片数组 [ {...}, {...} ]
    if (decoded is List) {
      final cards = _parseCardList(decoded, targetDeckId, nowMs);
      if (cards.isEmpty) {
        throw const FormatException('JSON 数组中未找到包含 word 与 meaning 的有效卡片。');
      }
      return ImportPayload(
        decks: const [],
        cards: cards,
        summary: '解析成功：${cards.length} 张单词卡片',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('不支持的 JSON 结构，请提供对象或卡片数组。');
    }

    // 情况 2：全量备份 { decks: [...], cards: [...], stats: {...} }
    if (decoded['decks'] is List) {
      final decks = (decoded['decks'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(VocabDeck.fromJson)
          .where((d) => d.id.isNotEmpty)
          .toList();
      final cardsRaw = decoded['cards'] as List<dynamic>? ?? const [];
      final cards = _parseCardList(
        cardsRaw,
        decks.isNotEmpty ? decks.first.id : targetDeckId,
        nowMs,
        preserveCardDeckId: true,
      );
      Map<String, DailyStudyStat>? stats;
      if (decoded['stats'] is Map<String, dynamic>) {
        final rawStats = decoded['stats'] as Map<String, dynamic>;
        stats = rawStats.map(
          (k, v) => MapEntry(
            k,
            DailyStudyStat.fromJson(v as Map<String, dynamic>),
          ),
        );
      }
      return ImportPayload(
        decks: decks,
        cards: cards,
        stats: stats,
        summary: '全量备份解析成功：${decks.length} 个词库，${cards.length} 张卡片',
      );
    }

    // 情况 3：单词库导出 { deck: {...}, cards: [...] }
    if (decoded['deck'] is Map<String, dynamic>) {
      final deck = VocabDeck.fromJson(decoded['deck'] as Map<String, dynamic>);
      final effectiveDeckId = deck.id.isNotEmpty
          ? deck.id
          : 'deck_imp_$nowMs';
      final normalizedDeck = deck.copyWith(
        id: effectiveDeckId,
        isBuiltIn: false,
      );
      final cardsRaw = decoded['cards'] as List<dynamic>? ?? const [];
      final cards = _parseCardList(cardsRaw, effectiveDeckId, nowMs);
      return ImportPayload(
        decks: [normalizedDeck],
        cards: cards,
        summary: '词库《${normalizedDeck.name}》解析成功：${cards.length} 张卡片',
      );
    }

    // 情况 4：仅含 cards 字段的对象 { cards: [...] }
    if (decoded['cards'] is List) {
      final cards = _parseCardList(
        decoded['cards'] as List<dynamic>,
        targetDeckId,
        nowMs,
      );
      return ImportPayload(
        decks: const [],
        cards: cards,
        summary: '解析成功：${cards.length} 张单词卡片',
      );
    }

    throw const FormatException('无法识别该 JSON 格式，请参考导出模板。');
  }

  static List<VocabCard> _parseCardList(
    List<dynamic> list,
    String defaultDeckId,
    int baseTimestamp, {
    bool preserveCardDeckId = false,
  }) {
    final result = <VocabCard>[];
    for (int i = 0; i < list.length; i++) {
      final item = list[i];
      if (item is! Map<String, dynamic>) continue;
      final word = (item['word'] ?? item['单词'] ?? '').toString().trim();
      final meaning = (item['meaning'] ?? item['释义'] ?? '').toString().trim();
      if (word.isEmpty || meaning.isEmpty) continue;

      final parsed = VocabCard.fromJson({
        ...item,
        'word': word,
        'meaning': meaning,
      });

      final cardId = parsed.id.isNotEmpty
          ? parsed.id
          : 'card_imp_${baseTimestamp}_$i';
      final deckId = (preserveCardDeckId && parsed.deckId.isNotEmpty)
          ? parsed.deckId
          : defaultDeckId;

      result.add(parsed.copyWith(id: cardId, deckId: deckId));
    }
    return result;
  }

  static ImportPayload _parseCsv(
    String rawCsv, {
    required String targetDeckId,
    String? fallbackDeckName,
  }) {
    final rows = CsvCodec.decode(rawCsv);
    if (rows.isEmpty) {
      throw const FormatException('CSV 内容为空。');
    }

    // 检查第一行是否为表头
    final firstRowLower =
        rows.first.map((e) => e.trim().toLowerCase()).toList();
    final hasHeader = firstRowLower.any(
      (h) =>
          h == 'word' ||
          h == '单词' ||
          h == 'meaning' ||
          h == '释义' ||
          h == 'front',
    );

    Map<String, int> colMap = {};
    int startRow = 0;

    if (hasHeader) {
      startRow = 1;
      for (int i = 0; i < firstRowLower.length; i++) {
        final h = firstRowLower[i];
        if (h == 'word' || h == '单词' || h == 'front') {
          colMap['word'] = i;
        } else if (h == 'phonetic' || h == '音标' || h == '注音' || h == '假名') {
          colMap['phonetic'] = i;
        } else if (h == 'partofspeech' || h == 'pos' || h == '词性') {
          colMap['partOfSpeech'] = i;
        } else if (h == 'meaning' || h == '释义' || h == '中文' || h == 'back') {
          colMap['meaning'] = i;
        } else if (h == 'example' || h == '例句') {
          colMap['example'] = i;
        } else if (h == 'exampletranslation' || h == '例句翻译' || h == '翻译') {
          colMap['exampleTranslation'] = i;
        } else if (h == 'note' || h == '笔记' || h == '助记') {
          colMap['note'] = i;
        } else if (h == 'tags' || h == '标签') {
          colMap['tags'] = i;
        }
      }
    } else {
      // 无表头时的默认列序：
      // 2列: word, meaning
      // 3列: word, phonetic, meaning
      // 4列+: word, phonetic, partOfSpeech, meaning, example, exampleTranslation, note, tags
      final cols = rows.first.length;
      if (cols == 2) {
        colMap = {'word': 0, 'meaning': 1};
      } else if (cols == 3) {
        colMap = {'word': 0, 'phonetic': 1, 'meaning': 2};
      } else {
        colMap = {
          'word': 0,
          'phonetic': 1,
          'partOfSpeech': 2,
          'meaning': 3,
          'example': 4,
          'exampleTranslation': 5,
          'note': 6,
          'tags': 7,
        };
      }
    }

    String readCell(List<String> row, String key) {
      final idx = colMap[key];
      if (idx == null || idx < 0 || idx >= row.length) return '';
      return row[idx].trim();
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cards = <VocabCard>[];

    for (int i = startRow; i < rows.length; i++) {
      final row = rows[i];
      final word = readCell(row, 'word');
      final meaning = readCell(row, 'meaning');
      if (word.isEmpty || meaning.isEmpty) continue;

      final tagsRaw = readCell(row, 'tags');
      final tags = tagsRaw.isEmpty
          ? const <String>[]
          : tagsRaw
              .split(RegExp(r'[;；|/]'))
              .map((t) => t.trim())
              .where((t) => t.isNotEmpty)
              .toList();

      cards.add(
        VocabCard(
          id: 'card_csv_${nowMs}_$i',
          deckId: targetDeckId,
          word: word,
          phonetic: readCell(row, 'phonetic'),
          partOfSpeech: readCell(row, 'partOfSpeech'),
          meaning: meaning,
          example: readCell(row, 'example'),
          exampleTranslation: readCell(row, 'exampleTranslation'),
          note: readCell(row, 'note'),
          tags: tags,
          nextReviewAt: nowMs,
          createdAt: nowMs + i,
        ),
      );
    }

    if (cards.isEmpty) {
      throw const FormatException(
        'CSV 中未解析出有效卡片，请确保每行至少包含“单词”和“释义”两列。',
      );
    }

    final deckHint =
        fallbackDeckName != null ? '到《$fallbackDeckName》' : '';
    return ImportPayload(
      decks: const [],
      cards: cards,
      summary: 'CSV 解析成功：共 ${cards.length} 张卡片$deckHint',
    );
  }

  /// 调用系统文件选择器读取本地 JSON / CSV 文件文本
  static Future<({String fileName, String content})?> pickImportFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json', 'csv', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    String content;
    if (file.bytes != null) {
      content = utf8.decode(file.bytes!, allowMalformed: true);
    } else if (file.path != null) {
      content = await File(file.path!).readAsString();
    } else {
      throw const FormatException('无法读取所选文件内容。');
    }
    return (fileName: file.name, content: content);
  }

  /// 将文本保存为临时文件并唤起系统分享 / 另存为菜单
  static Future<void> shareExportedText({
    required String content,
    required String fileName,
    String? subject,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(content, encoding: utf8);
    await Share.shareXFiles(
      [XFile(file.path)],
      subject: subject ?? 'Memora 词库导出',
    );
  }
}
