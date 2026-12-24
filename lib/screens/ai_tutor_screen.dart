import 'package:flutter/material.dart';

import '../models/ai_config.dart';
import '../services/gemini_bridge_service.dart';
import '../services/voice_input_service.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/app_refresh_wrapper.dart';
import '../widgets/gemini_bridge_sheet.dart';
import 'ai_settings_screen.dart';

/// 底部第 4 栏：独立「✨ Gemini AI 外教」多情景语音陪练 + 一键联动官方 Gemini 客户端
class AiTutorScreen extends StatefulWidget {
  const AiTutorScreen({super.key});

  @override
  State<AiTutorScreen> createState() => _AiTutorScreenState();
}

class _AiTutorScreenState extends State<AiTutorScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _voiceService = VoiceInputService();

  AiTutorScenario _scenario = AiTutorScenario.daily;
  bool _isSending = false;
  bool _isListening = false;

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
          _scrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? customText]) async {
    final text = (customText ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isSending) return;

    final store = AppScope.read(context);
    if (!store.aiConfig.isConfigured) {
      final providerName = store.aiConfig.provider.label;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('尚未配置 $providerName API Key，点右侧快速配置或切换到已配好的模型即可开聊！'),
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
    final historySnapshot = List<AiTutorMessage>.from(store.tutorMessages);
    final userMsg = AiTutorMessage(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      text: text,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await store.appendTutorMessage(userMsg);
    _scrollToBottom();

    setState(() => _isSending = true);
    try {
      final todayWords = GeminiBridgeService.collectTodayBundle(store)
          .primaryCards
          .map((c) => c.word)
          .toList();
      final reply = await store.gemini.chatAsTutor(
        config: store.aiConfig,
        scenario: _scenario,
        history: historySnapshot,
        userText: text,
        todayStudyWords: todayWords,
      );
      await store.appendTutorMessage(reply);
      _scrollToBottom();
      if (store.aiConfig.autoSpeakTutorReply && reply.text.isNotEmpty) {
        await store.speakText(reply.text, locale: _scenario.ttsLocale);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'AI 外教回复失败：${e.toString().replaceFirst("FormatException: ", "")}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _toggleVoice() async {
    if (_isListening) {
      await _voiceService.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    setState(() => _isListening = true);
    final ok = await _voiceService.startListening(
      localeId: _scenario.sttLocale,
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
        const SnackBar(content: Text('未能开启麦克风语音识别，请确认权限已允许')),
      );
    }
  }

  Future<void> _saveVocabChip(AiGeneratedCardItem item) async {
    final store = AppScope.read(context);
    final res = await store.importAiCards(items: [item]);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.addedCount > 0
                ? '已一键收入「${item.word}」至《${res.deck.name}》！'
                : '「${item.word}」已在《${res.deck.name}》中',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final messages = store.tutorMessages;
    final aiConfig = store.aiConfig;
    final configured = aiConfig.isConfigured;
    final activeProvider = aiConfig.provider;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 外教'),
        actions: [
          IconButton(
            tooltip: '一键发今日词给官方 Gemini 客户端 / 吸词回流',
            icon: const Icon(Icons.rocket_launch_outlined),
            onPressed: () => showGeminiBridgeSheet(context),
          ),
          if (messages.isNotEmpty)
            IconButton(
              tooltip: '开启新对话',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                await store.clearTutorHistory();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已清空当前会话，可重新开聊')),
                  );
                }
              },
            ),
          IconButton(
            tooltip: 'AI 预设与 API Key 设置',
            icon: Icon(
              Icons.tune_rounded,
              color: configured ? AppTheme.successColor : AppTheme.warningColor,
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AiSettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // 顶部三大 AI 预设（DeepSeek / Gemini / OpenAI）+ 模型自由切换栏
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: AiProviderPreset.values.map((preset) {
                        final selected = activeProvider == preset;
                        final ready = aiConfig.hasKeyForProvider(preset);
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Material(
                            color: selected
                                ? cs.primary
                                : cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () async {
                                final next = aiConfig.switchProvider(preset);
                                await store.updateAiConfig(next);
                                if (context.mounted && !next.isConfigured) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '已切换到 ${preset.label}（${next.model}），请填入 API Key 即可使用',
                                      ),
                                      action: SnackBarAction(
                                        label: '填 Key',
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  const AiSettingsScreen(),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: selected
                                        ? cs.primary
                                        : cs.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (ready) ...[
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? Colors.greenAccent
                                              : AppTheme.successColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                    ],
                                    Text(
                                      preset.label,
                                      softWrap: false,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? cs.onPrimary
                                            : cs.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // 当前预设模型一键自由切换菜单
                PopupMenuButton<String>(
                  tooltip: '自由选择 ${activeProvider.label} 模型',
                  onSelected: (value) async {
                    if (value == '__custom__') {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiSettingsScreen(),
                        ),
                      );
                      return;
                    }
                    await store.updateAiConfig(aiConfig.selectModel(value));
                  },
                  itemBuilder: (_) => [
                    ...activeProvider.recommendedModels.map(
                      (m) => PopupMenuItem<String>(
                        value: m,
                        child: Row(
                          children: [
                            Icon(
                              aiConfig.model == m
                                  ? Icons.check_circle_rounded
                                  : Icons.memory_rounded,
                              size: 16,
                              color: aiConfig.model == m
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              m,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: aiConfig.model == m
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem<String>(
                      value: '__custom__',
                      child: Row(
                        children: [
                          Icon(Icons.tune_rounded, size: 16),
                          SizedBox(width: 8),
                          Text('自定义模型 / 配置 Key...', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer.withAlpha(130),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: Text(
                            aiConfig.model,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSecondaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.arrow_drop_down_rounded,
                          size: 16,
                          color: cs.onSecondaryContainer,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 顶部 6 情景自适应圆角胶囊栏
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: AiTutorScenario.values.map((s) {
                final selected = _scenario == s;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: selected
                        ? cs.primaryContainer
                        : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => _scenario = s),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: selected ? cs.primary : cs.outlineVariant,
                          ),
                        ),
                        child: Text(
                          s.label,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? cs.onPrimaryContainer
                                : cs.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // 顶部傻瓜式一键联动横条（不用 API Key 也能一键联动你的 Gemini Pro 官方客户端！）
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.secondaryContainer.withAlpha(110),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      configured
                          ? '当前 ${activeProvider.label} · ${aiConfig.model} 已就绪'
                          : '未填 Key 也能用：支持一键联动官方 Gemini 或点上方切换 DeepSeek/OpenAI',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => quickExportTodayToGemini(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '🚀 发今日词',
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => quickImportFromGeminiText(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.successColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        '📥 吸词',
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 对话主区域（支持下拉刷新同步多设备进度与 AI 配置）
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => triggerAppPullRefresh(context),
              child: messages.isEmpty
                  ? _buildWelcomeEmptyView(context, cs, configured)
                  : ListView.builder(
                      controller: _scrollCtrl,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: messages.length + (_isSending ? 1 : 0),
                    itemBuilder: (_, idx) {
                      if (idx == messages.length) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${activeProvider.label} 外教思考中...',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                      return _buildBubble(context, cs, messages[idx]);
                    },
                  ),
            ),
          ),

          // 底部输入框 + 语音按钮 + 发送按钮
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  top: BorderSide(color: cs.outlineVariant.withAlpha(110)),
                ),
              ),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: _isListening ? '停止语音输入' : '语音开口说',
                    style: _isListening
                        ? IconButton.styleFrom(
                            backgroundColor: AppTheme.dangerColor.withAlpha(35),
                            foregroundColor: AppTheme.dangerColor,
                          )
                        : null,
                    onPressed: _toggleVoice,
                    icon: Icon(
                      _isListening
                          ? Icons.stop_circle_rounded
                          : Icons.mic_rounded,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: _isListening
                            ? '正在听你开口说...'
                            : '用英文/中文/日语和 ${activeProvider.label} 外教聊聊...',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: '发送',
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

  Widget _buildWelcomeEmptyView(
    BuildContext context,
    ColorScheme cs,
    bool configured,
  ) {
    final starters = [
      '用我今天学的单词跟我聊一段日常对话吧！',
      'Hi! Let’s practice ordering coffee at a cafe.',
      '帮我模拟一段外企英文面试自我介绍，顺便纠错。',
      'こんにちは！日本で道を聞く練習をしたいです。',
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 42, color: cs.primary),
                const SizedBox(height: 10),
                Text(
                  '当前情景：${_scenario.label}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _scenario.description,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                if (!configured)
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiSettingsScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.key_rounded, size: 17),
                    label: Text(
                      '配置 ${AppScope.of(context).aiConfig.provider.label} API Key 开启内置外教',
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '点击下方开场白一键开练',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        ...starters.map(
          (s) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.chat_bubble_outline_rounded,
                  size: 18, color: cs.primary),
              title: Text(s, style: const TextStyle(fontSize: 13)),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
              onTap: () => _sendMessage(s),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBubble(
    BuildContext context,
    ColorScheme cs,
    AiTutorMessage msg,
  ) {
    final store = AppScope.read(context);
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cs.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: SelectableText(
            msg.text,
            style: TextStyle(color: cs.onPrimary, height: 1.45),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, right: 20),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
          ),
          border: Border.all(color: cs.outlineVariant.withAlpha(110)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SelectableText(
                    msg.text,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '朗读回复',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.volume_up_rounded, size: 19),
                  onPressed: () => store.speakText(
                    msg.text,
                    locale: _scenario.ttsLocale,
                  ),
                ),
              ],
            ),
            if (msg.translationZh.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                msg.translationZh,
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
            if (msg.correctionTip.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withAlpha(26),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.tips_and_updates_rounded,
                      size: 16,
                      color: AppTheme.warningColor,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '表达优化：${msg.correctionTip}',
                        style: const TextStyle(fontSize: 12, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (msg.vocabChips.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '点选生词一键收入词库：',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.vocabChips.map((chip) {
                  return Material(
                    color: cs.primaryContainer.withAlpha(140),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _saveVocabChip(chip),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_circle_outline_rounded,
                                size: 14, color: cs.primary),
                            const SizedBox(width: 4),
                            Text(
                              '${chip.word} · ${chip.meaning}',
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimaryContainer,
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
    );
  }
}
