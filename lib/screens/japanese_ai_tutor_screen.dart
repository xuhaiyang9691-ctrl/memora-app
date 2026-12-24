import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ai_config.dart';
import '../models/japanese_course.dart';
import '../models/vocab_card.dart';
import '../services/voice_input_service.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import 'ai_settings_screen.dart';

/// 日语 AI 助教 4 大零基础专属模式
enum JaAssistantMode {
  kana('五十音纠音', '针对五十音口型、清/浊/拗/促/长音与易混假名做通俗纠偏与口诀指导'),
  words('200词造句', '围绕用户正在背的200必背词，用礼貌体（です/ます形）造句与互动巩固'),
  dialogue('零基础对话', '模拟日本便利店、餐厅、问路、自我介绍等日常短对话，每句附平假名+罗马音+中文'),
  grammar('助词语法答疑', '用大白话讲解は/が/を/に/で助词、い/な形容词与五段/一段动词变形');

  final String label;
  final String instruction;

  const JaAssistantMode(this.label, this.instruction);
}

/// ✨ 日语专属「AI 助教」多轮对话页（完全独立于英语 AI 外教记录，复用 DeepSeek/Gemini/OpenAI 预设）
class JapaneseAiTutorScreen extends StatefulWidget {
  final JaAssistantMode initialMode;
  final String? initialPrompt;

  const JapaneseAiTutorScreen({
    super.key,
    this.initialMode = JaAssistantMode.words,
    this.initialPrompt,
  });

  @override
  State<JapaneseAiTutorScreen> createState() => _JapaneseAiTutorScreenState();
}

class _JapaneseAiTutorScreenState extends State<JapaneseAiTutorScreen> {
  static const Color _pinePrimary = Color(0xFF2D4F43);
  static const Color _pineLight = Color(0xFFEDF4F0);
  static const Color _sakuraColor = Color(0xFFE11D48);

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _voiceService = VoiceInputService();

  late JaAssistantMode _mode;
  bool _isSending = false;
  bool _isListening = false;
  List<JaCoreWord> _core200 = const [];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = AppScope.read(context);
      try {
        final data = await store.jaCourse.load200Core();
        if (mounted) {
          setState(() => _core200 = data.words);
        }
      } catch (_) {}

      final preset = widget.initialPrompt?.trim();
      if (mounted && preset != null && preset.isNotEmpty) {
        if (store.aiConfig.isConfigured) {
          _sendMessage(preset);
        } else {
          _inputCtrl.text = preset;
        }
      }
    });
  }

  @override
  void dispose() {
    _voiceService.stop();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 140,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<String> _collectLearningWords() {
    final store = AppScope.read(context);
    final prog = store.jaProgress;
    final active = _core200
        .where((w) => prog.statusOfWord(w.id) != JaMasteryStatus.unlearned)
        .take(15)
        .map((w) =>
            '${w.kana}${w.kanji.isNotEmpty ? '(${w.kanji})' : ''}:${w.meaning}')
        .toList();
    if (active.isNotEmpty) return active;
    return _core200
        .take(12)
        .map((w) =>
            '${w.kana}${w.kanji.isNotEmpty ? '(${w.kanji})' : ''}:${w.meaning}')
        .toList();
  }

  Future<void> _sendMessage([String? customText]) async {
    final text = (customText ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isSending) return;

    final store = AppScope.read(context);
    if (!store.aiConfig.isConfigured) {
      final providerName = store.aiConfig.provider.label;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('尚未配置 $providerName API Key，点右侧去配置或一键切换已配好的模型！'),
          action: SnackBarAction(
            label: '去配置',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AiSettingsScreen(),
                ),
              );
            },
          ),
        ),
      );
      return;
    }

    _inputCtrl.clear();
    final historySnapshot = List<AiTutorMessage>.from(store.jaTutorMessages);
    final userMsg = AiTutorMessage(
      id: 'ja_u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      text: text,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await store.appendJaTutorMessage(userMsg);
    _scrollToBottom();

    setState(() => _isSending = true);
    try {
      final reply = await store.gemini.chatAsJapaneseAssistant(
        config: store.aiConfig,
        modeTitle: _mode.label,
        modeInstruction: _mode.instruction,
        history: historySnapshot,
        userText: text,
        learningJaWords: _collectLearningWords(),
      );
      await store.appendJaTutorMessage(reply);
      _scrollToBottom();
      if (store.aiConfig.autoSpeakTutorReply &&
          reply.text.isNotEmpty &&
          _containsJapaneseKana(reply.text)) {
        await store.speakText(reply.text, locale: 'ja-JP');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '日语 AI 助教回复失败：${e.toString().replaceFirst("FormatException: ", "")}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  bool _containsJapaneseKana(String text) =>
      RegExp(r'[\u3040-\u30FF]').hasMatch(text);

  Future<void> _toggleVoice() async {
    if (_isListening) {
      await _voiceService.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    setState(() => _isListening = true);
    final ok = await _voiceService.startListening(
      localeId: _mode == JaAssistantMode.dialogue ? 'ja_JP' : 'zh_CN',
      onResult: (words, isFinal) {
        if (!mounted) return;
        _inputCtrl.text = words;
        _inputCtrl.selection = TextSelection.collapsed(offset: words.length);
        if (isFinal && words.trim().isNotEmpty) {
          setState(() => _isListening = false);
          _sendMessage(words);
        }
      },
      onStatus: (s) {
        if (mounted && (s == 'done' || s == 'notListening')) {
          setState(() => _isListening = false);
        }
      },
      onError: (err) {
        if (mounted) {
          setState(() => _isListening = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('语音识别中断：$err')),
          );
        }
      },
    );
    if (!ok && mounted) {
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未能开启语音输入，请确认麦克风权限')),
      );
    }
  }

  Future<void> _copyExternalGeminiPrompt() async {
    final words = _collectLearningWords();
    final prompt = '''我是日语零基础学习者（目标 JLPT N5→N2），当前模式：【${_mode.label}】。
请用温柔通俗的方式辅导我，所有日语例句都附带平假名读音、罗马音和中文翻译，优先使用礼貌体（です/ます形）。
我近期在学的核心词汇参考：
${words.join('\n')}''';
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制日语 AI 助教指令，可直接粘贴到官方 Gemini 客户端！')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final aiCfg = store.aiConfig;
    final messages = store.jaTutorMessages;

    const starters = <(String label, JaAssistantMode mode, String prompt)>[
      (
        '帮我区分 し / ち / つ 和 ふ 的发音嘴型与避坑技巧',
        JaAssistantMode.kana,
        '零基础求教：请用最通俗的中文帮我区分 し、ち、つ、す 和 ふ 的嘴型发音技巧，每个配一个简单例词。',
      ),
      (
        '用我最近在学的 200 必背词陪我练礼貌体对话',
        JaAssistantMode.words,
        '请从我最近在学的日语 200 必背词里挑 3 个词，用最简单的礼貌体（です/ます形）跟我开始一段生活短对话吧！',
      ),
      (
        '模拟日本便利店买咖啡的零基础实用对话',
        JaAssistantMode.dialogue,
        '请扮演日本便利店店员，和我模拟一段买热咖啡的零基础超简单对话，每句附平假名、罗马音和中文。',
      ),
      (
        '用大白话讲讲助词 は、が、を、に 的区别',
        JaAssistantMode.grammar,
        '我是零基础，请用最通俗的例子帮我秒懂日语助词 は、が、を、に 的核心区别，并出 2 道小练习考考我。',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _pinePrimary,
        foregroundColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, size: 20),
            SizedBox(width: 8),
            Text(
              '日语 AI 助教',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '复制今日日语词发给外部 Gemini',
            onPressed: _copyExternalGeminiPrompt,
            icon: const Icon(Icons.rocket_launch_rounded, size: 20),
          ),
          if (messages.isNotEmpty)
            IconButton(
              tooltip: '清空日语助教对话记录',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('清空日语助教记录'),
                    content: const Text('确定清空当前日语 AI 助教的聊天记录吗？（不影响英语 AI 外教）'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('清空'),
                      ),
                    ],
                  ),
                );
                if (ok == true && mounted) {
                  await store.clearJaTutorHistory();
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          IconButton(
            tooltip: 'AI 模型预设设置（DeepSeek / Gemini / OpenAI）',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AiSettingsScreen(),
                ),
              );
            },
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          // 顶部：一键切换 DeepSeek / Gemini / OpenAI + 4 大日语助教模式
          Container(
            color: _pineLight,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ...AiProviderPreset.values.map((p) {
                        final selected = aiCfg.provider == p;
                        final hasKey = aiCfg.hasKeyForProvider(p);
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 8,
                                  color: hasKey
                                      ? AppTheme.successColor
                                      : Colors.black26,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  p.label,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            selected: selected,
                            onSelected: (_) => store.updateAiConfig(
                              aiCfg.switchProvider(p),
                            ),
                          ),
                        );
                      }),
                      if (!aiCfg.isConfigured)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(
                            Icons.key_rounded,
                            size: 14,
                            color: _sakuraColor,
                          ),
                          label: const Text(
                            '去填 Key',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _sakuraColor,
                            ),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const AiSettingsScreen(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: JaAssistantMode.values.map((m) {
                      final selected = _mode == m;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          selectedColor: _pinePrimary,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : _pinePrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          label: Text(m.label),
                          selected: selected,
                          onSelected: (_) => setState(() => _mode = m),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // 中间聊天区 / 零基础欢迎引导
          Expanded(
            child: messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _pinePrimary.withAlpha(45)),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 36,
                              color: _pinePrimary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '当前助教模式：${_mode.label}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: _pinePrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _mode.instruction,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.black54,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        '点击下方零基础开场白一键开练：',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _pinePrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...starters.map(
                        (s) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: _pinePrimary,
                              size: 20,
                            ),
                            title: Text(
                              s.$1,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              setState(() => _mode = s.$2);
                              _sendMessage(s.$3);
                            },
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                    itemCount: messages.length + (_isSending ? 1 : 0),
                    itemBuilder: (ctx, i) {
                      if (i == messages.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                '日语 AI 助教正在组织回答...',
                                style: TextStyle(color: Colors.black54),
                              ),
                            ],
                          ),
                        );
                      }
                      final msg = messages[i];
                      return _buildMessageBubble(msg, store);
                    },
                  ),
          ),

          // 底部输入栏
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: Colors.grey.withAlpha(45)),
                ),
              ),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: _toggleVoice,
                    style: IconButton.styleFrom(
                      backgroundColor: _isListening
                          ? _sakuraColor.withAlpha(40)
                          : _pineLight,
                    ),
                    icon: Icon(
                      _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                      color: _isListening ? _sakuraColor : _pinePrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: '用中文、罗马音或日语问助教...',
                        isDense: true,
                        filled: true,
                        fillColor: _pineLight.withAlpha(150),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: _pinePrimary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _isSending ? null : () => _sendMessage(),
                    icon: const Icon(Icons.send_rounded, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(AiTutorMessage msg, dynamic store) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _pinePrimary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            msg.text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, right: 24),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _pinePrimary.withAlpha(45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              msg.text,
              style: const TextStyle(fontSize: 14.5, height: 1.55),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: _pineLight,
                  avatar: const Icon(
                    Icons.volume_up_rounded,
                    size: 15,
                    color: _pinePrimary,
                  ),
                  label: const Text(
                    '日语朗读',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => store.speakText(msg.text, locale: 'ja-JP'),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(
                    Icons.slow_motion_video_rounded,
                    size: 15,
                    color: _pinePrimary,
                  ),
                  label: const Text(
                    '慢速跟读',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => store.speakText(
                    msg.text,
                    locale: 'ja-JP',
                    rate: 0.34,
                  ),
                ),
              ],
            ),
            if (msg.translationZh.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _pineLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '中文：${msg.translationZh}',
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
              ),
            ],
            if (msg.correctionTip.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDF4E7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '💡 助教点拨：${msg.correctionTip}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ],
            if (msg.vocabChips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.vocabChips.map((chip) {
                  return ActionChip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: const Color(0xFFEEF3F8),
                    avatar: const Icon(
                      Icons.volume_up_rounded,
                      size: 14,
                      color: Color(0xFF2B4162),
                    ),
                    label: Text(
                      '${chip.word}${chip.phonetic.isNotEmpty ? ' (${chip.phonetic})' : ''} · ${chip.meaning}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () =>
                        store.speakText(chip.word, locale: 'ja-JP'),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ✨ 日语 200 必背词一键「问 AI 助教精讲（助记 + 礼貌体例句 + 避坑辨析）」底部弹窗
Future<void> showJapaneseWordAiInsightSheet(
  BuildContext context,
  JaCoreWord word,
) async {
  final store = AppScope.read(context);
  if (!store.aiConfig.isConfigured) {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('开启日语 AI 助教精讲'),
        content: Text(
          '当前所选模型（${store.aiConfig.provider.label}）尚未配置 API Key。前往配置（或切换到已配好的 DeepSeek / Gemini / OpenAI）后即可一键生成谐音助记与礼貌体例句！',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('稍后再说'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('去配置 AI'),
          ),
        ],
      ),
    );
    if (go == true && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AiSettingsScreen()),
      );
    }
    return;
  }

  final wordLabel =
      '${word.kana}${word.kanji.isNotEmpty ? '（${word.kanji}）' : ''} [${word.romaji}]';

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      return FutureBuilder<AiWordInsight>(
        future: store.gemini.explainWord(
          config: store.aiConfig,
          word: wordLabel,
          meaning: '${word.meaning}（${word.note}）',
          language: DeckLanguage.japanese,
        ),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('日语 AI 助教正在为你编写联想助记与礼貌体例句...'),
                ],
              ),
            );
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.dangerColor,
                    size: 40,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '请求失败：${snap.error}',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          final insight = snap.data!;
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        color: Color(0xFF2D4F43),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'AI 助教精讲 · ${word.kana}${word.kanji.isNotEmpty ? '（${word.kanji}）' : ''}',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (insight.memoryTip.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDF4F0),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '💡 零基础联想助记',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF2D4F43),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            insight.memoryTip,
                            style: const TextStyle(fontSize: 13.5, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (insight.examples.isNotEmpty) ...[
                    const Text(
                      '🗣 地道礼貌体例句（点击可听日语）',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...insight.examples.map(
                      (ex) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            ex.en,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: ex.zh.isNotEmpty ? Text(ex.zh) : null,
                          trailing: IconButton(
                            icon: const Icon(Icons.volume_up_rounded),
                            onPressed: () =>
                                store.speakText(ex.en, locale: 'ja-JP'),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (insight.nuanceAndPitfalls.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDF4E7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '⚠ 辨析与避坑提醒',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF92400E),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            insight.nuanceAndPitfalls,
                            style: const TextStyle(fontSize: 13.5, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2D4F43),
                      ),
                      onPressed: () async {
                        final old = store.jaProgress.noteOfWord(word.id);
                        final toSave = insight.memoryTip.isNotEmpty
                            ? insight.memoryTip
                            : insight.nuanceAndPitfalls;
                        final combined =
                            old.isEmpty ? toSave : '$old\n$toSave';
                        await store.setJaWordNote(word.id, combined);
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('已保存到该词的个人易错笔记，离线随时可看！'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('一键保存到该词的易错笔记'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// ✨ 五十音卡片一键「问 AI 联想助记 & 辨析」弹窗（发音嘴型 + 字源联想 + 例词 + 易混避坑）
Future<void> showJapaneseKanaAiInsightSheet(
  BuildContext context,
  JaSeionItem item,
) async {
  final store = AppScope.read(context);
  if (!store.aiConfig.isConfigured) {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('开启 AI 联想助记 & 辨析'),
        content: Text(
          '当前所选模型（${store.aiConfig.provider.label}）尚未配置 API Key。前往配置（或切换到已配好的 DeepSeek / Gemini / OpenAI）即可使用！',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('稍后再说'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('去配置 AI'),
          ),
        ],
      ),
    );
    if (go == true && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AiSettingsScreen()),
      );
    }
    return;
  }

  final label = '五十音假名 ${item.hira} / ${item.kata} [${item.romaji}]';

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      return FutureBuilder<AiWordInsight>(
        future: store.gemini.explainWord(
          config: store.aiConfig,
          word: label,
          meaning: '中文近似音：${item.approxZh}；${item.warning}',
          language: DeckLanguage.japanese,
        ),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('正在生成该假名的联想助记、发音嘴型与高频例词...'),
                ],
              ),
            );
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.dangerColor,
                    size: 40,
                  ),
                  const SizedBox(height: 10),
                  Text('请求失败：${snap.error}', textAlign: TextAlign.center),
                ],
              ),
            );
          }

          final insight = snap.data!;
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        color: Color(0xFF2D4F43),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'AI 联想助记 · ${item.hira} / ${item.kata} (${item.romaji})',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            store.speakText(item.hira, locale: 'ja-JP'),
                        icon: const Icon(Icons.volume_up_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (insight.memoryTip.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDF4F0),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '联想助记与字形口诀',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF2D4F43),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            insight.memoryTip,
                            style: const TextStyle(fontSize: 13.5, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (insight.examples.isNotEmpty) ...[
                    const Text(
                      '含该假名的常用例词 / 例句（点喇叭听读音）',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...insight.examples.map(
                      (ex) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            ex.en,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: ex.zh.isNotEmpty ? Text(ex.zh) : null,
                          trailing: IconButton(
                            icon: const Icon(Icons.volume_up_rounded),
                            onPressed: () =>
                                store.speakText(ex.en, locale: 'ja-JP'),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (insight.nuanceAndPitfalls.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDF4E7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '发音嘴型与易混辨析',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF92400E),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            insight.nuanceAndPitfalls,
                            style: const TextStyle(fontSize: 13.5, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
