import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import '../services/gemini_bridge_service.dart';
import '../services/native_bridge_channel.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 傻瓜式一键导出：点 1 下自动收集今日词汇（可按词库精准限定）+ 按默认玩法复制 + 手机端直接唤起官方 Gemini App！
Future<void> quickExportTodayToGemini(
  BuildContext context, {
  String? deckId,
  List<VocabCard>? sessionCards,
  List<VocabCard>? sessionWeakCards,
  GeminiBridgeMode? overrideMode,
}) async {
  final store = AppScope.read(context);
  final deck = deckId != null ? store.deckById(deckId) : null;
  final bundle = GeminiBridgeService.collectTodayBundle(
    store,
    deckId: deckId,
    sessionCards: sessionCards,
    sessionWeakCards: sessionWeakCards,
    maxFallback: store.settings.dailyGoal.clamp(10, 30),
  );

  if (bundle.totalCount == 0) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前暂无可导出的词汇，请先添加或解锁词库')),
      );
    }
    return;
  }

  final mode = overrideMode ?? store.aiConfig.defaultBridgeMode;
  final prompt = GeminiBridgeService.buildTodayExportPrompt(
    bundle: bundle,
    mode: mode,
    deck: deck,
  );
  await Clipboard.setData(ClipboardData(text: prompt));
  final launched = await NativeBridgeChannel.openOfficialGeminiApp();

  if (!context.mounted) return;
  final deckPrefix = deck != null ? '《${deck.name}》' : '';
  final tag = bundle.isUsingFallbackDue ? '本批待学' : '今日已学';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(
        launched
            ? '已复制$deckPrefix$tag ${bundle.totalCount} 词（${mode.label}）并唤起 Gemini，粘贴即可开练！'
            : '已复制$deckPrefix$tag ${bundle.totalCount} 词（${mode.label}），切到 Gemini 粘贴即可开练！',
      ),
      action: SnackBarAction(
        label: '切换玩法',
        onPressed: () {
          showGeminiBridgeSheet(
            context,
            initialTab: 0,
            deckId: deckId,
            sessionCards: sessionCards,
            sessionWeakCards: sessionWeakCards,
          );
        },
      ),
    ),
  );
}

/// 傻瓜式一键吸词入库：点 1 下自动读取剪贴板（或系统分享文本）-> 自动提词补音标 -> 弹出全选确认 -> 1 秒入库！
Future<void> quickImportFromGeminiText(
  BuildContext context, {
  String? prefilledText,
  String? defaultTargetDeckId,
}) async {
  String sourceText = prefilledText?.trim() ?? '';
  if (sourceText.isEmpty) {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    sourceText = clip?.text?.trim() ?? '';
  }

  if (!context.mounted) return;
  await showGeminiBridgeSheet(
    context,
    initialTab: 1,
    deckId: defaultTargetDeckId,
    defaultTargetDeckId: defaultTargetDeckId,
    initialImportText: sourceText,
    autoParseImport: sourceText.isNotEmpty,
  );
}

/// 完整版「Memora ⇄ Gemini 客户端双向联动中心」底部弹窗
Future<void> showGeminiBridgeSheet(
  BuildContext context, {
  int initialTab = 0,
  String? deckId,
  String? defaultTargetDeckId,
  String? initialImportText,
  bool autoParseImport = false,
  List<VocabCard>? sessionCards,
  List<VocabCard>? sessionWeakCards,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _GeminiBridgeSheet(
      initialTab: initialTab,
      deckId: deckId,
      defaultTargetDeckId: defaultTargetDeckId,
      initialImportText: initialImportText,
      autoParseImport: autoParseImport,
      sessionCards: sessionCards,
      sessionWeakCards: sessionWeakCards,
    ),
  );
}

class _GeminiBridgeSheet extends StatefulWidget {
  final int initialTab;
  final String? deckId;
  final String? defaultTargetDeckId;
  final String? initialImportText;
  final bool autoParseImport;
  final List<VocabCard>? sessionCards;
  final List<VocabCard>? sessionWeakCards;

  const _GeminiBridgeSheet({
    required this.initialTab,
    this.deckId,
    this.defaultTargetDeckId,
    this.initialImportText,
    this.autoParseImport = false,
    this.sessionCards,
    this.sessionWeakCards,
  });

  @override
  State<_GeminiBridgeSheet> createState() => _GeminiBridgeSheetState();
}

class _GeminiBridgeSheetState extends State<_GeminiBridgeSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  late GeminiBridgeMode _mode;
  final _importCtrl = TextEditingController();

  bool _isParsing = false;
  String? _parseHint;
  List<AiGeneratedCardItem> _candidates = [];
  String? _targetDeckId;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _mode = GeminiBridgeMode.speaking;
    _targetDeckId = widget.defaultTargetDeckId;
    if (widget.initialImportText != null &&
        widget.initialImportText!.isNotEmpty) {
      _importCtrl.text = widget.initialImportText!;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _mode = AppScope.read(context).aiConfig.defaultBridgeMode;
      if (widget.autoParseImport && _importCtrl.text.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _parseImportText();
        });
      }
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _importCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteAndParse() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final txt = clip?.text?.trim() ?? '';
    if (txt.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('剪贴板为空，请先在 Gemini 客户端复制回复内容')),
        );
      }
      return;
    }
    _importCtrl.text = txt;
    await _parseImportText();
  }

  Future<void> _parseImportText() async {
    final text = _importCtrl.text.trim();
    if (text.isEmpty) return;

    final store = AppScope.read(context);
    setState(() {
      _isParsing = true;
      _parseHint = null;
      _candidates = [];
    });

    try {
      List<AiGeneratedCardItem> list = [];
      String hint = '';
      // 优先使用离线智能解析（零延迟、秒出）+ 若配置了 Gemini API 且离线提不出则用 AI 精准提词
      list = await GeminiBridgeService.parseVocabOffline(text, store.wordPool);
      if (list.isNotEmpty) {
        hint = '已瞬间提取 ${list.length} 个词条（已自动匹配本地 10,000 词池补齐音标与释义）';
      } else if (store.aiConfig.isConfigured) {
        list = await store.gemini.extractVocabFromText(
          config: store.aiConfig,
          rawText: text,
        );
        hint = '已由 Gemini AI 智能提取 ${list.length} 个高价值词条';
      } else {
        hint = '未识别到常见单词/对照表，可配置 Gemini API 开启深度段落提词，或复制带释义的列表';
      }

      if (mounted) {
        setState(() {
          _candidates = list;
          _parseHint = hint;
          _isParsing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isParsing = false;
          _parseHint = '提取失败：$e';
        });
      }
    }
  }

  Future<void> _confirmImport() async {
    final selected = _candidates.where((e) => e.selected).toList();
    if (selected.isEmpty) return;
    final store = AppScope.read(context);
    final res = await store.importAiCards(
      items: selected,
      targetDeckId: _targetDeckId,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '一键吸入成功！新增 ${res.addedCount} 张卡片至《${res.deck.name}》（已自动音节拆分）',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final focusedDeck =
        widget.deckId != null ? store.deckById(widget.deckId!) : null;
    final bundle = GeminiBridgeService.collectTodayBundle(
      store,
      deckId: widget.deckId,
      sessionCards: widget.sessionCards,
      sessionWeakCards: widget.sessionWeakCards,
      maxFallback: store.settings.dailyGoal.clamp(10, 30),
    );

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.82,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Icons.sync_alt_rounded, color: cs.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Memora ⇄ Gemini 客户端一键联动',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TabBar(
            controller: _tabCtrl,
            tabs: const [
              Tab(text: '🚀 一键导出'),
              Tab(text: '📥 一键吸词'),
              Tab(text: '💎 Gem 档案'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildExportTab(context, cs, bundle, focusedDeck),
                _buildImportTab(context, cs),
                _buildGemArchiveTab(context, cs),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportTab(
    BuildContext context,
    ColorScheme cs,
    TodayStudyBundle bundle,
    dynamic focusedDeck,
  ) {
    final prompt = GeminiBridgeService.buildTodayExportPrompt(
      bundle: bundle,
      mode: _mode,
      deck: focusedDeck,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.primaryContainer.withAlpha(110),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: cs.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  bundle.isUsingFallbackDue
                      ? '今天还未开背，已自动打包今日待学 ${bundle.totalCount} 词，可直接发给 Gemini 预热！'
                      : '已自动收集今天学过的 ${bundle.totalCount} 词（含 ${bundle.weakCards.length} 个重点薄弱词）。',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          '选择发给 Gemini 后的联动玩法',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: GeminiBridgeMode.values.map((m) {
            final selected = _mode == m;
            return Material(
              color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  setState(() => _mode = m);
                  final store = AppScope.read(context);
                  store.updateAiConfig(
                    store.aiConfig.copyWith(defaultBridgeMode: m),
                  );
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: selected ? cs.primary : cs.outlineVariant,
                    ),
                  ),
                  child: Text(
                    m.label,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? cs.onPrimaryContainer : cs.onSurface,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        // 两大傻瓜式一键动作
        FilledButton.icon(
          onPressed: bundle.totalCount == 0
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: prompt));
                  final opened =
                      await NativeBridgeChannel.openOfficialGeminiApp();
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        opened
                            ? '已复制今日 ${bundle.totalCount} 词并唤起 Gemini App，直接粘贴发送！'
                            : '已复制到剪贴板，请切换到 Gemini 客户端粘贴发送！',
                      ),
                    ),
                  );
                },
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: const Icon(Icons.rocket_launch_rounded),
          label: Text(
            kIsWeb ? '一键复制今日词汇包' : '一键复制并打开 Gemini 客户端',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: bundle.totalCount == 0
              ? null
              : () async {
                  await Share.share(
                    prompt,
                    subject: 'Memora 今日词汇联动包',
                  );
                },
          icon: const Icon(Icons.share_rounded, size: 18),
          label: const Text('直接调用系统分享发给 Gemini'),
        ),
        const SizedBox(height: 14),
        Text(
          '内容预览（自动附带提示词与薄弱标记）',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: SelectableText(
            prompt,
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
        ),
      ],
    );
  }

  Widget _buildImportTab(BuildContext context, ColorScheme cs) {
    final store = AppScope.of(context);
    final selectedCount = _candidates.where((e) => e.selected).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // 傻瓜式一键读取剪贴板按钮
        FilledButton.icon(
          onPressed: _isParsing ? null : _pasteAndParse,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          icon: _isParsing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.content_paste_go_rounded),
          label: Text(
            _isParsing ? '正在智能识别生词...' : '一键读取剪贴板并自动吸词',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _importCtrl,
          minLines: 3,
          maxLines: 5,
          decoration: InputDecoration(
            hintText: '也可手动粘贴 Gemini 的任意回复、词表或英文段落，点下方「识别提取」...',
            suffixIcon: _importCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      setState(() {
                        _importCtrl.clear();
                        _candidates = [];
                        _parseHint = null;
                      });
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isParsing ? null : _parseImportText,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                label: const Text('识别提取生词'),
              ),
            ),
            if (store.aiConfig.isConfigured) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _isParsing
                    ? null
                    : () async {
                        final text = _importCtrl.text.trim();
                        if (text.isEmpty) return;
                        setState(() {
                          _isParsing = true;
                          _parseHint = null;
                        });
                        try {
                          final list = await store.gemini.extractVocabFromText(
                            config: store.aiConfig,
                            rawText: text,
                          );
                          if (mounted) {
                            setState(() {
                              _candidates = list;
                              _parseHint =
                                  '已由 Gemini AI 深度提取 ${list.length} 个词条';
                              _isParsing = false;
                            });
                          }
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              _isParsing = false;
                              _parseHint = 'AI 提取失败：$e';
                            });
                          }
                        }
                      },
                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                label: const Text('AI 深度提词'),
              ),
            ],
          ],
        ),
        if (_parseHint != null) ...[
          const SizedBox(height: 10),
          Text(
            _parseHint!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _candidates.isNotEmpty
                  ? AppTheme.successColor
                  : cs.onSurfaceVariant,
            ),
          ),
        ],
        if (_candidates.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                '存入词库：',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _targetDeckId,
                  isDense: true,
                  decoration: const InputDecoration(
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('默认：Gemini 联动生词本（自动创建）'),
                    ),
                    ...store.decks.map(
                      (d) => DropdownMenuItem<String?>(
                        value: d.id,
                        child: Text(d.name),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _targetDeckId = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: selectedCount == 0 ? null : _confirmImport,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.successColor,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: const Icon(Icons.download_done_rounded),
            label: Text(
              '一键收入选中的 $selectedCount 张卡片',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
          ..._candidates.map((item) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: CheckboxListTile(
                dense: true,
                value: item.selected,
                onChanged: (v) => setState(() => item.selected = v ?? false),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.word,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (item.phonetic.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          item.phonetic,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  item.meaning,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildGemArchiveTab(BuildContext context, ColorScheme cs) {
    final store = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.diamond_outlined, color: AppTheme.seedColor),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '第 1 步：建一个专属「Memora 英语教练 Gem」',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '在你的 Gemini Pro 客户端创建一次 Gem，把下面指令粘进去，以后每次发词它都会自动按你的习惯带读、纠错、并用标准格式返还新词方便吸回。',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Clipboard.setData(
                      const ClipboardData(
                        text: GeminiBridgeService.gemSystemInstructionTemplate,
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('已复制专属 Gem 设定指令，打开 Gemini 创建 Gem 粘贴即可！'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('一键复制专属 Gem 指令'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.description_outlined, color: AppTheme.infoColor),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '第 2 步：一键导出近 7 天学习 & 错词档案',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '每隔几天把这份 Markdown 档案发给你的 Gemini 教练，让它长期记住你这周所有的已学词与遗忘薄弱词。',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final md =
                              GeminiBridgeService.buildRecent7DaysMarkdown(
                            store,
                          );
                          await Clipboard.setData(ClipboardData(text: md));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已复制近 7 天学习档案（Markdown）！'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_all_rounded, size: 17),
                        label: const Text('一键复制 7 天档案'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final md = GeminiBridgeService.buildRecent7DaysMarkdown(
                          store,
                        );
                        await Share.share(md, subject: 'Memora 近7天学习档案');
                      },
                      icon: const Icon(Icons.share_rounded, size: 17),
                      label: const Text('分享'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
