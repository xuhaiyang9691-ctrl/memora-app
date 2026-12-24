import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/ai_config.dart';
import '../models/study_stats.dart';
import '../models/sync_config.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';

/// 跨设备同步快照数据结构
class SyncSnapshot {
  final int schemaVersion;
  final int exportedAt;
  final List<VocabDeck> decks;
  final List<VocabCard> cards;
  final Map<String, DailyStudyStat> stats;
  final Map<String, int> deletedDecks;
  final Map<String, int> deletedCards;
  final AiConfig? aiConfig;

  const SyncSnapshot({
    this.schemaVersion = 2,
    required this.exportedAt,
    required this.decks,
    required this.cards,
    required this.stats,
    this.deletedDecks = const {},
    this.deletedCards = const {},
    this.aiConfig,
  });

  Map<String, dynamic> toJson() {
    return {
      'format': 'vocab_deck_sync_v2',
      'schemaVersion': schemaVersion,
      'exportedAt': exportedAt,
      'decks': decks.map((d) => d.toJson()).toList(),
      'cards': cards.map((c) => c.toJson()).toList(),
      'stats': stats.map((k, v) => MapEntry(k, v.toJson())),
      'deletedDecks': deletedDecks,
      'deletedCards': deletedCards,
      if (aiConfig != null)
        'aiConfig': aiConfig!.toJson(
          includeApiKey: aiConfig!.syncApiKeyWithCloud,
        ),
    };
  }

  factory SyncSnapshot.fromJson(Map<String, dynamic> json) {
    final rawDecks = (json['decks'] as List<dynamic>?) ?? const [];
    final rawCards = (json['cards'] as List<dynamic>?) ?? const [];
    final rawStats = (json['stats'] as Map<String, dynamic>?) ?? const {};
    final rawDelDecks =
        (json['deletedDecks'] as Map<String, dynamic>?) ?? const {};
    final rawDelCards =
        (json['deletedCards'] as Map<String, dynamic>?) ?? const {};
    final rawAiConfig = json['aiConfig'] as Map<String, dynamic>?;

    return SyncSnapshot(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
      exportedAt: (json['exportedAt'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      decks: rawDecks
          .whereType<Map<String, dynamic>>()
          .map(VocabDeck.fromJson)
          .where((d) => d.id.isNotEmpty)
          .toList(),
      cards: rawCards
          .whereType<Map<String, dynamic>>()
          .map(VocabCard.fromJson)
          .where((c) => c.id.isNotEmpty)
          .toList(),
      stats: rawStats.map(
        (k, v) => MapEntry(
          k,
          DailyStudyStat.fromJson(v as Map<String, dynamic>),
        ),
      ),
      deletedDecks: rawDelDecks.map((k, v) => MapEntry(k, (v as num).toInt())),
      deletedCards: rawDelCards.map((k, v) => MapEntry(k, (v as num).toInt())),
      aiConfig: rawAiConfig != null ? AiConfig.fromJson(rawAiConfig) : null,
    );
  }
}

/// 同步结果对象
class CloudSyncResult {
  final SyncSnapshot mergedSnapshot;
  final CloudSyncConfig updatedConfig;
  final String message;

  const CloudSyncResult({
    required this.mergedSnapshot,
    required this.updatedConfig,
    required this.message,
  });
}

/// 多设备云端同步服务：支持 WebDAV（坚果云 / Nextcloud / NAS）与 GitHub Gist 双引擎 + 智能冲突合并
class CloudSyncService {
  static const String _gistFileName = 'vocab_deck_sync_v2.json';

  final http.Client _client;

  CloudSyncService({http.Client? client}) : _client = client ?? http.Client();

  /// 核心纯函数：智能合并本地与远端快照（保留最新学习进度、打卡最大值及软删除墓碑）
  static SyncSnapshot mergeSnapshots(
    SyncSnapshot local,
    SyncSnapshot remote,
  ) {
    // 1. 合并删除墓碑（取较晚的删除时间）
    final deletedDecks = <String, int>{...local.deletedDecks};
    remote.deletedDecks.forEach((id, ts) {
      deletedDecks[id] = max(deletedDecks[id] ?? 0, ts);
    });

    final deletedCards = <String, int>{...local.deletedCards};
    remote.deletedCards.forEach((id, ts) {
      deletedCards[id] = max(deletedCards[id] ?? 0, ts);
    });

    // 2. 合并词库
    final deckMap = <String, VocabDeck>{};
    for (final d in local.decks) {
      deckMap[d.id] = d;
    }
    for (final r in remote.decks) {
      final l = deckMap[r.id];
      if (l == null) {
        deckMap[r.id] = r;
      } else {
        final newer = r.updatedAt >= l.updatedAt ? r : l;
        final older = identical(newer, r) ? l : r;
        // 若较新一方主动调小了每日词量（dailyBatchSize 变小）或同一天调整了批次，以最新修改方为准，避免云同步把退回词池的词弹回
        final batchResizedDown = newer.dailyBatchSize < older.dailyBatchSize ||
            (newer.currentBatchDateKey != null &&
                newer.currentBatchDateKey == older.currentBatchDateKey &&
                newer.updatedAt > older.updatedAt &&
                newer.currentBatchCardIds.length !=
                    older.currentBatchCardIds.length);
        if (batchResizedDown) {
          deckMap[r.id] = newer;
        } else {
          // 正常跨日推进场景：词池释放游标取进度更大的一方，防止重复释放旧词
          final maxReleased = max(l.poolReleasedCount, r.poolReleasedCount);
          final poolLeader = r.poolReleasedCount > l.poolReleasedCount
              ? r
              : (l.poolReleasedCount > r.poolReleasedCount ? l : newer);
          deckMap[r.id] = newer.copyWith(
            poolReleasedCount: maxReleased,
            currentBatchDateKey: poolLeader.currentBatchDateKey,
            currentBatchCardIds: poolLeader.currentBatchCardIds,
            lastBatchCompletedDateKey: poolLeader.lastBatchCompletedDateKey ??
                newer.lastBatchCompletedDateKey,
            lastChoiceQuizCompletedBatchDateKey:
                poolLeader.lastChoiceQuizCompletedBatchDateKey ??
                    newer.lastChoiceQuizCompletedBatchDateKey,
            lastSpellingQuizCompletedBatchDateKey:
                poolLeader.lastSpellingQuizCompletedBatchDateKey ??
                    newer.lastSpellingQuizCompletedBatchDateKey,
          );
        }
      }
    }
    // 应用词库软删除墓碑：若删除时间晚于词库最后更新时间，则移除该词库
    deckMap.removeWhere((id, deck) {
      final delAt = deletedDecks[id];
      return delAt != null && delAt >= deck.updatedAt;
    });

    // 3. 合并单词卡片（按最新复习时间 / 累计复习次数保留最新 SM-2 状态）
    final cardMap = <String, VocabCard>{};
    for (final c in local.cards) {
      cardMap[c.id] = c;
    }
    for (final r in remote.cards) {
      final l = cardMap[r.id];
      if (l == null) {
        cardMap[r.id] = r;
      } else {
        cardMap[r.id] = _mergeCard(l, r);
      }
    }
    // 过滤已被删除的卡片或归属于已删除词库的卡片
    final survivingDeckIds = deckMap.keys.toSet();
    cardMap.removeWhere((id, card) {
      if (!survivingDeckIds.contains(card.deckId)) return true;
      final delAt = deletedCards[id];
      final cardLastActivity = max(card.createdAt, card.lastReviewedAt ?? 0);
      return delAt != null && delAt >= cardLastActivity;
    });

    // 4. 合并每日学习打卡统计（同一天各指标取最大值）
    final statsMap = <String, DailyStudyStat>{...local.stats};
    remote.stats.forEach((dateKey, rStat) {
      final lStat = statsMap[dateKey];
      if (lStat == null) {
        statsMap[dateKey] = rStat;
      } else {
        statsMap[dateKey] = DailyStudyStat(
          dateKey: dateKey,
          reviewedCount: max(lStat.reviewedCount, rStat.reviewedCount),
          newLearnedCount: max(lStat.newLearnedCount, rStat.newLearnedCount),
          correctCount: max(lStat.correctCount, rStat.correctCount),
          quizCount: max(lStat.quizCount, rStat.quizCount),
        );
      }
    });

    final decksList = deckMap.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final cardsList = cardMap.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    // 5. 合并可选的 AI 配置（按最新修改时间保留，且仅当远端允许同步 Key 时才覆盖本地 Key）
    AiConfig? mergedAi = local.aiConfig;
    if (remote.aiConfig != null) {
      if (mergedAi == null ||
          remote.aiConfig!.updatedAt > mergedAi.updatedAt) {
        final keepLocalKey =
            remote.aiConfig!.apiKey.isEmpty && (mergedAi?.apiKey.isNotEmpty ?? false);
        mergedAi = keepLocalKey
            ? remote.aiConfig!.copyWith(apiKey: mergedAi!.apiKey)
            : remote.aiConfig!;
      }
    }

    return SyncSnapshot(
      schemaVersion: 2,
      exportedAt: DateTime.now().millisecondsSinceEpoch,
      decks: decksList,
      cards: cardsList,
      stats: statsMap,
      deletedDecks: deletedDecks,
      deletedCards: deletedCards,
      aiConfig: mergedAi,
    );
  }

  static VocabCard _mergeCard(VocabCard a, VocabCard b) {
    final aRev = a.lastReviewedAt ?? 0;
    final bRev = b.lastReviewedAt ?? 0;
    final VocabCard primary;
    final VocabCard secondary;
    if (bRev > aRev) {
      primary = b;
      secondary = a;
    } else if (aRev > bRev) {
      primary = a;
      secondary = b;
    } else {
      final aTotal = a.correctCount + a.lapseCount;
      final bTotal = b.correctCount + b.lapseCount;
      primary = bTotal > aTotal ? b : a;
      secondary = identical(primary, b) ? a : b;
    }
    return primary.copyWith(
      isStarred: primary.isStarred || secondary.isStarred,
      correctCount: max(primary.correctCount, secondary.correctCount),
      lapseCount: max(primary.lapseCount, secondary.lapseCount),
      lastMistakeAt: (primary.lastMistakeAt != null &&
              secondary.lastMistakeAt != null)
          ? max(primary.lastMistakeAt!, secondary.lastMistakeAt!)
          : (primary.lastMistakeAt ?? secondary.lastMistakeAt),
      lastMistakeVerifyAt: (primary.lastMistakeVerifyAt != null &&
              secondary.lastMistakeVerifyAt != null)
          ? max(primary.lastMistakeVerifyAt!, secondary.lastMistakeVerifyAt!)
          : (primary.lastMistakeVerifyAt ?? secondary.lastMistakeVerifyAt),
    );
  }

  /// 执行完整双向同步：拉取远端 -> 智能合并 -> 推送最新合并结果到云端
  Future<CloudSyncResult> sync({
    required CloudSyncConfig config,
    required SyncSnapshot localSnapshot,
  }) async {
    if (!config.isConfigured) {
      throw const FormatException('请先填写完整的云同步账号配置。');
    }

    switch (config.provider) {
      case CloudSyncProvider.webdav:
        return _syncWebDav(config, localSnapshot);
      case CloudSyncProvider.githubGist:
        return _syncGitHubGist(config, localSnapshot);
      case CloudSyncProvider.none:
        throw const FormatException('尚未选择云同步服务方式。');
    }
  }

  Future<CloudSyncResult> _syncWebDav(
    CloudSyncConfig config,
    SyncSnapshot localSnapshot,
  ) async {
    final targetUri = _normalizeWebDavUri(config.webdavUrl);
    final authHeader =
        'Basic ${base64Encode(utf8.encode('${config.webdavUsername.trim()}:${config.webdavPassword.trim()}'))}';
    final headers = <String, String>{
      'Authorization': authHeader,
      'User-Agent': 'VocabDeck/2.0',
    };

    // 1. 拉取远端文件
    SyncSnapshot? remoteSnapshot;
    final getResp = await _client
        .get(targetUri, headers: headers)
        .timeout(const Duration(seconds: 20));

    if (getResp.statusCode == 200) {
      final body = utf8.decode(getResp.bodyBytes);
      if (body.trim().isNotEmpty) {
        remoteSnapshot = SyncSnapshot.fromJson(
          jsonDecode(body) as Map<String, dynamic>,
        );
      }
    } else if (getResp.statusCode == 401 || getResp.statusCode == 403) {
      throw const FormatException('WebDAV 鉴权失败（401/403），请检查账号与应用授权密码。');
    } else if (getResp.statusCode != 404) {
      throw FormatException('WebDAV 拉取失败（HTTP ${getResp.statusCode}）');
    }

    // 2. 合并数据
    final merged = remoteSnapshot != null
        ? mergeSnapshots(localSnapshot, remoteSnapshot)
        : localSnapshot;

    // 3. 若远端目录不存在，尝试 MKCOL 创建父目录（兼容坚果云等网盘）
    if (getResp.statusCode == 404) {
      await _tryCreateWebDavParentDir(targetUri, headers);
    }

    // 4. 推送合并后的完整快照
    final putResp = await _client
        .put(
          targetUri,
          headers: {
            ...headers,
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: utf8.encode(jsonEncode(merged.toJson())),
        )
        .timeout(const Duration(seconds: 25));

    if (putResp.statusCode < 200 || putResp.statusCode >= 300) {
      throw FormatException(
        'WebDAV 上传失败（HTTP ${putResp.statusCode}），请确认目录权限正确。',
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final msg = remoteSnapshot == null
        ? '首次上传成功：${merged.decks.length} 个词库，${merged.cards.length} 张卡片'
        : '双向同步成功：已合并 ${merged.decks.length} 个词库、${merged.cards.length} 张卡片';

    return CloudSyncResult(
      mergedSnapshot: merged,
      updatedConfig: config.copyWith(
        lastSyncAt: now,
        lastSyncMessage: msg,
      ),
      message: msg,
    );
  }

  Uri _normalizeWebDavUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.endsWith('.json')) {
      return Uri.parse(trimmed);
    }
    final withSlash = trimmed.endsWith('/') ? trimmed : '$trimmed/';
    return Uri.parse('${withSlash}sync_v2.json');
  }

  Future<void> _tryCreateWebDavParentDir(
    Uri fileUri,
    Map<String, String> headers,
  ) async {
    try {
      final segments = fileUri.pathSegments;
      if (segments.length <= 1) return;
      final parentUri = fileUri.replace(
        pathSegments: segments.sublist(0, segments.length - 1),
      );
      final req = http.Request('MKCOL', parentUri)..headers.addAll(headers);
      await _client.send(req).timeout(const Duration(seconds: 10));
    } catch (_) {
      // 目录已存在或服务器不允许 MKCOL 时忽略
    }
  }

  Future<CloudSyncResult> _syncGitHubGist(
    CloudSyncConfig config,
    SyncSnapshot localSnapshot,
  ) async {
    final token = config.githubToken.trim();
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'VocabDeck/2.0',
      'Content-Type': 'application/json; charset=utf-8',
    };

    String gistId = config.githubGistId.trim();
    SyncSnapshot? remoteSnapshot;

    // 1. 如未填写 Gist ID，先检索账户下是否已存在同名同步 Gist
    if (gistId.isEmpty) {
      final listResp = await _client
          .get(
            Uri.parse('https://api.github.com/gists?per_page=30'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));
      if (listResp.statusCode == 401) {
        throw const FormatException('GitHub Token 无效或缺少 gist 权限（401）。');
      }
      if (listResp.statusCode == 200) {
        final gists = jsonDecode(listResp.body) as List<dynamic>;
        for (final item in gists) {
          if (item is Map<String, dynamic>) {
            final files = item['files'] as Map<String, dynamic>?;
            if (files != null && files.containsKey(_gistFileName)) {
              gistId = item['id'].toString();
              break;
            }
          }
        }
      }
    }

    // 2. 若已存在 Gist，拉取其内容
    if (gistId.isNotEmpty) {
      final getResp = await _client
          .get(
            Uri.parse('https://api.github.com/gists/$gistId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));
      if (getResp.statusCode == 200) {
        final gistJson = jsonDecode(getResp.body) as Map<String, dynamic>;
        final files = gistJson['files'] as Map<String, dynamic>?;
        final fileObj = files?[_gistFileName] as Map<String, dynamic>?;
        String? content = fileObj?['content']?.toString();
        if (fileObj?['truncated'] == true && fileObj?['raw_url'] != null) {
          final rawResp = await _client
              .get(Uri.parse(fileObj!['raw_url'].toString()), headers: headers)
              .timeout(const Duration(seconds: 20));
          if (rawResp.statusCode == 200) {
            content = utf8.decode(rawResp.bodyBytes);
          }
        }
        if (content != null && content.trim().isNotEmpty) {
          remoteSnapshot = SyncSnapshot.fromJson(
            jsonDecode(content) as Map<String, dynamic>,
          );
        }
      } else if (getResp.statusCode == 401) {
        throw const FormatException('GitHub Token 鉴权失败（401）。');
      }
    }

    // 3. 合并快照
    final merged = remoteSnapshot != null
        ? mergeSnapshots(localSnapshot, remoteSnapshot)
        : localSnapshot;
    final serialized = jsonEncode(merged.toJson());

    // 4. 创建或更新私密 Gist
    if (gistId.isEmpty) {
      final createResp = await _client
          .post(
            Uri.parse('https://api.github.com/gists'),
            headers: headers,
            body: jsonEncode({
              'description': 'Memora 多设备学习数据同步',
              'public': false,
              'files': {
                _gistFileName: {'content': serialized},
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (createResp.statusCode < 200 || createResp.statusCode >= 300) {
        throw FormatException('创建私密 Gist 失败（HTTP ${createResp.statusCode}）');
      }
      final created = jsonDecode(createResp.body) as Map<String, dynamic>;
      gistId = created['id'].toString();
    } else {
      final patchResp = await _client
          .patch(
            Uri.parse('https://api.github.com/gists/$gistId'),
            headers: headers,
            body: jsonEncode({
              'files': {
                _gistFileName: {'content': serialized},
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (patchResp.statusCode < 200 || patchResp.statusCode >= 300) {
        throw FormatException('更新 Gist 失败（HTTP ${patchResp.statusCode}）');
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final msg = remoteSnapshot == null
        ? '已创建云端同步节点（Gist: ${gistId.substring(0, min(8, gistId.length))}）'
        : 'GitHub Gist 双向同步成功：${merged.decks.length} 个词库，${merged.cards.length} 张卡片';

    return CloudSyncResult(
      mergedSnapshot: merged,
      updatedConfig: config.copyWith(
        githubGistId: gistId,
        lastSyncAt: now,
        lastSyncMessage: msg,
      ),
      message: msg,
    );
  }
}
