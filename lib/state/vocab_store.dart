import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/seed_decks.dart';
import '../data/seed_phrases.dart';
import '../models/ai_config.dart';
import '../models/phonics_segment.dart';
import '../models/study_stats.dart';
import '../models/sync_config.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../services/cloud_sync_service.dart';
import '../services/gemini_bridge_service.dart';
import '../services/gemini_service.dart';
import '../services/import_export_service.dart';
import '../services/ipa_audio_service.dart';
import '../services/phonics_splitter.dart';
import '../services/sm2_service.dart';
import '../services/storage_service.dart';
import '../services/tts_service.dart';
import '../services/word_pool_service.dart';
import '../utils/date_utils.dart';

/// 词库今日自动更新批次进度摘要
class DailyBatchStatus {
  final int doneCount;
  final int totalCount;
  final String? batchDateKey;
  final String? completedDateKey;
  final int releasedTotal;
  final int poolTotal;
  final bool autoUpdateEnabled;
  final int batchSize;

  const DailyBatchStatus({
    required this.doneCount,
    required this.totalCount,
    required this.batchDateKey,
    required this.completedDateKey,
    required this.releasedTotal,
    required this.poolTotal,
    required this.autoUpdateEnabled,
    required this.batchSize,
  });

  bool get isCompleted =>
      completedDateKey != null || (totalCount > 0 && doneCount >= totalCount);
}

/// 全局应用状态容器（V3.0：支持 6000 英语/1000 词组/3000 日语每日自动更新、全库查词、多设备云同步及自由增删）
class VocabStore extends ChangeNotifier {
  static const int currentSchemaVersion = 3;

  final StorageService _storage;
  final TtsService _tts;
  final IpaAudioService _ipaAudio;
  final WordPoolService _wordPool;
  final CloudSyncService _cloudSync;
  final GeminiService _gemini;
  final Random _random = Random();

  bool _isLoading = true;
  bool _isSyncing = false;
  List<VocabDeck> _decks = [];
  List<VocabCard> _cards = [];
  Map<String, DailyStudyStat> _stats = {};
  AppSettings _settings = const AppSettings();
  CloudSyncConfig _syncConfig = const CloudSyncConfig();
  AiConfig _aiConfig = const AiConfig();
  List<AiTutorMessage> _tutorMessages = [];
  Set<String> _masteredKana = <String>{};
  Map<String, int> _deletedDecks = {};
  Map<String, int> _deletedCards = {};

  /// 最近一次自动更新提示消息（供首页横幅展示）
  String? _dailyUpdateBanner;
  Timer? _autoSyncDebounce;

  VocabStore({
    StorageService? storage,
    TtsService? tts,
    IpaAudioService? ipaAudio,
    WordPoolService? wordPool,
    CloudSyncService? cloudSync,
    GeminiService? gemini,
  })  : _storage = storage ?? StorageService(),
        _tts = tts ?? TtsService(),
        _ipaAudio = ipaAudio ?? IpaAudioService(),
        _wordPool = wordPool ?? WordPoolService(),
        _cloudSync = cloudSync ?? CloudSyncService(),
        _gemini = gemini ?? GeminiService();

  IpaAudioService get ipaAudio => _ipaAudio;
  WordPoolService get wordPool => _wordPool;
  GeminiService get gemini => _gemini;

  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  List<VocabDeck> get decks => List.unmodifiable(_decks);
  List<VocabCard> get cards => List.unmodifiable(_cards);
  Map<String, DailyStudyStat> get stats => Map<String, DailyStudyStat>.unmodifiable(_stats);
  AppSettings get settings => _settings;
  CloudSyncConfig get syncConfig => _syncConfig;
  AiConfig get aiConfig => _aiConfig;
  List<AiTutorMessage> get tutorMessages => List.unmodifiable(_tutorMessages);
  Set<String> get masteredKana => Set<String>.unmodifiable(_masteredKana);
  String? get dailyUpdateBanner => _dailyUpdateBanner;

  void dismissDailyUpdateBanner() {
    if (_dailyUpdateBanner != null) {
      _dailyUpdateBanner = null;
      notifyListeners();
    }
  }

  /// 初始化：读取本地持久化数据，处理首次启动 / V1->V2 迁移 / 每日自动更新检查 / 自动云同步
  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    try {
      final initialized = await _storage.isInitialized();
      if (!initialized) {
        _decks = SeedData.buildDecks();
        // 英语高频（6000 词池）、常见英语词组（1000 词池）与日语常用（3000 词池）均按每日自动更新从离线词池释放第一批，
        // 其余精选词库直接载入内置卡片
        _cards = SeedData.buildCards()
            .where((c) =>
                c.deckId != 'deck_en_core' &&
                c.deckId != SeedPhrases.deckId &&
                c.deckId != 'deck_ja_n5n4')
            .toList();
        _stats = {};
        _settings = const AppSettings();
        _syncConfig = const CloudSyncConfig();
        _deletedDecks = {};
        _deletedCards = {};

        await _releaseInitialPoolBatches();
        await _persistAll();
        await _storage.markInitialized();
        await _storage.setSchemaVersion(currentSchemaVersion);
      } else {
        _decks = await _storage.loadDecks();
        _cards = await _storage.loadCards();
        _stats = await _storage.loadStats();
        _settings = await _storage.loadSettings();
        _syncConfig = await _storage.loadSyncConfig();
        _aiConfig = await _storage.loadAiConfig();
        _tutorMessages = await _storage.loadTutorHistory();
        _masteredKana = await _storage.loadMasteredKana();
        _deletedDecks = await _storage.loadDeletedDecks();
        _deletedCards = await _storage.loadDeletedCards();

        final schemaVer = await _storage.getSchemaVersion();
        if (schemaVer < 2) {
          await _migrateFromV1ToV2();
        }
        if (schemaVer < currentSchemaVersion) {
          await _migrateFromV2ToV3();
          await _storage.setSchemaVersion(currentSchemaVersion);
        }

        // 检查是否满足「前一批次已完成练习且已到次日」条件，自动解锁下一批新词
        await checkAndRunDailyAutoUpdates();

        // 启动自检：若任意每日更新词库的批次数量与设定 dailyBatchSize 不一致（或老版本残留多余未学卡片如词组 80 条），立即对齐
        if (await _sanitizeAutoUpdateDecks()) {
          await _persistAll();
        }
      }
    } catch (e) {
      debugPrint('初始化数据失败，回退内置默认词库: $e');
      _decks = SeedData.buildDecks();
      _cards = SeedData.buildCards();
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    // 若已配置并开启自动云同步，在首屏渲染后后台静默拉取合并
    if (_syncConfig.autoSync && _syncConfig.isConfigured) {
      unawaited(syncNow(silent: true));
    }
  }

  /// V1 -> V2 平滑升级：为英语高频与日语词库绑定 6000/3000 离线大词池，并补齐「常见英语词组」词库
  Future<void> _migrateFromV1ToV2() async {
    final today = StudyDateUtils.todayKey();
    final now = DateTime.now().millisecondsSinceEpoch;

    for (int i = 0; i < _decks.length; i++) {
      final d = _decks[i];
      if (d.id == 'deck_en_core' && !d.hasWordPool) {
        final existingCards = cardsInDeck(d.id);
        final allReviewed = existingCards.isNotEmpty &&
            existingCards.every((c) => c.lastReviewedAt != null);
        _decks[i] = d.copyWith(
          description: '内置 6,000 个高频英语核心词，完成当日练习后次日自动更新下一批',
          poolAssetPath: WordPoolService.english6000Asset,
          poolTotalCount: 6000,
          dailyAutoUpdate: true,
          dailyBatchSize: 20,
          poolReleasedCount: existingCards.length,
          currentBatchDateKey: today,
          currentBatchCardIds: existingCards.map((c) => c.id).toList(),
          lastBatchCompletedDateKey: allReviewed ? today : null,
          updatedAt: now,
        );
      } else if (d.id == 'deck_ja_n5n4' && !d.hasWordPool) {
        final existingCards = cardsInDeck(d.id);
        final allReviewed = existingCards.isNotEmpty &&
            existingCards.every((c) => c.lastReviewedAt != null);
        _decks[i] = d.copyWith(
          name: '日语常用核心词汇',
          description: '内置 3,000 个日语 N5–N3 高频常用词，完成当日练习后次日自动更新',
          poolAssetPath: WordPoolService.japaneseCommonAsset,
          poolTotalCount: 3000,
          dailyAutoUpdate: true,
          dailyBatchSize: 20,
          poolReleasedCount: existingCards.length,
          currentBatchDateKey: today,
          currentBatchCardIds: existingCards.map((c) => c.id).toList(),
          lastBatchCompletedDateKey: allReviewed ? today : null,
          updatedAt: now,
        );
      }
    }

    // 若用户未手动删除过且尚无「常见英语词组与短语」词库，自动补入
    final hasPhrasesDeck = _decks.any((d) => d.id == SeedPhrases.deckId);
    if (!hasPhrasesDeck && !_deletedDecks.containsKey(SeedPhrases.deckId)) {
      final seedPhrasesDeck = SeedData.buildDecks()
          .firstWhere((d) => d.id == SeedPhrases.deckId);
      _decks.insert(min(1, _decks.length), seedPhrasesDeck);
      _cards.addAll(SeedPhrases.buildCards());
    }

    await _persistAll();
  }

  /// V2 -> V3 平滑升级：将「常见英语词组与短语」接入 1,000 词组离线词池并开启每日自动更新
  Future<void> _migrateFromV2ToV3() async {
    final today = StudyDateUtils.todayKey();
    final now = DateTime.now().millisecondsSinceEpoch;
    bool changed = false;

    for (int i = 0; i < _decks.length; i++) {
      final d = _decks[i];
      if (d.id == SeedPhrases.deckId && !d.hasWordPool) {
        final existingCards = cardsInDeck(d.id);
        final batchSize = _settings.dailyGoal.clamp(1, 200);
        final allReviewed = existingCards.isNotEmpty &&
            existingCards.every((c) => c.lastReviewedAt != null);
        _decks[i] = d.copyWith(
          description: '内置 1,000 组常见英语短语与搭配，完成当日练习后次日自动更新下一批',
          poolAssetPath: WordPoolService.englishPhrasesAsset,
          poolTotalCount: 1000,
          dailyAutoUpdate: true,
          dailyBatchSize: batchSize,
          poolReleasedCount: existingCards.length,
          currentBatchDateKey: today,
          currentBatchCardIds: existingCards.map((c) => c.id).toList(),
          lastBatchCompletedDateKey: allReviewed ? today : null,
          updatedAt: now,
        );
        changed = true;
      }
    }

    if (changed) {
      await _persistAll();
    }
  }

  /// 为绑定了离线词池且尚未释放任何批次的词库，释放第 1 天首批新词
  Future<void> _releaseInitialPoolBatches({DateTime? now}) async {
    final today = StudyDateUtils.todayKey(now);
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;

    for (int i = 0; i < _decks.length; i++) {
      final deck = _decks[i];
      if (!deck.hasWordPool || deck.poolReleasedCount > 0) continue;

      try {
        final existingWords = cardsInDeck(deck.id)
            .map((c) => c.word.trim().toLowerCase())
            .toSet();
        final sliced = await _wordPool.sliceCards(
          assetPath: deck.poolAssetPath!,
          deckId: deck.id,
          startIndex: 0,
          count: deck.dailyBatchSize,
          existingWordsLower: existingWords,
        );
        if (sliced.cards.isNotEmpty) {
          _cards.addAll(sliced.cards);
          _decks[i] = deck.copyWith(
            poolTotalCount: sliced.totalCount,
            poolReleasedCount: sliced.nextIndex,
            currentBatchDateKey: today,
            currentBatchCardIds: sliced.cards.map((c) => c.id).toList(),
            clearLastBatchCompletedDateKey: true,
            updatedAt: nowMs,
          );
        }
      } catch (e) {
        debugPrint('释放词池首批失败 (${deck.id}): $e');
      }
    }
  }

  /// 核心逻辑：检查并执行「每日自动更新」
  /// 规则：仅当本批次已全部完成练习（lastBatchCompletedDateKey != null）且进入次日（today > lastBatchCompletedDateKey）时自动解锁下一批；
  /// 如果没有完成学习，则严格保持不更新！
  Future<List<String>> checkAndRunDailyAutoUpdates({DateTime? now}) async {
    final currentNow = now ?? DateTime.now();
    final today = StudyDateUtils.todayKey(currentNow);
    final nowMs = currentNow.millisecondsSinceEpoch;
    final updatedNotices = <String>[];
    bool changed = false;

    for (int i = 0; i < _decks.length; i++) {
      final deck = _decks[i];
      if (!deck.dailyAutoUpdate || !deck.hasMorePoolWords) continue;

      // 首次还未释放任何词的情况
      if (deck.poolReleasedCount == 0) {
        await _releaseInitialPoolBatches(now: currentNow);
        changed = true;
        continue;
      }

      // 严格判定：必须先完成上一批练习，并且当前日期晚于完成日期与上批发布日期
      final completedDate = deck.lastBatchCompletedDateKey;
      final batchDate = deck.currentBatchDateKey;
      final completedPreviously =
          completedDate != null && today.compareTo(completedDate) > 0;
      final isNewDayFromBatch =
          batchDate == null || today.compareTo(batchDate) > 0;

      if (!completedPreviously || !isNewDayFromBatch) {
        continue;
      }

      try {
        final existingWords = cardsInDeck(deck.id)
            .map((c) => c.word.trim().toLowerCase())
            .toSet();
        final sliced = await _wordPool.sliceCards(
          assetPath: deck.poolAssetPath!,
          deckId: deck.id,
          startIndex: deck.poolReleasedCount,
          count: deck.dailyBatchSize,
          existingWordsLower: existingWords,
        );
        if (sliced.cards.isNotEmpty) {
          _cards.insertAll(0, sliced.cards);
          _decks[i] = deck.copyWith(
            poolTotalCount: sliced.totalCount,
            poolReleasedCount: sliced.nextIndex,
            currentBatchDateKey: today,
            currentBatchCardIds: sliced.cards.map((c) => c.id).toList(),
            clearLastBatchCompletedDateKey: true,
            updatedAt: nowMs,
          );
          updatedNotices.add('${deck.name} +${sliced.cards.length} 词');
          changed = true;
        }
      } catch (e) {
        debugPrint('每日自动更新词库失败 (${deck.id}): $e');
      }
    }

    if (changed) {
      if (updatedNotices.isNotEmpty) {
        _dailyUpdateBanner = '今日已自动更新新词：${updatedNotices.join("，")}';
      }
      await _persistDecksAndCards();
      notifyListeners();
    }
    return updatedNotices;
  }

  /// 检查某个词库的当前批次是否已全部完成练习；若刚完成则锁定完成日期以触发次日自动更新
  bool _refreshBatchCompletionForDeck(String deckId, {DateTime? now}) {
    final idx = _decks.indexWhere((d) => d.id == deckId);
    if (idx == -1) return false;
    final deck = _decks[idx];
    if (!deck.dailyAutoUpdate ||
        !deck.hasWordPool ||
        deck.currentBatchCardIds.isEmpty ||
        deck.lastBatchCompletedDateKey != null) {
      return false;
    }

    final batchSet = deck.currentBatchCardIds.toSet();
    final batchCards = _cards.where((c) => batchSet.contains(c.id)).toList();
    if (batchCards.isEmpty) return false;

    final allPracticed = batchCards.every((c) => c.lastReviewedAt != null);
    if (!allPracticed) return false;

    final today = StudyDateUtils.todayKey(now);
    _decks[idx] = deck.copyWith(
      lastBatchCompletedDateKey: today,
      updatedAt: (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
    _dailyUpdateBanner =
        '🎉《${deck.name}》今日批次已全部学完，明天打开将自动更新下一批 +${deck.dailyBatchSize} 词！';
    return true;
  }

  /// 查询词库当前每日自动更新批次的进度
  DailyBatchStatus? dailyBatchStatusForDeck(String deckId) {
    final deck = deckById(deckId);
    if (deck == null || !deck.hasWordPool) return null;

    final batchIds = deck.currentBatchCardIds.toSet();
    final batchCards = _cards.where((c) => batchIds.contains(c.id)).toList();
    final done = batchCards.where((c) => c.lastReviewedAt != null).length;

    return DailyBatchStatus(
      doneCount: done,
      totalCount: batchCards.length,
      batchDateKey: deck.currentBatchDateKey,
      completedDateKey: deck.lastBatchCompletedDateKey,
      releasedTotal: deck.poolReleasedCount,
      poolTotal: deck.poolTotalCount,
      autoUpdateEnabled: deck.dailyAutoUpdate,
      batchSize: deck.dailyBatchSize,
    );
  }

  /// 调整词库的每日自动更新开关与每次释放词数（修改词量时自动实时同步当前批次：调小退池、调大补池）
  Future<void> updateDeckDailySettings(
    String deckId, {
    bool? dailyAutoUpdate,
    int? dailyBatchSize,
  }) async {
    final idx = _decks.indexWhere((d) => d.id == deckId);
    if (idx == -1) return;
    final clampedSize = dailyBatchSize?.clamp(1, 200);
    _decks[idx] = _decks[idx].copyWith(
      dailyAutoUpdate: dailyAutoUpdate ?? _decks[idx].dailyAutoUpdate,
      dailyBatchSize: clampedSize ?? _decks[idx].dailyBatchSize,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );

    if (clampedSize != null && _decks[idx].hasWordPool) {
      await _reconcileCurrentBatchToSize(idx);
    }

    notifyListeners();
    await _persistDecksAndCards();
    await _storage.saveDeletedCards(_deletedCards);
    _scheduleAutoSync();
  }

  /// 全局自由设置每天学习的单词数量（可选同步应用到所有开启每日自动更新的大词池并立刻同步当前批次）
  Future<void> updateDailyLearningCount(
    int count, {
    bool syncToAutoUpdateDecks = true,
  }) async {
    final safeGoal = count.clamp(1, 500);
    _settings = _settings.copyWith(dailyGoal: safeGoal);

    bool decksChanged = false;
    if (syncToAutoUpdateDecks) {
      final poolBatch = safeGoal.clamp(1, 200);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      for (int i = 0; i < _decks.length; i++) {
        if (_decks[i].hasWordPool && _decks[i].dailyAutoUpdate) {
          _decks[i] = _decks[i].copyWith(
            dailyBatchSize: poolBatch,
            updatedAt: nowMs,
          );
          await _reconcileCurrentBatchToSize(i);
          decksChanged = true;
        }
      }
    }

    notifyListeners();
    await Future.wait([
      _storage.saveSettings(_settings),
      if (decksChanged) _storage.saveDecks(_decks),
      if (decksChanged) _storage.saveCards(_cards),
    ]);
    if (decksChanged) {
      await _storage.saveDeletedCards(_deletedCards);
      _scheduleAutoSync();
    }
  }

  /// 对全部每日自动更新词库进行一致性校验与修复（清理旧版迁移残留的冗余未学卡片、对齐批次词量）
  Future<bool> _sanitizeAutoUpdateDecks() async {
    bool changed = false;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (int i = 0; i < _decks.length; i++) {
      final d = _decks[i];
      if (!d.hasWordPool || !d.dailyAutoUpdate) continue;

      final deckCards = cardsInDeck(d.id);
      final validBatchIds = d.currentBatchCardIds
          .where((id) => deckCards.any((c) => c.id == id))
          .toList();

      // 清理旧版本迁移/同步残留的不在当前批次内且从未学过也未收藏的冗余卡片（解决如常见词组多出 60 条变“学 80”问题）
      final batchSet = validBatchIds.toSet();
      final orphanUnstudied = deckCards
          .where(
            (c) =>
                !batchSet.contains(c.id) &&
                c.lastReviewedAt == null &&
                !c.isStarred,
          )
          .toList();
      if (orphanUnstudied.isNotEmpty) {
        final removeIds = orphanUnstudied.map((c) => c.id).toSet();
        _cards.removeWhere((c) => removeIds.contains(c.id));
        for (final id in removeIds) {
          _deletedCards[id] = nowMs;
        }
        changed = true;
      }

      if (validBatchIds.length != d.currentBatchCardIds.length) {
        _decks[i] = d.copyWith(
          currentBatchCardIds: validBatchIds,
          updatedAt: nowMs,
        );
        changed = true;
      }

      final updatedDeck = _decks[i];
      final batchCards = _cards
          .where((c) => updatedDeck.currentBatchCardIds.contains(c.id))
          .toList();
      final hasUnstudiedInBatch =
          batchCards.any((c) => c.lastReviewedAt == null);
      if (updatedDeck.currentBatchCardIds.length != updatedDeck.dailyBatchSize &&
          (hasUnstudiedInBatch ||
              updatedDeck.currentBatchCardIds.length <
                  updatedDeck.dailyBatchSize)) {
        await _reconcileCurrentBatchToSize(i);
        changed = true;
      }
    }
    return changed;
  }

  /// 核心同步方法：将词库当前批次的词数实时对齐到最新的 dailyBatchSize
  /// - 若新目标大于当前批次：立即从离线词池补足差额
  /// - 若新目标小于当前批次：将多余且尚未学习/未收藏的新词安全退回离线词池、记录墓碑防同步回弹，并同步刷新进度
  Future<void> _reconcileCurrentBatchToSize(int deckIdx) async {
    final deck = _decks[deckIdx];
    if (!deck.hasWordPool) return;

    final targetSize = deck.dailyBatchSize;
    final cardById = {for (final c in _cards) c.id: c};
    final currentIds = deck.currentBatchCardIds
        .where((id) => cardById.containsKey(id))
        .toList();
    final currentLen = currentIds.length;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // 顺手清理不在当前批次内且未学/未收藏的冗余卡片（防止老数据“学 80”）
    final batchSet = currentIds.toSet();
    final orphanIds = _cards
        .where(
          (c) =>
              c.deckId == deck.id &&
              !batchSet.contains(c.id) &&
              c.lastReviewedAt == null &&
              !c.isStarred,
        )
        .map((c) => c.id)
        .toSet();
    if (orphanIds.isNotEmpty) {
      _cards.removeWhere((c) => orphanIds.contains(c.id));
      for (final oid in orphanIds) {
        _deletedCards[oid] = nowMs;
      }
    }

    if (targetSize > currentLen && deck.hasMorePoolWords) {
      // 调大：立刻从词池补齐差额
      final need = targetSize - currentLen;
      final existingWords = cardsInDeck(deck.id)
          .map((c) => c.word.trim().toLowerCase())
          .toSet();
      final sliced = await _wordPool.sliceCards(
        assetPath: deck.poolAssetPath!,
        deckId: deck.id,
        startIndex: deck.poolReleasedCount,
        count: need,
        existingWordsLower: existingWords,
      );
      if (sliced.cards.isNotEmpty) {
        _cards.insertAll(0, sliced.cards);
        _decks[deckIdx] = deck.copyWith(
          poolTotalCount: sliced.totalCount,
          poolReleasedCount: sliced.nextIndex,
          currentBatchCardIds: [
            ...currentIds,
            ...sliced.cards.map((c) => c.id),
          ],
          clearLastBatchCompletedDateKey: true,
          updatedAt: nowMs,
        );
      }
    } else if (targetSize < currentLen) {
      // 调小：优先从批次尾部退回尚未学习的新词（即使已被标星仅保留已学词，保证用户减到 10 个时立刻变成 10 个）
      final excess = currentLen - targetSize;
      final toRemoveIds = <String>{};

      for (int i = currentIds.length - 1;
          i >= 0 && toRemoveIds.length < excess;
          i--) {
        final cid = currentIds[i];
        final card = cardById[cid];
        if (card != null && card.lastReviewedAt == null && !card.isStarred) {
          toRemoveIds.add(cid);
        }
      }
      // 如果因为标星原因仍超出目标，继续退回未学卡
      if (toRemoveIds.length < excess) {
        for (int i = currentIds.length - 1;
            i >= 0 && toRemoveIds.length < excess;
            i--) {
          final cid = currentIds[i];
          final card = cardById[cid];
          if (card != null && card.lastReviewedAt == null) {
            toRemoveIds.add(cid);
          }
        }
      }

      if (toRemoveIds.isNotEmpty) {
        _cards.removeWhere((c) => toRemoveIds.contains(c.id));
        // 关键：记录软删除墓碑，彻底防止飞牛云同步把退回的卡片又拉回来！
        for (final rid in toRemoveIds) {
          _deletedCards[rid] = nowMs;
        }
        final remainingIds =
            currentIds.where((id) => !toRemoveIds.contains(id)).toList();
        final newReleased = max(
          cardsInDeck(deck.id).length,
          max(0, deck.poolReleasedCount - toRemoveIds.length),
        );

        final remainingCards =
            _cards.where((c) => remainingIds.contains(c.id)).toList();
        final nowAllDone = remainingCards.isNotEmpty &&
            remainingCards.every((c) => c.lastReviewedAt != null);

        _decks[deckIdx] = deck.copyWith(
          poolReleasedCount: newReleased,
          currentBatchCardIds: remainingIds,
          lastBatchCompletedDateKey: nowAllDone
              ? (deck.lastBatchCompletedDateKey ?? StudyDateUtils.todayKey())
              : null,
          clearLastBatchCompletedDateKey: !nowAllDone,
          updatedAt: nowMs,
        );
      }
    }
  }

  /// 兼容保留：外部主动调用补齐当前批次差额
  Future<int> topUpCurrentBatchForDeck(String deckId) async {
    final idx = _decks.indexWhere((d) => d.id == deckId);
    if (idx == -1) return 0;
    final before = _decks[idx].currentBatchCardIds.length;
    await _reconcileCurrentBatchToSize(idx);
    final after = _decks[idx].currentBatchCardIds.length;
    if (after > before) {
      notifyListeners();
      await _persistDecksAndCards();
      _scheduleAutoSync();
    }
    return max(0, after - before);
  }

  // ===================== 查询与统计 =====================

  VocabDeck? deckById(String id) {
    for (final d in _decks) {
      if (d.id == id) return d;
    }
    return null;
  }

  List<VocabCard> cardsInDeck(String deckId) {
    return _cards.where((c) => c.deckId == deckId).toList();
  }

  /// 词库今日待学数量：
  /// - 对开启每日自动更新的大词池，精准显示「当前批次未学词 + 已到期历史复习词」（绝不会把冗余未学词算成“学 80”）
  int dueCountForDeck(String deckId) {
    final now = DateTime.now();
    final deck = deckById(deckId);
    if (deck != null && deck.hasWordPool && deck.dailyAutoUpdate) {
      final batchSet = deck.currentBatchCardIds.toSet();
      return _cards.where((c) {
        if (c.deckId != deckId) return false;
        if (c.lastReviewedAt == null) {
          return batchSet.contains(c.id);
        }
        return c.isDue(now);
      }).length;
    }
    return _cards.where((c) => c.deckId == deckId && c.isDue(now)).length;
  }

  /// 获取用户真正已经学过的卡片（至少在翻卡中学习/复习过 1 次），用于与每日计划联动的巩固测验
  List<VocabCard> learnedCards({String? deckId, bool dailyPlanOnly = false}) {
    final dailyDeckIds = dailyPlanOnly
        ? _decks
            .where((d) => d.hasWordPool && d.dailyAutoUpdate)
            .map((d) => d.id)
            .toSet()
        : null;
    return _cards.where((c) {
      if (c.lastReviewedAt == null) return false;
      if (deckId != null && c.deckId != deckId) return false;
      if (dailyDeckIds != null && !dailyDeckIds.contains(c.deckId)) {
        return false;
      }
      return true;
    }).toList();
  }

  /// 全局已学总词数（用于巩固实战营角标）
  int get totalLearnedCount =>
      _cards.where((c) => c.lastReviewedAt != null).length;

  int masteredCountForDeck(String deckId) {
    return _cards
        .where(
          (c) => c.deckId == deckId && c.status == CardMasteryStatus.mastered,
        )
        .length;
  }

  int get totalDueCount {
    final now = DateTime.now();
    return _cards.where((c) => c.isDue(now)).length;
  }

  List<VocabCard> get notebookCards {
    final list = _cards.where((c) => c.isInNotebook).toList();
    list.sort((a, b) {
      final lapseCmp = b.lapseCount.compareTo(a.lapseCount);
      if (lapseCmp != 0) return lapseCmp;
      if (a.isStarred != b.isStarred) return a.isStarred ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  DailyStudyStat get todayStat {
    final key = StudyDateUtils.todayKey();
    return _stats[key] ?? DailyStudyStat(dateKey: key);
  }

  int get currentStreak => StudyDateUtils.calculateCurrentStreak(_stats);

  int get longestStreak => StudyDateUtils.calculateLongestStreak(_stats);

  int get totalReviewedAllTime =>
      _stats.values.fold(0, (sum, item) => sum + item.reviewedCount);

  double get overallAccuracy {
    final reviewed = totalReviewedAllTime;
    if (reviewed == 0) return 0;
    final correct =
        _stats.values.fold(0, (sum, item) => sum + item.correctCount);
    return (correct / reviewed).clamp(0.0, 1.0);
  }

  Map<CardMasteryStatus, int> get masteryDistribution {
    final map = {
      CardMasteryStatus.newCard: 0,
      CardMasteryStatus.learning: 0,
      CardMasteryStatus.review: 0,
      CardMasteryStatus.mastered: 0,
    };
    for (final c in _cards) {
      map[c.status] = (map[c.status] ?? 0) + 1;
    }
    return map;
  }

  /// 构建智能复习队列：若指定每日更新词库，优先安排今日未学新批次，再排到期旧词
  List<VocabCard> buildStudyQueue({
    String? deckId,
    bool notebookOnly = false,
    bool includeNonDueFallback = false,
    int limit = 25,
  }) {
    final now = DateTime.now();
    Iterable<VocabCard> pool = _cards;
    if (deckId != null) {
      pool = pool.where((c) => c.deckId == deckId);
    }
    if (notebookOnly) {
      pool = pool.where((c) => c.isInNotebook);
    }

    final batchNewCards = <VocabCard>[];
    final dueReview = <VocabCard>[];
    final otherNewCards = <VocabCard>[];
    final upcoming = <VocabCard>[];

    final currentBatchIds = deckId != null
        ? (deckById(deckId)?.currentBatchCardIds.toSet() ?? const <String>{})
        : const <String>{};

    for (final c in pool) {
      if (c.lastReviewedAt == null) {
        if (currentBatchIds.contains(c.id)) {
          batchNewCards.add(c);
        } else {
          otherNewCards.add(c);
        }
      } else if (c.isDue(now)) {
        dueReview.add(c);
      } else {
        upcoming.add(c);
      }
    }

    dueReview.sort((a, b) => a.nextReviewAt.compareTo(b.nextReviewAt));
    batchNewCards.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    otherNewCards.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final queue = <VocabCard>[
      ...batchNewCards,
      ...dueReview,
      ...otherNewCards,
    ];
    if (queue.isEmpty && includeNonDueFallback) {
      upcoming.sort((a, b) => a.nextReviewAt.compareTo(b.nextReviewAt));
      queue.addAll(upcoming);
    }

    if (queue.length > limit) {
      return queue.sublist(0, limit);
    }
    return queue;
  }

  /// 构建测验题目集（选择题 / 拼写练习）
  /// V5.0 严格与每日计划联动：默认 [learnedOnly] = true，只从「已经学过」的单词中抽考，绝不出现没学过的生词！
  List<VocabCard> buildQuizCards({
    String? deckId,
    bool notebookOnly = false,
    bool learnedOnly = true,
    int limit = 15,
  }) {
    final pool = _cards.where((c) {
      if (deckId != null && c.deckId != deckId) return false;
      if (notebookOnly && !c.isInNotebook) return false;
      if (learnedOnly && !notebookOnly && c.lastReviewedAt == null) {
        return false;
      }
      return true;
    }).toList();

    pool.shuffle(_random);
    pool.sort((a, b) {
      final scoreA = a.lapseCount * 2 + (a.isDue() ? 1 : 0);
      final scoreB = b.lapseCount * 2 + (b.isDue() ? 1 : 0);
      return scoreB.compareTo(scoreA);
    });

    final selected = pool.take(limit).toList()..shuffle(_random);
    return selected;
  }

  /// 为选择题抽取干扰项（优先同词库、同语种）
  List<VocabCard> pickDistractors(VocabCard target, {int count = 3}) {
    final sameDeck = _cards
        .where((c) =>
            c.id != target.id &&
            c.deckId == target.deckId &&
            c.meaning != target.meaning)
        .toList()
      ..shuffle(_random);

    final picked = <VocabCard>[...sameDeck.take(count)];
    if (picked.length < count) {
      final pickedIds = {target.id, ...picked.map((e) => e.id)};
      final others = _cards
          .where((c) => !pickedIds.contains(c.id) && c.meaning != target.meaning)
          .toList()
        ..shuffle(_random);
      picked.addAll(others.take(count - picked.length));
    }
    return picked;
  }

  // ===================== 语音朗读 =====================

  String resolveLocaleForCard(VocabCard card, {EnglishAccent? accentOverride}) {
    if (card.ttsLocaleOverride != null && card.ttsLocaleOverride!.isNotEmpty) {
      return card.ttsLocaleOverride!;
    }
    final deck = deckById(card.deckId);
    final lang = deck?.language ?? DeckLanguage.english;
    if (lang == DeckLanguage.english) {
      return (accentOverride ?? _settings.englishAccent).locale;
    }
    return lang.defaultTtsLocale;
  }

  bool isEnglishCard(VocabCard card) {
    if (card.ttsLocaleOverride != null && card.ttsLocaleOverride!.isNotEmpty) {
      return card.ttsLocaleOverride!.toLowerCase().startsWith('en');
    }
    final deck = deckById(card.deckId);
    return (deck?.language ?? DeckLanguage.english) == DeckLanguage.english;
  }

  Future<bool> speakCardWord(
    VocabCard card, {
    EnglishAccent? accentOverride,
  }) {
    final locale = resolveLocaleForCard(card, accentOverride: accentOverride);
    return _tts.speak(
      card.word,
      locale: locale,
      speechRate: _settings.speechRate,
    );
  }

  /// 通用语音朗读（供查词页与翻译页播报任意源文或译文）
  Future<bool> speakText(String text, {required String locale}) {
    return _tts.speak(
      text,
      locale: locale,
      speechRate: _settings.speechRate,
    );
  }

  Future<bool> speakCardExample(
    VocabCard card, {
    EnglishAccent? accentOverride,
  }) {
    if (card.example.trim().isEmpty) return Future.value(false);
    final locale = resolveLocaleForCard(card, accentOverride: accentOverride);
    return _tts.speak(
      card.example,
      locale: locale,
      speechRate: _settings.speechRate,
    );
  }

  Future<void> stopSpeaking() async {
    await _ipaAudio.stop();
    await _tts.stop();
  }

  /// 清晰慢速朗读完整单词（用于逐音标拼读结束后的连读衔接）
  Future<bool> speakCardWordSlow(
    VocabCard card, {
    EnglishAccent? accentOverride,
  }) {
    final locale = resolveLocaleForCard(card, accentOverride: accentOverride);
    final slowRate = (_settings.speechRate * 0.78).clamp(0.28, 0.44);
    return _tts.speak(
      card.word,
      locale: locale,
      speechRate: slowRate,
    );
  }

  /// 合读单个音节/词块（点击彩色音节积木块或逐段拼读时，将本段字母合起来读出）
  Future<bool> speakSyllable(
    String syllableLetters,
    VocabCard card, {
    bool wait = false,
  }) {
    final cleaned = syllableLetters.trim();
    if (cleaned.isEmpty) return Future.value(false);
    final locale = resolveLocaleForCard(card);
    final rate = (_settings.speechRate * 0.82).clamp(0.30, 0.46);
    if (wait) {
      return _tts.speakAndWait(
        cleaned,
        locale: locale,
        speechRate: rate,
        timeout: const Duration(milliseconds: 1400),
      );
    }
    return _tts.speak(cleaned, locale: locale, speechRate: rate);
  }

  /// 慢速合读完整单词并等待播完
  Future<bool> speakCardWordSlowAndWait(VocabCard card) {
    final locale = resolveLocaleForCard(card);
    final slowRate = (_settings.speechRate * 0.75).clamp(0.28, 0.42);
    return _tts.speakAndWait(card.word, locale: locale, speechRate: slowRate);
  }

  /// 原速合读完整单词并等待播完
  Future<bool> speakCardWordAndWait(VocabCard card) {
    final locale = resolveLocaleForCard(card);
    return _tts.speakAndWait(
      card.word,
      locale: locale,
      speechRate: _settings.speechRate,
    );
  }

  // ===================== 学习提交与进度记录 =====================

  Future<VocabCard?> submitSm2Review(
    String cardId,
    ReviewQuality quality, {
    DateTime? now,
  }) async {
    final index = _cards.indexWhere((c) => c.id == cardId);
    if (index == -1) return null;

    final current = _cards[index];
    final wasNew = current.lastReviewedAt == null;
    final updated = Sm2Service.review(current, quality, now: now);
    _cards[index] = updated;

    _bumpTodayStat(
      wasNew: wasNew,
      isCorrect: quality != ReviewQuality.again,
      isQuiz: false,
      now: now,
    );

    final batchCompleted = _refreshBatchCompletionForDeck(current.deckId, now: now);

    notifyListeners();
    await Future.wait([
      _storage.saveCards(_cards),
      _storage.saveStats(_stats),
      if (batchCompleted) _storage.saveDecks(_decks),
    ]);
    _scheduleAutoSync();
    return updated;
  }

  Future<void> recordQuizOutcome(
    String cardId,
    bool isCorrect, {
    DateTime? now,
  }) async {
    final index = _cards.indexWhere((c) => c.id == cardId);
    if (index == -1) return;

    final current = _cards[index];
    final wasNew = current.lastReviewedAt == null;
    final quality = isCorrect ? ReviewQuality.good : ReviewQuality.again;
    _cards[index] = Sm2Service.review(current, quality, now: now);

    _bumpTodayStat(
      wasNew: wasNew,
      isCorrect: isCorrect,
      isQuiz: true,
      now: now,
    );

    final batchCompleted = _refreshBatchCompletionForDeck(current.deckId, now: now);

    notifyListeners();
    await Future.wait([
      _storage.saveCards(_cards),
      _storage.saveStats(_stats),
      if (batchCompleted) _storage.saveDecks(_decks),
    ]);
    _scheduleAutoSync();
  }

  void _bumpTodayStat({
    required bool wasNew,
    required bool isCorrect,
    required bool isQuiz,
    DateTime? now,
  }) {
    final key = StudyDateUtils.todayKey(now);
    final existing = _stats[key] ?? DailyStudyStat(dateKey: key);
    _stats[key] = existing.copyWith(
      reviewedCount: existing.reviewedCount + 1,
      newLearnedCount: existing.newLearnedCount + (wasNew ? 1 : 0),
      correctCount: existing.correctCount + (isCorrect ? 1 : 0),
      quizCount: existing.quizCount + (isQuiz ? 1 : 0),
    );
  }

  // ===================== 词库 CRUD（支持自由增删所有词库） =====================

  Future<VocabDeck> addDeck({
    required String name,
    required String description,
    required DeckLanguage language,
    required DeckCategory category,
    required int colorValue,
    String iconKey = 'book',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final deck = VocabDeck(
      id: 'deck_custom_$now',
      name: name.trim(),
      description: description.trim(),
      language: language,
      category: category,
      colorValue: colorValue,
      iconKey: iconKey,
      isBuiltIn: false,
      createdAt: now,
      updatedAt: now,
    );
    _decks.add(deck);
    _deletedDecks.remove(deck.id);
    notifyListeners();
    await Future.wait([
      _storage.saveDecks(_decks),
      _storage.saveDeletedDecks(_deletedDecks),
    ]);
    _scheduleAutoSync();
    return deck;
  }

  Future<void> updateDeck(VocabDeck updated) async {
    final idx = _decks.indexWhere((d) => d.id == updated.id);
    if (idx == -1) return;
    _decks[idx] = updated.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    notifyListeners();
    await _storage.saveDecks(_decks);
    _scheduleAutoSync();
  }

  /// 自由删除任意词库（内置词库与自定义词库均可彻底删除，并记录墓碑同步到其他设备）
  Future<void> deleteDeck(String deckId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _decks.removeWhere((d) => d.id == deckId);
    final removedCards = _cards.where((c) => c.deckId == deckId).toList();
    _cards.removeWhere((c) => c.deckId == deckId);

    _deletedDecks[deckId] = now;
    for (final c in removedCards) {
      _deletedCards[c.id] = now;
    }

    notifyListeners();
    await Future.wait([
      _storage.saveDecks(_decks),
      _storage.saveCards(_cards),
      _storage.saveDeletedDecks(_deletedDecks),
      _storage.saveDeletedCards(_deletedCards),
    ]);
    _scheduleAutoSync();
  }

  // ===================== 卡片 CRUD =====================

  Future<VocabCard> addCard({
    required String deckId,
    required String word,
    String phonetic = '',
    String partOfSpeech = '',
    required String meaning,
    String example = '',
    String exampleTranslation = '',
    String note = '',
    List<String> tags = const [],
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final card = VocabCard(
      id: 'card_${now}_${_random.nextInt(9999)}',
      deckId: deckId,
      word: word.trim(),
      phonetic: phonetic.trim(),
      partOfSpeech: partOfSpeech.trim(),
      meaning: meaning.trim(),
      example: example.trim(),
      exampleTranslation: exampleTranslation.trim(),
      note: note.trim(),
      tags: tags,
      nextReviewAt: now,
      createdAt: now,
    );
    _cards.insert(0, card);
    _deletedCards.remove(card.id);
    notifyListeners();
    await Future.wait([
      _storage.saveCards(_cards),
      _storage.saveDeletedCards(_deletedCards),
    ]);
    _scheduleAutoSync();
    return card;
  }

  Future<void> updateCard(VocabCard updated) async {
    final idx = _cards.indexWhere((c) => c.id == updated.id);
    if (idx == -1) return;
    _cards[idx] = updated;
    notifyListeners();
    await _storage.saveCards(_cards);
    _scheduleAutoSync();
  }

  Future<void> deleteCard(String cardId) async {
    _cards.removeWhere((c) => c.id == cardId);
    _deletedCards[cardId] = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    await Future.wait([
      _storage.saveCards(_cards),
      _storage.saveDeletedCards(_deletedCards),
    ]);
    _scheduleAutoSync();
  }

  Future<void> toggleStar(String cardId) async {
    final idx = _cards.indexWhere((c) => c.id == cardId);
    if (idx == -1) return;
    _cards[idx] = _cards[idx].copyWith(isStarred: !_cards[idx].isStarred);
    notifyListeners();
    await _storage.saveCards(_cards);
    _scheduleAutoSync();
  }

  Future<void> removeFromNotebook(String cardId) async {
    final idx = _cards.indexWhere((c) => c.id == cardId);
    if (idx == -1) return;
    _cards[idx] = _cards[idx].copyWith(isStarred: false, lapseCount: 0);
    notifyListeners();
    await _storage.saveCards(_cards);
    _scheduleAutoSync();
  }

  Future<void> resetDeckProgress(String deckId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _cards = _cards.map((c) {
      if (c.deckId != deckId) return c;
      return c.copyWith(
        repetitions: 0,
        intervalDays: 0,
        easeFactor: Sm2Service.defaultEaseFactor,
        nextReviewAt: now,
        clearLastReviewedAt: true,
        correctCount: 0,
        lapseCount: 0,
      );
    }).toList();
    final idx = _decks.indexWhere((d) => d.id == deckId);
    if (idx != -1) {
      _decks[idx] = _decks[idx].copyWith(
        clearLastBatchCompletedDateKey: true,
        updatedAt: now,
      );
    }
    notifyListeners();
    await _persistDecksAndCards();
    await _storage.saveDeletedCards(_deletedCards);
    _scheduleAutoSync();
  }

  // ===================== 多设备云端同步 =====================

  Future<void> updateSyncConfig(CloudSyncConfig next) async {
    _syncConfig = next;
    notifyListeners();
    await _storage.saveSyncConfig(_syncConfig);
  }

  /// 立即执行双向云端同步（拉取 -> 冲突智能合并 -> 推送 -> 检查每日更新）
  Future<String> syncNow({bool silent = false}) async {
    if (_isSyncing) return '同步正在进行中...';
    if (!_syncConfig.isConfigured) {
      const msg = '请先在云同步页面配置 WebDAV 或 GitHub Gist 凭据。';
      if (!silent) {
        _syncConfig = _syncConfig.copyWith(lastSyncMessage: msg);
        notifyListeners();
      }
      return msg;
    }

    _isSyncing = true;
    notifyListeners();

    try {
      final local = SyncSnapshot(
        exportedAt: DateTime.now().millisecondsSinceEpoch,
        decks: _decks,
        cards: _cards,
        stats: _stats,
        deletedDecks: _deletedDecks,
        deletedCards: _deletedCards,
        aiConfig: _aiConfig,
      );

      final result = await _cloudSync.sync(
        config: _syncConfig,
        localSnapshot: local,
      );

      _decks = List<VocabDeck>.from(result.mergedSnapshot.decks);
      _cards = List<VocabCard>.from(result.mergedSnapshot.cards);
      _stats = Map<String, DailyStudyStat>.from(result.mergedSnapshot.stats);
      _deletedDecks = Map<String, int>.from(result.mergedSnapshot.deletedDecks);
      _deletedCards = Map<String, int>.from(result.mergedSnapshot.deletedCards);
      if (result.mergedSnapshot.aiConfig != null) {
        _aiConfig = result.mergedSnapshot.aiConfig!;
      }
      _syncConfig = result.updatedConfig;

      await _persistAll();
      await checkAndRunDailyAutoUpdates();
      if (await _sanitizeAutoUpdateDecks()) {
        await _persistAll();
      }
      return result.message;
    } catch (e) {
      final errMsg = '同步失败：$e';
      _syncConfig = _syncConfig.copyWith(lastSyncMessage: errMsg);
      await _storage.saveSyncConfig(_syncConfig);
      return errMsg;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  void _scheduleAutoSync() {
    if (!_syncConfig.autoSync || !_syncConfig.isConfigured) return;
    _autoSyncDebounce?.cancel();
    _autoSyncDebounce = Timer(const Duration(seconds: 3), () {
      unawaited(syncNow(silent: true));
    });
  }

  // ===================== 导入 / 恢复内置词库 / 设置 =====================

  Future<String> applyImportPayload(ImportPayload payload) async {
    int addedDecks = 0;
    int addedCards = 0;

    final existingDeckIds = _decks.map((d) => d.id).toSet();
    for (final deck in payload.decks) {
      if (!existingDeckIds.contains(deck.id)) {
        _decks.add(deck);
        existingDeckIds.add(deck.id);
        _deletedDecks.remove(deck.id);
        addedDecks += 1;
      }
    }

    final existingKeys = _cards
        .map((c) => '${c.deckId}::${c.word.trim().toLowerCase()}')
        .toSet();
    for (final card in payload.cards) {
      final key = '${card.deckId}::${card.word.trim().toLowerCase()}';
      if (!existingKeys.contains(key)) {
        _cards.add(card);
        existingKeys.add(key);
        _deletedCards.remove(card.id);
        addedCards += 1;
      }
    }

    if (payload.stats != null) {
      payload.stats!.forEach((k, v) {
        final existing = _stats[k];
        if (existing == null || v.reviewedCount > existing.reviewedCount) {
          _stats[k] = v;
        }
      });
    }

    notifyListeners();
    await _persistAll();
    _scheduleAutoSync();

    if (addedDecks > 0) {
      return '导入完成：新增 $addedDecks 个词库、$addedCards 张新卡片';
    }
    return '导入完成：新增 $addedCards 张新卡片（自动跳过重复词条）';
  }

  /// 手动补充或恢复已被删除的内置词库（不影响用户自定义词库与现有学习进度）
  Future<String> restoreBuiltInDecks() async {
    final seedDecks = SeedData.buildDecks();
    final seedCards = SeedData.buildCards()
        .where((c) =>
            c.deckId != 'deck_en_core' &&
            c.deckId != SeedPhrases.deckId &&
            c.deckId != 'deck_ja_n5n4')
        .toList();

    int restoredDecks = 0;
    int restoredCards = 0;

    final deckIds = _decks.map((d) => d.id).toSet();
    for (final d in seedDecks) {
      if (!deckIds.contains(d.id)) {
        _decks.add(d);
        _deletedDecks.remove(d.id);
        restoredDecks += 1;
      }
    }

    final existingWordKeys = _cards
        .map((c) => '${c.deckId}::${c.word.trim().toLowerCase()}')
        .toSet();
    for (final c in seedCards) {
      final key = '${c.deckId}::${c.word.trim().toLowerCase()}';
      if (!existingWordKeys.contains(key)) {
        _cards.add(c);
        existingWordKeys.add(key);
        restoredCards += 1;
      }
    }

    await _releaseInitialPoolBatches();
    notifyListeners();
    await _persistAll();
    _scheduleAutoSync();
    return '已恢复 $restoredDecks 个内置词库并补充 $restoredCards 张卡片';
  }

  // ===================== Gemini AI 与客户端联动状态 =====================

  Future<void> updateAiConfig(AiConfig next) async {
    _aiConfig = next.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    notifyListeners();
    await _storage.saveAiConfig(_aiConfig);
    if (_aiConfig.syncApiKeyWithCloud) {
      _scheduleAutoSync();
    }
  }

  Future<void> appendTutorMessage(AiTutorMessage msg) async {
    _tutorMessages = [..._tutorMessages, msg];
    if (_tutorMessages.length > 40) {
      _tutorMessages = _tutorMessages.sublist(_tutorMessages.length - 40);
    }
    notifyListeners();
    await _storage.saveTutorHistory(_tutorMessages);
  }

  Future<void> clearTutorHistory() async {
    _tutorMessages = [];
    notifyListeners();
    await _storage.saveTutorHistory(_tutorMessages);
  }

  /// 切换五十音假名「已掌握」打卡状态
  Future<void> toggleMasteredKana(String hiragana) async {
    final next = Set<String>.from(_masteredKana);
    if (!next.add(hiragana)) {
      next.remove(hiragana);
    }
    _masteredKana = next;
    notifyListeners();
    await _storage.saveMasteredKana(_masteredKana);
  }

  /// 一键把 Gemini 助记内容追加保存到指定卡片的「记忆笔记」中（永久离线可见）
  Future<void> appendNoteToCard(String cardId, String noteText) async {
    final idx = _cards.indexWhere((c) => c.id == cardId);
    if (idx == -1) return;
    final old = _cards[idx];
    final combined = old.note.trim().isEmpty
        ? noteText.trim()
        : '${old.note.trim()}\n\n${noteText.trim()}';
    _cards[idx] = old.copyWith(note: combined);
    notifyListeners();
    await _storage.saveCards(_cards);
    _scheduleAutoSync();
  }

  /// 确保存在默认「Gemini 联动生词本」，实现真正的傻瓜式一键吸词入库
  Future<VocabDeck> ensureGeminiInboxDeck() async {
    final existing = deckById(GeminiBridgeService.defaultInboxDeckId);
    if (existing != null) return existing;
    final now = DateTime.now().millisecondsSinceEpoch;
    final deck = VocabDeck(
      id: GeminiBridgeService.defaultInboxDeckId,
      name: GeminiBridgeService.defaultInboxDeckName,
      description: '从 Gemini 外教与官方客户端一键吸入的高价值词汇与地道短语',
      language: DeckLanguage.english,
      category: DeckCategory.custom,
      colorValue: 0xFF7C3AED,
      iconKey: 'bolt',
      isBuiltIn: false,
      createdAt: now,
      updatedAt: now,
    );
    _decks.insert(0, deck);
    _deletedDecks.remove(deck.id);
    notifyListeners();
    await _storage.saveDecks(_decks);
    return deck;
  }

  /// 一键批量导入 AI 生成或 Gemini 客户端吸入的词条（自动去重 + 自动英文音节拆分 + 同步）
  Future<({VocabDeck deck, int addedCount})> importAiCards({
    required List<AiGeneratedCardItem> items,
    String? targetDeckId,
    String? newDeckName,
    String newDeckDescription = '',
    DeckLanguage language = DeckLanguage.english,
    int colorValue = 0xFF7C3AED,
  }) async {
    VocabDeck deck;
    if (newDeckName != null && newDeckName.trim().isNotEmpty) {
      deck = await addDeck(
        name: newDeckName.trim(),
        description: newDeckDescription.trim().isNotEmpty
            ? newDeckDescription.trim()
            : '由 Gemini AI 自动生成的专属词库',
        language: language,
        category: DeckCategory.custom,
        colorValue: colorValue,
        iconKey: 'bolt',
      );
    } else if (targetDeckId != null && deckById(targetDeckId) != null) {
      deck = deckById(targetDeckId)!;
    } else {
      deck = await ensureGeminiInboxDeck();
    }

    final existingLower = cardsInDeck(deck.id)
        .map((c) => c.word.trim().toLowerCase())
        .toSet();
    final now = DateTime.now().millisecondsSinceEpoch;
    int added = 0;

    for (final item in items) {
      if (!item.selected) continue;
      final w = item.word.trim();
      final m = item.meaning.trim();
      if (w.isEmpty || m.isEmpty) continue;
      final lower = w.toLowerCase();
      if (!existingLower.add(lower)) continue;

      final segs = deck.language == DeckLanguage.english
          ? PhonicsSplitter.splitEnglishWord(w, item.phonetic)
          : const <PhonicsSegment>[];

      _cards.add(
        VocabCard(
          id: 'ai_card_${now}_${added}_${_random.nextInt(9999)}',
          deckId: deck.id,
          word: w,
          phonetic: item.phonetic.trim(),
          partOfSpeech: item.partOfSpeech.trim(),
          meaning: m,
          example: item.example.trim(),
          exampleTranslation: item.exampleTranslation.trim(),
          note: item.note.trim(),
          tags: const ['Gemini'],
          segments: segs,
          createdAt: now + added,
          nextReviewAt: now,
        ),
      );
      added++;
    }

    if (added > 0) {
      notifyListeners();
      await _persistDecksAndCards();
      _scheduleAutoSync();
    }
    return (deck: deck, addedCount: added);
  }

  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    await _tts.setSpeechRate(_settings.speechRate);
    notifyListeners();
    await _storage.saveSettings(_settings);
  }

  Future<void> _persistDecksAndCards() {
    return Future.wait([
      _storage.saveDecks(_decks),
      _storage.saveCards(_cards),
    ]);
  }

  Future<void> _persistAll() {
    return Future.wait([
      _storage.saveDecks(_decks),
      _storage.saveCards(_cards),
      _storage.saveStats(_stats),
      _storage.saveSettings(_settings),
      _storage.saveSyncConfig(_syncConfig),
      _storage.saveAiConfig(_aiConfig),
      _storage.saveDeletedDecks(_deletedDecks),
      _storage.saveDeletedCards(_deletedCards),
    ]);
  }

  @override
  void dispose() {
    _autoSyncDebounce?.cancel();
    _ipaAudio.dispose();
    super.dispose();
  }
}
