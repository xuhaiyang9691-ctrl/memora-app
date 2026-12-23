/// 支持的多设备云端同步引擎类型
enum CloudSyncProvider {
  none('未开启'),
  webdav('WebDAV 网盘（坚果云 / NAS）'),
  githubGist('GitHub Gist（免费私密同步）');

  final String label;
  const CloudSyncProvider(this.label);

  static CloudSyncProvider fromName(String? name) {
    return CloudSyncProvider.values.firstWhere(
      (e) => e.name == name,
      orElse: () => CloudSyncProvider.none,
    );
  }
}

/// 多设备云端同步配置
class CloudSyncConfig {
  final CloudSyncProvider provider;

  /// 是否在启动时和每次学完卡片后自动同步
  final bool autoSync;

  // ---- WebDAV 配置（例如坚果云：https://dav.jianguoyun.com/dav/VocabDeck/）----
  final String webdavUrl;
  final String webdavUsername;
  final String webdavPassword;

  // ---- GitHub Gist 配置 ----
  final String githubToken;
  final String githubGistId;

  /// 最近一次成功同步的时间（毫秒时间戳）
  final int? lastSyncAt;

  /// 最近一次同步状态描述
  final String lastSyncMessage;

  const CloudSyncConfig({
    this.provider = CloudSyncProvider.none,
    this.autoSync = false,
    this.webdavUrl = 'https://dav.jianguoyun.com/dav/VocabDeck/sync_v2.json',
    this.webdavUsername = '',
    this.webdavPassword = '',
    this.githubToken = '',
    this.githubGistId = '',
    this.lastSyncAt,
    this.lastSyncMessage = '尚未同步',
  });

  bool get isConfigured {
    switch (provider) {
      case CloudSyncProvider.none:
        return false;
      case CloudSyncProvider.webdav:
        return webdavUrl.trim().isNotEmpty &&
            webdavUsername.trim().isNotEmpty &&
            webdavPassword.trim().isNotEmpty;
      case CloudSyncProvider.githubGist:
        return githubToken.trim().isNotEmpty;
    }
  }

  CloudSyncConfig copyWith({
    CloudSyncProvider? provider,
    bool? autoSync,
    String? webdavUrl,
    String? webdavUsername,
    String? webdavPassword,
    String? githubToken,
    String? githubGistId,
    int? lastSyncAt,
    String? lastSyncMessage,
  }) {
    return CloudSyncConfig(
      provider: provider ?? this.provider,
      autoSync: autoSync ?? this.autoSync,
      webdavUrl: webdavUrl ?? this.webdavUrl,
      webdavUsername: webdavUsername ?? this.webdavUsername,
      webdavPassword: webdavPassword ?? this.webdavPassword,
      githubToken: githubToken ?? this.githubToken,
      githubGistId: githubGistId ?? this.githubGistId,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastSyncMessage: lastSyncMessage ?? this.lastSyncMessage,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'provider': provider.name,
      'autoSync': autoSync,
      'webdavUrl': webdavUrl,
      'webdavUsername': webdavUsername,
      'webdavPassword': webdavPassword,
      'githubToken': githubToken,
      'githubGistId': githubGistId,
      'lastSyncAt': lastSyncAt,
      'lastSyncMessage': lastSyncMessage,
    };
  }

  factory CloudSyncConfig.fromJson(Map<String, dynamic> json) {
    return CloudSyncConfig(
      provider: CloudSyncProvider.fromName(json['provider']?.toString()),
      autoSync: json['autoSync'] == true,
      webdavUrl: (json['webdavUrl'] ??
              'https://dav.jianguoyun.com/dav/VocabDeck/sync_v2.json')
          .toString(),
      webdavUsername: (json['webdavUsername'] ?? '').toString(),
      webdavPassword: (json['webdavPassword'] ?? '').toString(),
      githubToken: (json['githubToken'] ?? '').toString(),
      githubGistId: (json['githubGistId'] ?? '').toString(),
      lastSyncAt: (json['lastSyncAt'] as num?)?.toInt(),
      lastSyncMessage: (json['lastSyncMessage'] ?? '尚未同步').toString(),
    );
  }
}
