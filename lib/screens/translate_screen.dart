import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../services/ocr_service.dart';
import '../services/translation_service.dart';
import '../services/voice_input_service.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/app_refresh_wrapper.dart';
import 'ai_settings_screen.dart';

/// 多模态翻译页面（离线 + 在线双模引擎：支持文本翻译、拍照 OCR 翻译、语音实时翻译）
class TranslateScreen extends StatefulWidget {
  const TranslateScreen({super.key});

  @override
  State<TranslateScreen> createState() => _TranslateScreenState();
}

class _TranslateScreenState extends State<TranslateScreen> {
  final _inputCtrl = TextEditingController();
  final _ocrService = OcrService();
  final _voiceService = VoiceInputService();
  TranslationService? _translator;

  TranslateLang _sourceLang = TranslateLang.auto;
  TranslateLang _targetLang = TranslateLang.zh;
  TranslateEngineMode _mode = TranslateEngineMode.auto;
  bool _useGeminiPro = false;

  bool _isTranslating = false;
  bool _isOcrBusy = false;
  bool _isListening = false;
  bool _autoSpeakResult = true;
  String? _errorMsg;
  TranslationResult? _result;
  AiGrammarTranslation? _geminiDetail;
  final List<TranslationResult> _history = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _translator ??= TranslationService(
      wordPool: AppScope.read(context).wordPool,
    );
  }

  @override
  void dispose() {
    _voiceService.stop();
    _inputCtrl.dispose();
    super.dispose();
  }

  void _swapLanguages() {
    setState(() {
      if (_sourceLang == TranslateLang.auto) {
        final detected = _result?.sourceLang ?? TranslateLang.en;
        _sourceLang = _targetLang;
        _targetLang = detected == _targetLang ? TranslateLang.en : detected;
      } else {
        final tmp = _sourceLang;
        _sourceLang = _targetLang;
        _targetLang = tmp;
      }
      if (_result != null) {
        _inputCtrl.text = _result!.translatedText;
      }
    });
  }

  Future<void> _doTranslate({bool speakAfter = false}) async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _translator == null) return;

    setState(() {
      _isTranslating = true;
      _errorMsg = null;
      _geminiDetail = null;
    });

    try {
      TranslationResult res;
      AiGrammarTranslation? aiDetail;
      final store = AppScope.read(context);

      if (_useGeminiPro) {
        if (!store.aiConfig.isConfigured) {
          throw const FormatException(
            '请先点右上角「Gemini AI 设置」填写免费 API Key，或切回智能双模翻译',
          );
        }
        final resolvedFrom = _sourceLang == TranslateLang.auto
            ? TranslationService.detectLanguage(text)
            : _sourceLang;
        final resolvedTo = _targetLang == TranslateLang.auto
            ? (resolvedFrom == TranslateLang.zh
                ? TranslateLang.en
                : TranslateLang.zh)
            : _targetLang;
        aiDetail = await store.gemini.translateWithGrammar(
          config: store.aiConfig,
          text: text,
          from: resolvedFrom,
          to: resolvedTo,
        );
        res = TranslationResult(
          sourceText: text,
          translatedText: aiDetail.translatedText,
          sourceLang: resolvedFrom,
          targetLang: resolvedTo,
          engineUsed: '✨ Gemini 精翻 · ${store.aiConfig.model}',
          isOffline: false,
          breakdowns: aiDetail.keyVocab
              .map(
                (v) => WordBreakdownItem(
                  source: v.word,
                  meaning: v.meaning,
                  phonetic: v.phonetic,
                ),
              )
              .toList(),
        );
      } else {
        res = await _translator!.translate(
          text: text,
          from: _sourceLang,
          to: _targetLang,
          mode: _mode,
        );
      }
      if (!mounted) return;
      setState(() {
        _result = res;
        _geminiDetail = aiDetail;
        _history.removeWhere(
          (e) =>
              e.sourceText == res.sourceText &&
              e.targetLang == res.targetLang,
        );
        _history.insert(0, res);
        if (_history.length > 20) _history.removeLast();
      });
      if (speakAfter && _autoSpeakResult) {
        await AppScope.read(context).speakText(
          res.translatedText,
          locale: res.targetLang.ttsLocale,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.toString().replaceFirst('FormatException: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isTranslating = false);
    }
  }

  /// 拍照 / 相册选图 OCR 识别并自动翻译
  Future<void> _runPhotoTranslate(ImageSource source) async {
    setState(() {
      _isOcrBusy = true;
      _errorMsg = null;
    });

    try {
      final langCode = _sourceLang == TranslateLang.auto
          ? 'en'
          : _sourceLang.code;
      final recognized = await _ocrService.pickAndRecognize(
        source: source,
        langCode: langCode,
      );
      if (recognized == null) return;
      if (!mounted) return;

      _inputCtrl.text = recognized.text;
      await _doTranslate();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已识别图片文字并完成翻译，可在输入框微调文字')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMsg =
              '拍照识别提示：${e.toString().replaceFirst('FormatException: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _isOcrBusy = false);
    }
  }

  /// 语音实时识别 + 边说边译
  Future<void> _toggleVoiceTranslate() async {
    if (_isListening) {
      await _voiceService.stop();
      if (mounted) {
        setState(() => _isListening = false);
        if (_inputCtrl.text.trim().isNotEmpty) {
          await _doTranslate(speakAfter: true);
        }
      }
      return;
    }

    setState(() => _errorMsg = null);
    final sttLocale = _sourceLang == TranslateLang.auto
        ? (_targetLang == TranslateLang.zh ? 'en_US' : 'zh_CN')
        : _sourceLang.sttLocale;

    final started = await _voiceService.startListening(
      localeId: sttLocale,
      onResult: (words, isFinal) {
        if (!mounted) return;
        setState(() {
          _inputCtrl.text = words;
          _inputCtrl.selection = TextSelection.collapsed(offset: words.length);
        });
        if (isFinal && words.trim().isNotEmpty) {
          setState(() => _isListening = false);
          _doTranslate(speakAfter: true);
        }
      },
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _isListening = false);
        }
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _isListening = false;
          _errorMsg = '语音识别提示：$err（请确认已授予麦克风权限）';
        });
      },
    );

    if (mounted) {
      if (started) {
        setState(() => _isListening = true);
      } else {
        setState(() {
          _errorMsg = '当前设备暂不支持语音识别或未授予麦克风权限。';
        });
      }
    }
  }

  /// 将翻译结果或拆解生词一键收藏为背单词卡片
  Future<void> _saveAsFlashcard({
    required String word,
    required String meaning,
    String phonetic = '',
  }) async {
    final store = AppScope.read(context);
    if (store.decks.isEmpty) {
      await store.addDeck(
        name: '翻译生词本',
        description: '从翻译页一键收藏的单词与短句',
        language: DeckLanguage.english,
        category: DeckCategory.custom,
        colorValue: 0xFF4F46E5,
      );
    }
    final targetDeckId = store.decks.first.id;
    final card = await store.addCard(
      deckId: targetDeckId,
      word: word,
      phonetic: phonetic,
      meaning: meaning,
      tags: const ['翻译收藏'],
    );
    await store.toggleStar(card.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将“$word”加入词库并收藏至生词本')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.read(context);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('离线 / 在线翻译'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                if (!store.aiConfig.isConfigured && !_useGeminiPro) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AiSettingsScreen(),
                    ),
                  );
                  return;
                }
                setState(() => _useGeminiPro = !_useGeminiPro);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _useGeminiPro
                      ? AppTheme.seedColor
                      : cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _useGeminiPro
                        ? AppTheme.seedColor
                        : cs.outlineVariant,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 14,
                      color: _useGeminiPro ? Colors.white : cs.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Gemini精翻',
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _useGeminiPro ? Colors.white : cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PopupMenuButton<TranslateEngineMode>(
              initialValue: _mode,
              onSelected: (m) => setState(() {
                _useGeminiPro = false;
                _mode = m;
              }),
              itemBuilder: (_) => TranslateEngineMode.values
                  .map(
                    (m) => PopupMenuItem(
                      value: m,
                      child: Row(
                        children: [
                          Icon(
                            m == TranslateEngineMode.offline
                                ? Icons.airplanemode_active_rounded
                                : (m == TranslateEngineMode.online
                                    ? Icons.cloud_outlined
                                    : Icons.auto_awesome_rounded),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(m.label),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _mode == TranslateEngineMode.offline
                          ? Icons.offline_bolt_rounded
                          : Icons.translate_rounded,
                      size: 15,
                      color: cs.onPrimaryContainer,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _mode == TranslateEngineMode.auto
                          ? '智能双模'
                          : (_mode == TranslateEngineMode.offline
                              ? '离线模式'
                              : '在线模式'),
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => triggerAppPullRefresh(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
          children: [
          // 1. 源语种 <-> 目标语种选择条
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<TranslateLang>(
                        isExpanded: true,
                        value: _sourceLang,
                        items: TranslateLang.values
                            .map(
                              (l) => DropdownMenuItem(
                                value: l,
                                child: Text(
                                  l.label,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _sourceLang = v);
                        },
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '互换语种',
                    onPressed: _swapLanguages,
                    icon: const Icon(Icons.swap_horiz_rounded),
                  ),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<TranslateLang>(
                        isExpanded: true,
                        value: _targetLang,
                        items: TranslateLang.values
                            .where((l) => l != TranslateLang.auto)
                            .map(
                              (l) => DropdownMenuItem(
                                value: l,
                                child: Text(
                                  l.label,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _targetLang = v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 2. 文本输入 + 拍照 OCR + 实时语音三大入口
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _inputCtrl,
                    maxLines: 4,
                    minLines: 3,
                    decoration: InputDecoration(
                      hintText: _isListening
                          ? '正在聆听你的语音，请开始说话...'
                          : '输入文本，或点击下方「拍照翻译 / 语音实时翻译」...',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                    ),
                  ),
                  const Divider(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // 拍照翻译（手机直接调相机，Web 提示或选本地图）
                      if (!kIsWeb)
                        OutlinedButton.icon(
                          onPressed: _isOcrBusy
                              ? null
                              : () => _runPhotoTranslate(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined, size: 18),
                          label: const Text('拍照翻译'),
                        ),
                      OutlinedButton.icon(
                        onPressed: _isOcrBusy
                            ? null
                            : () => _runPhotoTranslate(ImageSource.gallery),
                        icon: _isOcrBusy
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.image_search_rounded, size: 18),
                        label: const Text(kIsWeb ? '图片识别翻译' : '相册识别'),
                      ),
                      // 语音实时翻译按钮
                      FilledButton.tonalIcon(
                        onPressed: _toggleVoiceTranslate,
                        style: _isListening
                            ? FilledButton.styleFrom(
                                backgroundColor:
                                    AppTheme.dangerColor.withAlpha(36),
                                foregroundColor: AppTheme.dangerColor,
                              )
                            : null,
                        icon: Icon(
                          _isListening
                              ? Icons.stop_circle_rounded
                              : Icons.mic_rounded,
                          size: 18,
                        ),
                        label: Text(_isListening ? '停止聆听并翻译' : '语音实时翻译'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final clip = await Clipboard.getData('text/plain');
                          if (clip?.text != null &&
                              clip!.text!.trim().isNotEmpty) {
                            setState(() => _inputCtrl.text = clip.text!.trim());
                          }
                        },
                        icon: const Icon(Icons.content_paste_rounded, size: 16),
                        label: const Text('粘贴'),
                      ),
                      if (_inputCtrl.text.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            _inputCtrl.clear();
                            setState(() {
                              _result = null;
                              _errorMsg = null;
                            });
                          },
                          child: const Text('清空'),
                        ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _isTranslating ? null : () => _doTranslate(),
                        icon: _isTranslating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.translate_rounded, size: 18),
                        label: const Text('立即翻译'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 语音译文自动朗读小开关
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            dense: true,
            title: const Text(
              '语音翻译完成后自动朗读译文',
              style: TextStyle(fontSize: 13),
            ),
            value: _autoSpeakResult,
            onChanged: (v) => setState(() => _autoSpeakResult = v),
          ),

          if (_errorMsg != null) ...[
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _errorMsg!,
                  style: TextStyle(
                    color: cs.onErrorContainer,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 3. 翻译结果卡片 + 词汇拆解一键收藏
          if (_result != null) ...[
            Card(
              color: cs.primaryContainer.withAlpha(85),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (_result!.isOffline
                                    ? AppTheme.seedColor
                                    : AppTheme.successColor)
                                .withAlpha(28),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _result!.engineUsed,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _result!.isOffline
                                  ? AppTheme.seedColor
                                  : AppTheme.successColor,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '朗读译文',
                              icon: const Icon(Icons.volume_up_rounded),
                              onPressed: () => store.speakText(
                                _result!.translatedText,
                                locale: _result!.targetLang.ttsLocale,
                              ),
                            ),
                            IconButton(
                              tooltip: '复制译文',
                              icon: const Icon(Icons.copy_rounded, size: 20),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: _result!.translatedText),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('译文已复制')),
                                  );
                                }
                              },
                            ),
                            IconButton(
                              tooltip: '存为单词卡片',
                              icon: const Icon(
                                Icons.bookmark_add_outlined,
                                size: 21,
                              ),
                              onPressed: () {
                                final isSourceZh =
                                    _result!.sourceLang == TranslateLang.zh;
                                _saveAsFlashcard(
                                  word: isSourceZh
                                      ? _result!.translatedText
                                      : _result!.sourceText,
                                  meaning: isSourceZh
                                      ? _result!.sourceText
                                      : _result!.translatedText,
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      _result!.translatedText,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                    if (_geminiDetail != null &&
                        (_geminiDetail!.grammarNotes.isNotEmpty ||
                            _geminiDetail!.nativeAlternatives.isNotEmpty)) ...[
                      const Divider(height: 22),
                      if (_geminiDetail!.grammarNotes.isNotEmpty) ...[
                        Text(
                          '✨ Gemini 语法与句型精讲',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ..._geminiDetail!.grammarNotes.map(
                          (g) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $g',
                              style: const TextStyle(fontSize: 13, height: 1.45),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (_geminiDetail!.nativeAlternatives.isNotEmpty) ...[
                        const Text(
                          '🗣️ 更地道的母语替代表达',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.successColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ..._geminiDetail!.nativeAlternatives.map(
                          (alt) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $alt',
                              style: const TextStyle(fontSize: 13, height: 1.45),
                            ),
                          ),
                        ),
                      ],
                    ],
                    if (_result!.breakdowns.isNotEmpty) ...[
                      const Divider(height: 22),
                      Text(
                        '句中核心词汇（点击即可收藏进生词本）',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _result!.breakdowns.map((b) {
                          return Material(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _saveAsFlashcard(
                                word: b.source,
                                meaning: b.meaning,
                                phonetic: b.phonetic,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: cs.outlineVariant),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add_rounded,
                                        size: 14, color: cs.primary),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${b.source} · ${b.meaning}',
                                      softWrap: false,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 4. 翻译历史
          if (_history.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '翻译历史 (${_history.length})',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _history.clear()),
                  child: const Text('清空'),
                ),
              ],
            ),
            ..._history.take(8).map(
                  (item) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      title: Text(
                        item.sourceText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        item.translatedText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Icon(
                        item.isOffline
                            ? Icons.offline_bolt_outlined
                            : Icons.cloud_done_outlined,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                      onTap: () {
                        setState(() {
                          _inputCtrl.text = item.sourceText;
                          _result = item;
                        });
                      },
                    ),
                  ),
                ),
          ],
        ],
        ),
      ),
    );
  }
}
