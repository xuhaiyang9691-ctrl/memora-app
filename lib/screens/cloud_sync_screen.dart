import 'package:flutter/material.dart';

import '../models/sync_config.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 多设备云端同步中心（支持 WebDAV 坚果云/NAS 与 GitHub Gist 双引擎）
class CloudSyncScreen extends StatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  State<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends State<CloudSyncScreen> {
  late CloudSyncProvider _provider;
  late bool _autoSync;
  late final TextEditingController _webdavUrlCtrl;
  late final TextEditingController _webdavUserCtrl;
  late final TextEditingController _webdavPassCtrl;
  late final TextEditingController _githubTokenCtrl;
  late final TextEditingController _githubGistCtrl;

  bool _obscureSecret = true;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final cfg = AppScope.read(context).syncConfig;
      _provider = cfg.provider;
      _autoSync = cfg.autoSync;
      _webdavUrlCtrl = TextEditingController(text: cfg.webdavUrl);
      _webdavUserCtrl = TextEditingController(text: cfg.webdavUsername);
      _webdavPassCtrl = TextEditingController(text: cfg.webdavPassword);
      _githubTokenCtrl = TextEditingController(text: cfg.githubToken);
      _githubGistCtrl = TextEditingController(text: cfg.githubGistId);
    }
  }

  @override
  void dispose() {
    _webdavUrlCtrl.dispose();
    _webdavUserCtrl.dispose();
    _webdavPassCtrl.dispose();
    _githubTokenCtrl.dispose();
    _githubGistCtrl.dispose();
    super.dispose();
  }

  CloudSyncConfig _collectConfig(CloudSyncConfig current) {
    return current.copyWith(
      provider: _provider,
      autoSync: _autoSync,
      webdavUrl: _webdavUrlCtrl.text.trim(),
      webdavUsername: _webdavUserCtrl.text.trim(),
      webdavPassword: _webdavPassCtrl.text.trim(),
      githubToken: _githubTokenCtrl.text.trim(),
      githubGistId: _githubGistCtrl.text.trim(),
    );
  }

  Future<void> _saveOnly() async {
    final store = AppScope.read(context);
    await store.updateSyncConfig(_collectConfig(store.syncConfig));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('云同步配置已保存')),
      );
    }
  }

  Future<void> _saveAndSync() async {
    final store = AppScope.read(context);
    final next = _collectConfig(store.syncConfig);
    await store.updateSyncConfig(next);
    final msg = await store.syncNow();
    if (mounted) {
      // 同步后若自动生成了 Gist ID，回填到输入框方便另一台设备查看
      if (store.syncConfig.githubGistId.isNotEmpty &&
          _githubGistCtrl.text != store.syncConfig.githubGistId) {
        _githubGistCtrl.text = store.syncConfig.githubGistId;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  String _formatSyncTime(int? ts) {
    if (ts == null) return '从未同步';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${pad(dt.month)}-${pad(dt.day)} ${pad(dt.hour)}:${pad(dt.minute)}:${pad(dt.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cfg = store.syncConfig;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('多设备云端同步'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 同步状态总览卡片
          Card(
            color: cs.primaryContainer.withAlpha(110),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        store.isSyncing
                            ? Icons.sync_rounded
                            : (cfg.isConfigured
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_off_rounded),
                        color: cs.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        store.isSyncing
                            ? '正在与云端合并数据...'
                            : (cfg.isConfigured ? '云端同步已就绪' : '尚未配置云端同步'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '上次同步时间：${_formatSyncTime(cfg.lastSyncAt)}',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '状态：${cfg.lastSyncMessage}',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 同步方式选择
          Text(
            '选择同步服务',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<CloudSyncProvider>(
            segments: const [
              ButtonSegment(
                value: CloudSyncProvider.none,
                label: Text('关闭'),
                icon: Icon(Icons.cloud_off_outlined, size: 18),
              ),
              ButtonSegment(
                value: CloudSyncProvider.webdav,
                label: Text('WebDAV'),
                icon: Icon(Icons.dns_outlined, size: 18),
              ),
              ButtonSegment(
                value: CloudSyncProvider.githubGist,
                label: Text('GitHub'),
                icon: Icon(Icons.code_rounded, size: 18),
              ),
            ],
            selected: {_provider},
            onSelectionChanged: (set) => setState(() => _provider = set.first),
          ),

          const SizedBox(height: 16),

          if (_provider == CloudSyncProvider.webdav) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'WebDAV 配置（支持飞牛 NAS / 坚果云 / 群晖等）',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '在多台手机/平板/电脑填入相同的 WebDAV 地址、账号和密码，即可自动双向合并全部词库、SM-2 复习进度、每日更新游标与打卡统计。',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.storage_rounded, size: 16),
                          label: const Text('飞牛 fnOS 模板'),
                          onPressed: () {
                            _webdavUrlCtrl.text =
                                'http://192.168.1.100:5005/VocabDeck/sync_v2.json';
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.cloud_outlined, size: 16),
                          label: const Text('坚果云模板'),
                          onPressed: () {
                            _webdavUrlCtrl.text =
                                'https://dav.jianguoyun.com/dav/VocabDeck/sync_v2.json';
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _webdavUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'WebDAV 同步文件地址 *',
                        hintText:
                            'https://dav.jianguoyun.com/dav/VocabDeck/sync_v2.json',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _webdavUserCtrl,
                      decoration: const InputDecoration(
                        labelText: '账号 / 邮箱 *',
                        hintText: '你的坚果云或 NAS 账号',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _webdavPassCtrl,
                      obscureText: _obscureSecret,
                      decoration: InputDecoration(
                        labelText: '应用授权密码 *',
                        hintText: '坚果云「安全选项 -> 第三方应用管理」生成的密码',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureSecret
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscureSecret = !_obscureSecret),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (_provider == CloudSyncProvider.githubGist) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'GitHub Gist 免费私密同步',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '在 GitHub Settings -> Developer settings -> Personal access tokens 创建一个勾选了 gist 权限的 Token，多台设备填写同一个 Token 即可自动发现并同步同一份私密 Gist。',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _githubTokenCtrl,
                      obscureText: _obscureSecret,
                      decoration: InputDecoration(
                        labelText: 'GitHub Personal Access Token *',
                        hintText: 'ghp_xxxxxxxxxxxx',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureSecret
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscureSecret = !_obscureSecret),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _githubGistCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Gist ID（可选，首次同步自动创建并回填）',
                        hintText: '留空将自动查找或新建私密 Gist',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (_provider != CloudSyncProvider.none) ...[
            const SizedBox(height: 12),
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.autorenew_rounded),
                title: const Text('自动双向云同步'),
                subtitle: const Text('打开 App 时自动拉取最新进度，学完卡片后自动静默推送'),
                value: _autoSync,
                onChanged: (v) => setState(() => _autoSync = v),
              ),
            ),
          ],

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: store.isSyncing ? null : _saveOnly,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('仅保存配置'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed:
                      (_provider == CloudSyncProvider.none || store.isSyncing)
                          ? null
                          : _saveAndSync,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: store.isSyncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync_rounded),
                  label: Text(store.isSyncing ? '同步中...' : '保存并立即同步'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          // 多设备同步原理说明卡片
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: AppTheme.successColor,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '智能冲突合并说明',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '• 手机 A 和平板 B 同时离线背词后同步，不会互相覆盖，系统会按每张卡片的最新复习时间戳保留最完整的 SM-2 记忆进度。\n'
                    '• 在任意一台设备删除词库组或卡片后，其他设备同步时会自动对齐删除状态。\n'
                    '• 6,000 词英语与 3,000 词日语的「每日自动更新」进度与打卡天数也会全端保持一致。',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
