import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ai_config.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// Gemini AI 配置中心（支持官方 API Key 直连 / OpenAI 兼容中转 / 傻瓜式默认联动玩法 / 飞牛云同步开关）
class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  late AiProtocol _protocol;
  late TextEditingController _keyCtrl;
  late TextEditingController _modelCtrl;
  late TextEditingController _baseUrlCtrl;
  late bool _syncKeyWithCloud;
  late bool _autoSpeakTutor;
  late GeminiBridgeMode _defaultBridgeMode;

  bool _obscureKey = true;
  bool _isTesting = false;
  String? _testResult;
  bool _testOk = false;

  @override
  void initState() {
    super.initState();
    _protocol = AiProtocol.gemini;
    _keyCtrl = TextEditingController();
    _modelCtrl = TextEditingController(text: AiConfig.defaultGeminiModel);
    _baseUrlCtrl = TextEditingController(text: AiConfig.defaultGeminiBaseUrl);
    _syncKeyWithCloud = false;
    _autoSpeakTutor = true;
    _defaultBridgeMode = GeminiBridgeMode.speaking;
  }

  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      final cfg = AppScope.read(context).aiConfig;
      _protocol = cfg.protocol;
      _keyCtrl.text = cfg.apiKey;
      _modelCtrl.text = cfg.model;
      _baseUrlCtrl.text = cfg.baseUrl;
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

  AiConfig _buildDraft() {
    return AiConfig(
      protocol: _protocol,
      apiKey: _keyCtrl.text.trim(),
      model: _modelCtrl.text.trim().isEmpty
          ? AiConfig.defaultGeminiModel
          : _modelCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      syncApiKeyWithCloud: _syncKeyWithCloud,
      defaultBridgeMode: _defaultBridgeMode,
      autoSpeakTutorReply: _autoSpeakTutor,
    );
  }

  Future<void> _save({bool showToast = true}) async {
    final store = AppScope.read(context);
    await store.updateAiConfig(_buildDraft());
    if (mounted && showToast) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gemini AI 配置已保存')),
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gemini AI 设置'),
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
          // 免费获取 API Key 傻瓜 3 步指引
          Card(
            color: cs.primaryContainer.withAlpha(110),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          size: 18, color: cs.primary),
                      const SizedBox(width: 6),
                      Text(
                        '30 秒免费获取官方 Gemini API Key',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '1. 开启代理，用你的 Google 账号打开 aistudio.google.com/apikey\n'
                    '2. 点击「Create API Key」免费生成（个人日常学习免费额度非常充裕）\n'
                    '3. 复制粘贴到下方输入框并点「保存并测试连接」即可全功能解锁！',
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
                        const ClipboardData(
                          text: 'https://aistudio.google.com/apikey',
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已复制网址，打开浏览器粘贴即可免费申请 Key'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('复制申请网址 (aistudio.google.com/apikey)'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 核心接入配置卡片
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '接口协议',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: AiProtocol.values.map((p) {
                      final selected = _protocol == p;
                      return _SelectablePill(
                        label: p.label,
                        selected: selected,
                        onTap: () {
                          setState(() {
                            _protocol = p;
                            if (p == AiProtocol.gemini &&
                                _baseUrlCtrl.text.contains('openai')) {
                              _baseUrlCtrl.text = AiConfig.defaultGeminiBaseUrl;
                              _modelCtrl.text = AiConfig.defaultGeminiModel;
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _keyCtrl,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key *',
                      hintText: _protocol == AiProtocol.gemini
                          ? 'AIzaSy...'
                          : 'sk-...',
                      prefixIcon: const Icon(Icons.key_rounded),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '从剪贴板一键粘贴',
                            icon: const Icon(Icons.content_paste_rounded,
                                size: 20),
                            onPressed: () async {
                              final data =
                                  await Clipboard.getData(Clipboard.kTextPlain);
                              final txt = data?.text?.trim() ?? '';
                              if (txt.isNotEmpty) {
                                _keyCtrl.text = txt;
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
                  TextField(
                    controller: _modelCtrl,
                    decoration: const InputDecoration(
                      labelText: '模型名称',
                      hintText: 'gemini-2.5-flash',
                      prefixIcon: Icon(Icons.memory_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: AiConfig.recommendedGeminiModels.map((m) {
                      return _SelectablePill(
                        label: m,
                        selected: _modelCtrl.text.trim() == m,
                        onTap: () => setState(() => _modelCtrl.text = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _baseUrlCtrl,
                    decoration: InputDecoration(
                      labelText: 'API 地址（默认官方，可改中转/飞牛反代）',
                      hintText: AiConfig.defaultGeminiBaseUrl,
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
                  subtitle: const Text('开启后，多台设备同步时可共享 Gemini 配置，无需逐台粘贴'),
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
