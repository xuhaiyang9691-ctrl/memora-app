import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ai_config.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// AI 模型与接口设置中心：仅保留 DeepSeek / Gemini / OpenAI 三大一键切换预设，支持各预设独立保存 Key 与自由选模型
class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  late AiProviderPreset _provider;
  late TextEditingController _keyCtrl;
  late TextEditingController _modelCtrl;
  late TextEditingController _baseUrlCtrl;
  late Map<String, String> _savedKeys;
  late Map<String, String> _savedModels;
  late Map<String, String> _savedBaseUrls;
  late bool _syncKeyWithCloud;
  late bool _autoSpeakTutor;
  late GeminiBridgeMode _defaultBridgeMode;

  bool _obscureKey = true;
  bool _isTesting = false;
  String? _testResult;
  bool _testOk = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _provider = AiProviderPreset.gemini;
    _keyCtrl = TextEditingController();
    _modelCtrl = TextEditingController(text: _provider.defaultModel);
    _baseUrlCtrl = TextEditingController(text: _provider.defaultBaseUrl);
    _savedKeys = {};
    _savedModels = {};
    _savedBaseUrls = {};
    _syncKeyWithCloud = false;
    _autoSpeakTutor = true;
    _defaultBridgeMode = GeminiBridgeMode.speaking;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      final cfg = AppScope.read(context).aiConfig;
      _provider = cfg.provider;
      _savedKeys = Map<String, String>.from(cfg.savedApiKeys);
      _savedModels = Map<String, String>.from(cfg.savedModels);
      _savedBaseUrls = Map<String, String>.from(cfg.savedBaseUrls);
      _keyCtrl.text = cfg.apiKey;
      _modelCtrl.text =
          cfg.model.trim().isNotEmpty ? cfg.model : _provider.defaultModel;
      _baseUrlCtrl.text = cfg.baseUrl.trim().isNotEmpty
          ? cfg.baseUrl
          : _provider.defaultBaseUrl;
      _syncKeyWithCloud = cfg.syncApiKeyWithCloud;
      _autoSpeakTutor = cfg.autoSpeakTutorReply;
      _defaultBridgeMode = cfg.defaultBridgeMode;
    }
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _baseUrlCtrl.dispose();
    super.dispose();
  }

  /// 一键切换三大 AI 预设（DeepSeek / Gemini / OpenAI），自动记忆当前预设的 Key/模型/地址并秒切目标预设
  void _selectPreset(AiProviderPreset target) {
    if (target == _provider) return;
    _savedKeys[_provider.code] = _keyCtrl.text.trim();
    if (_modelCtrl.text.trim().isNotEmpty) {
      _savedModels[_provider.code] = _modelCtrl.text.trim();
    }
    if (_baseUrlCtrl.text.trim().isNotEmpty) {
      _savedBaseUrls[_provider.code] = _baseUrlCtrl.text.trim();
    }

    setState(() {
      _provider = target;
      _keyCtrl.text = (_savedKeys[target.code] ?? '').trim();
      final nextModel = (_savedModels[target.code] ?? '').trim();
      _modelCtrl.text =
          nextModel.isNotEmpty ? nextModel : target.defaultModel;
      final nextUrl = (_savedBaseUrls[target.code] ?? '').trim();
      _baseUrlCtrl.text =
          nextUrl.isNotEmpty ? nextUrl : target.defaultBaseUrl;
      _testResult = null;
    });
  }

  AiConfig _buildDraft() {
    final trimmedKey = _keyCtrl.text.trim();
    final trimmedModel = _modelCtrl.text.trim().isEmpty
        ? _provider.defaultModel
        : _modelCtrl.text.trim();
    final trimmedUrl = _baseUrlCtrl.text.trim().isEmpty
        ? _provider.defaultBaseUrl
        : _baseUrlCtrl.text.trim();

    final nextKeys = Map<String, String>.from(_savedKeys)
      ..[_provider.code] = trimmedKey;
    final nextModels = Map<String, String>.from(_savedModels)
      ..[_provider.code] = trimmedModel;
    final nextUrls = Map<String, String>.from(_savedBaseUrls)
      ..[_provider.code] = trimmedUrl;

    return AiConfig(
      provider: _provider,
      protocol: _provider.protocol,
      apiKey: trimmedKey,
      model: trimmedModel,
      baseUrl: trimmedUrl,
      savedApiKeys: nextKeys,
      savedModels: nextModels,
      savedBaseUrls: nextUrls,
      syncApiKeyWithCloud: _syncKeyWithCloud,
      defaultBridgeMode: _defaultBridgeMode,
      autoSpeakTutorReply: _autoSpeakTutor,
    );
  }

  Future<void> _save({bool showToast = true}) async {
    final store = AppScope.read(context);
    final draft = _buildDraft();
    _savedKeys = Map<String, String>.from(draft.savedApiKeys);
    _savedModels = Map<String, String>.from(draft.savedModels);
    _savedBaseUrls = Map<String, String>.from(draft.savedBaseUrls);
    await store.updateAiConfig(draft);
    if (mounted && showToast) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已保存并启用 ${_provider.label}（${draft.model}）'),
        ),
      );
    }
  }

  Future<void> _testConnection() async {
    final draft = _buildDraft();
    setState(() {
      _isTesting = true;
      _testResult = null;
    });
    try {
      final msg = await AppScope.read(context).gemini.testConnection(draft);
      await _save(showToast: false);
      if (mounted) {
        setState(() {
          _isTesting = false;
          _testOk = true;
          _testResult = msg;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isTesting = false;
          _testOk = false;
          _testResult = e.toString().replaceFirst('FormatException: ', '');
        });
      }
    }
  }

  bool _hasKey(AiProviderPreset p) {
    if (p == _provider) return _keyCtrl.text.trim().isNotEmpty;
    return (_savedKeys[p.code] ?? '').trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 模型预设设置'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text(
              '保存',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // ---- 三大 AI 一键切换预设（仅保留 DeepSeek / Gemini / OpenAI）----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 18),
                      SizedBox(width: 6),
                      Text(
                        '一键切换 AI 预设（独立记住各自 Key）',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: AiProviderPreset.values.map((preset) {
                      final selected = _provider == preset;
                      final ready = _hasKey(preset);
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: preset == AiProviderPreset.values.last
                                ? 0
                                : 8,
                          ),
                          child: Material(
                            color: selected
                                ? cs.primaryContainer
                                : cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _selectPreset(preset),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: selected
                                        ? cs.primary
                                        : cs.outlineVariant,
                                    width: selected ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (ready) ...[
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(
                                              color: AppTheme.successColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                        ],
                                        Text(
                                          preset.label,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: selected
                                                ? cs.onPrimaryContainer
                                                : cs.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      preset.badge,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: selected
                                            ? cs.onPrimaryContainer
                                                .withAlpha(200)
                                            : cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // API Key 输入框
                  TextField(
                    controller: _keyCtrl,
                    obscureText: _obscureKey,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: '${_provider.label} API Key *',
                      hintText: _provider.keyHint,
                      prefixIcon: const Icon(Icons.key_rounded),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '从剪贴板一键粘贴',
                            icon: const Icon(
                              Icons.content_paste_rounded,
                              size: 20,
                            ),
                            onPressed: () async {
                              final data =
                                  await Clipboard.getData(Clipboard.kTextPlain);
                              final txt = data?.text?.trim() ?? '';
                              if (txt.isNotEmpty) {
                                setState(() => _keyCtrl.text = txt);
                              }
                            },
                          ),
                          IconButton(
                            icon: Icon(
                              _obscureKey
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                            ),
                            onPressed: () =>
                                setState(() => _obscureKey = !_obscureKey),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 模型名称（支持自由输入 + 当前预设推荐模型一键点选）
                  TextField(
                    controller: _modelCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: '模型名称（可自由输入或点下方预设）',
                      hintText: _provider.defaultModel,
                      prefixIcon: const Icon(Icons.memory_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _provider.recommendedModels.map((m) {
                      return _SelectablePill(
                        label: m,
                        selected: _modelCtrl.text.trim() == m,
                        onTap: () => setState(() => _modelCtrl.text = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // API 地址（已自动随预设填充，也支持改自定义中转/反代）
                  TextField(
                    controller: _baseUrlCtrl,
                    decoration: InputDecoration(
                      labelText: 'API 地址（已自动匹配 ${_provider.label}，可改中转）',
                      hintText: _provider.defaultBaseUrl,
                      prefixIcon: const Icon(Icons.link_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _save,
                          child: const Text('仅保存'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _isTesting ? null : _testConnection,
                          icon: _isTesting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.bolt_rounded, size: 18),
                          label: Text(_isTesting ? '正在测试...' : '保存并测试连接'),
                        ),
                      ),
                    ],
                  ),
                  if (_testResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_testOk
                                ? AppTheme.successColor
                                : AppTheme.dangerColor)
                            .withAlpha(24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _testResult!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _testOk
                              ? AppTheme.successColor
                              : AppTheme.dangerColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 当前所选预设的极速申请 Key 指引
          Card(
            color: cs.primaryContainer.withAlpha(95),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lightbulb_outline_rounded,
                          size: 18, color: cs.primary),
                      const SizedBox(width: 6),
                      Text(
                        '${_provider.label} API Key 获取指引',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _provider.keyGuideSteps,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.55,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: _provider.keyGuideUrl),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('已复制 ${_provider.label} 申请网址'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: Text('复制 ${_provider.label} 申请网址'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 傻瓜式一键联动偏好 & 飞牛同步开关
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '「🚀 一键发给 Gemini 客户端」默认玩法',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '设置后，在首页点一键导出将直接按此模式打包并唤起 Gemini，无需反复挑选。',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: GeminiBridgeMode.values.map((m) {
                          return _SelectablePill(
                            label: m.label,
                            selected: _defaultBridgeMode == m,
                            onTap: () => setState(() => _defaultBridgeMode = m),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_rounded),
                  title: const Text('AI 外教回复自动语音朗读'),
                  subtitle: const Text('口语陪练时像真人外教一样自动读出回复'),
                  value: _autoSpeakTutor,
                  onChanged: (v) => setState(() => _autoSpeakTutor = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.cloud_sync_outlined),
                  title: const Text('将 API Key 随飞牛 WebDAV 同步'),
                  subtitle: const Text('开启后，多台设备同步时可共享 DeepSeek/Gemini/OpenAI 密钥'),
                  value: _syncKeyWithCloud,
                  onChanged: (v) => setState(() => _syncKeyWithCloud = v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectablePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectablePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant,
            ),
          ),
          child: Text(
            label,
            softWrap: false,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? cs.onPrimaryContainer : cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
