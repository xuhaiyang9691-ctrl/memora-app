import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/seed_decks.dart';
import '../models/ai_config.dart';
import '../models/japanese_course.dart';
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
import '../services/ja_audio_service.dart';
import '../services/phonics_splitter.dart';
import '../services/sm2_service.dart';
import '../services/storage_service.dart';
import '../services/tts_service.dart';
import '../services/word_pool_service.dart';
import '../utils/date_utils.dart';

/// 词库今日自动更新批次进度摘要（含三关闭环状态：背词 + 选词快测 + 拼写听写）
class DailyBatchStatus {
  final int doneCount;
  final int totalCount;
  final String? batchDateKey;
  final String? completedDateKey;
  final int releasedTotal;
  final int poolTotal;
  final bool autoUpdateEnabled;
  final int batchSize;
  final bool choiceQuizDone;
  final bool spellingQuizDone;

  const DailyBatchStatus({
    required this.doneCount,
    required this.totalCount,
    required this.batchDateKey,
    required this.completedDateKey,
    required this.releasedTotal,
    required this.poolTotal,
    required this.autoUpdateEnabled,
    required this.batchSize,
    this.choiceQuizDone = false,
    this.spellingQuizDone = false,
  });

  /// 本批翻卡新词是否全部学完
  bool get flashcardsDone => totalCount > 0 && doneCount >= totalCount;

  /// 是否已学完翻卡但尚差选词快测或拼写听写通关
  bool get needsQuizToUnlockNext =>
      flashcardsDone && (!choiceQuizDone || !spellingQuizDone);

  /// 三关（背词 + 选词快测 + 拼写听写）是否全部通关
  bool get isCompleted =>
      completedDateKey != null ||
      (flashcardsDone && choiceQuizDone && spellingQuizDone);
}

/// 全局应用状态容器（V3.0：支持 6000 英语/1000 词组/3000 日语每日自动更新、全库查词、多设备云同步及自由增删）
class VocabStore extends ChangeNotifier {
  static const int currentSchemaVersion = 7;

  final StorageService _storage;
  final TtsService _tts;
  final IpaAudioService _ipaAudio;
  final JaAudioService _jaAudio;
  final WordPoolService _wordPool;
  final JapaneseCourseService _jaCourse;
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
  List<AiTutorMessage> _jaTutorMessages = [];
  Set<String> _masteredKana = <String>{};
  JaStudyProgress _jaProgress = const JaStudyProgress();
  Map<String, int> _deletedDecks = {};
  Map<String, int> _deletedCards = {};

  /// 最近一次自动更新提示消息（供首页横幅展示）
  String? _dailyUpdateBanner;
  Timer? _autoSyncDebounce;

  VocabStore({
    StorageService? storage,
    TtsService? tts,
    IpaAudioService? ipaAudio,
    JaAudioService? jaAudio,
    WordPoolService? wordPool,
    JapaneseCourseService? jaCourse,
    CloudSyncService? cloudSync,
    GeminiService? gemini,
  })  : _storage = storage ?? StorageService(),
        _tts = tts ?? TtsService(),
        _ipaAudio = ipaAudio ?? IpaAudioService(),
        _jaAudio = jaAudio ?? JaAudioService(),
        _wordPool = wordPool ?? WordPoolService(),
        _jaCourse = jaCourse ?? JapaneseCourseService(),
        _cloudSync = cloudSync ?? CloudSyncService(),
        _gemini = gemini ?? GeminiService();

  IpaAudioService get ipaAudio => _ipaAudio;
  WordPoolService get wordPool => _wordPool;
  JapaneseCourseService get jaCourse => _jaCourse;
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
  List<AiTutorMessage> get jaTutorMessages =>
      List.unmodifiable(_jaTutorMessages);
  Set<String> get masteredKana => Set<String>.unmodifiable(_masteredKana);
  JaStudyProgress get jaProgress => _jaProgress;
  DailyStudyStat get jaTodayStat {
    final key = StudyDateUtils.todayKey();
    return _jaProgress.dailyStats[key] ?? DailyStudyStat(dateKey: key);
  }
  int get jaCurrentStreak =>
      StudyDateUtils.calculateCurrentStreak(_jaProgress.dailyStats);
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
        // CEFR A1（零基础生存）1,000 词按每日自动更新从离线词池释放首批
        _cards = [];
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
        _jaTutorMessages = await _storage.loadJaTutorHistory();
        _masteredKana = await _storage.loadMasteredKana();
        _jaProgress = await _storage.loadJaProgress();
        _deletedDecks = await _storage.loadDeletedDecks();
        _deletedCards = await _storage.loadDeletedCards();

        final schemaVer = await _storage.getSchemaVersion();
        if (schemaVer < 6) {
          await _migrateToV6CefrA1Only();
          await _storage.setSchemaVersion(currentSchemaVersion);
        } else if (schemaVer < currentSchemaVersion) {
          await _migrateToV7RefreshCefrA1Cards();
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

  /// 清理过时的 V1/V2/V3/V5 迁移，统一由 V6 迁移直接切换为 CEFR A1 词库
  /// V6 平滑升级：清空学习模块所有旧词库并记录删除墓碑（同步到飞牛云后多设备一并清理，不会回弹），
  /// 替换为 Gemini 定制 1,000 词「CEFR A1（零基础生存）」每日自动更新词库（保留用户每日词数、云同步与 AI 设置）
  Future<void> _migrateToV6CefrA1Only() async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final d in _decks) {
      if (d.id != SeedData.cefrA1DeckId) {
        _deletedDecks[d.id] = nowMs;
      }
    }
    for (final c in _cards) {
      if (c.deckId != SeedData.cefrA1DeckId) {
        _deletedCards[c.id] = nowMs;
      }
    }

    final batchSize = _settings.dailyGoal.clamp(1, 200);
    _decks = SeedData.buildDecks(dailyBatchSize: batchSize);
    _cards = [];
    _deletedDecks.remove(SeedData.cefrA1DeckId);

    await _releaseInitialPoolBatches();
    _dailyUpdateBanner =
        '🎉 已切换至专属词库《${SeedData.cefrA1DeckName}》（共 1,000 词），今日首批已就绪！';
    await _persistAll();
    _scheduleAutoSync();
  }

  /// V7 平滑刷新：保留已有学习进度，为 CEFR A1 已释放卡片同步最新的全量自然拼读拆分并清除预填【AI助记】笔记；
  /// 若本批尚未开始学习，则按 CSV 原顺序重新对齐首批词汇
  Future<void> _migrateToV7RefreshCefrA1Cards() async {
    final deckIdx = _decks.indexWhere((d) => d.id == SeedData.cefrA1DeckId);
    if (deckIdx == -1) return;

    final pool = await _wordPool.loadPool(WordPoolService.cefrA1Asset);
    final byWord = {
      for (final e in pool) e.word.trim().toLowerCase(): e,
    };
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final deckCards = cardsInDeck(SeedData.cefrA1DeckId);
    final allUnstudied =
        deckCards.isNotEmpty && deckCards.every((c) => c.lastReviewedAt == null);

    if (allUnstudied) {
      // 尚未学过任何一张时，直接按 CSV 原顺序重新切片，保证从第 1 词 lunch 开始严格有序
      final oldIds = deckCards.map((c) => c.id).toSet();
      _cards.removeWhere((c) => oldIds.contains(c.id));
      for (final oid in oldIds) {
        _deletedCards[oid] = nowMs;
      }
      _decks[deckIdx] = _decks[deckIdx].copyWith(
        poolReleasedCount: 0,
        currentBatchCardIds: const [],
        clearLastBatchCompletedDateKey: true,
        updatedAt: nowMs,
      );
      await _releaseInitialPoolBatches();
      for (final c in cardsInDeck(SeedData.cefrA1DeckId)) {
        _deletedCards.remove(c.id);
      }
    } else {
      for (int i = 0; i < _cards.length; i++) {
        final c = _cards[i];
        if (c.deckId != SeedData.cefrA1DeckId) continue;
        final entry = byWord[c.word.trim().toLowerCase()];
        if (entry == null) continue;
        final clearImportedNote = c.note.trim().startsWith('【AI助记】');
        _cards[i] = c.copyWith(
          segments: entry.segments,
          note: clearImportedNote ? '' : c.note,
        );
      }
    }

    await _persistAll();
    _scheduleAutoSync();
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
          randomOrder: deck.poolAssetPath != WordPoolService.cefrA1Asset,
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
          randomOrder: deck.poolAssetPath != WordPoolService.cefrA1Asset,
        );
        if (sliced.cards.isNotEmpty) {
          for (final c in sliced.cards) {
            _deletedCards.remove(c.id);
          }
          _cards.insertAll(0, sliced.cards);
          _decks[i] = deck.copyWith(
            poolTotalCount: sliced.totalCount,
            poolReleasedCount: sliced.nextIndex,
            currentBatchDateKey: today,
            currentBatchCardIds: sliced.cards.map((c) => c.id).toList(),
            clearLastBatchCompletedDateKey: true,
            clearLastChoiceQuizCompletedBatchDateKey: true,
            clearLastSpellingQuizCompletedBatchDateKey: true,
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

  /// 检查某个词库的当前批次是否已全部完成「三关闭环」：
  /// 1. 本批翻卡全部学完
  /// 2. 已完成选词快测
  /// 3. 已完成拼写听写
  /// 只有三关全部通关才会锁定 lastBatchCompletedDateKey，从而在次日解锁下一批新词！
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

    // 若翻卡刚学完，但选词快测或拼写听写还未完成，则明确提示还差测验通关，绝不提前解锁明日更新
    if (!deck.isChoiceQuizDoneForCurrentBatch ||
        !deck.isSpellingQuizDoneForCurrentBatch) {
      final missing = <String>[
        if (!deck.isChoiceQuizDoneForCurrentBatch) '选词快测',
        if (!deck.isSpellingQuizDoneForCurrentBatch) '拼写听写',
      ];
      _dailyUpdateBanner =
          '《${deck.name}》本批翻卡已学完！还需完成「${missing.join(" + ")}」才可解锁下一批更新。';
      return false;
    }

    final today = StudyDateUtils.todayKey(now);
    // 如果是次日补做前一天遗留的测验（currentBatchDateKey < today），记录为原批次日期以便立刻解锁今日新词
    final batchDate = deck.currentBatchDateKey;
    final completedKey =
        (batchDate != null && today.compareTo(batchDate) > 0) ? batchDate : today;

    _decks[idx] = deck.copyWith(
      lastBatchCompletedDateKey: completedKey,
      updatedAt: (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
    _dailyUpdateBanner =
        '🎉《${deck.name}》本批三关（背词 + 选词 + 拼写）已全部通关，次日自动解锁下一批 +${deck.dailyBatchSize} 词！';
    return true;
  }

  /// 查询词库当前每日自动更新批次的进度（含三关完成情况）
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
      choiceQuizDone: deck.isChoiceQuizDoneForCurrentBatch,
      spellingQuizDone: deck.isSpellingQuizDoneForCurrentBatch,
    );
  }

  /// 全部绑定了离线大词池的词库（含已开启和已暂从今日计划中移除的词库，供用户随时自由勾选/恢复）
  List<VocabDeck> get allDailyPoolDecks =>
      _decks.where((d) => d.hasWordPool).toList();

  /// 当前已启用参与「今日每日更新计划与测试」的大词池
  List<VocabDeck> get autoUpdateDecks =>
      _decks.where((d) => d.hasWordPool && d.dailyAutoUpdate).toList();

  /// 快速切换某个大词池是否参与「今日每日更新计划与测试」（关闭后不阻塞测验、不出现在测验与今日待学中，保留全部历史进度，随时可重新勾选）
  Future<void> setDeckDailyPlanEnabled(String deckId, bool enabled) async {
    await updateDeckDailySettings(deckId, dailyAutoUpdate: enabled);
  }

  /// 已完成当前批次翻卡学习、具备测验资格的每日更新词库
  List<VocabDeck> get decksReadyForQuiz => autoUpdateDecks.where((d) {
        final st = dailyBatchStatusForDeck(d.id);
        return st != null && st.flashcardsDone;
      }).toList();

  /// 已背完当前批次新词，但还差「选词快测」或「拼写听写」未通关的词库
  List<VocabDeck> get decksAwaitingQuiz => autoUpdateDecks.where((d) {
        final st = dailyBatchStatusForDeck(d.id);
        return st != null && st.needsQuizToUnlockNext;
      }).toList();

  /// 是否允许进入今日「选词快测 / 拼写听写」通关测试
  /// 规则：每日更新词库必须先学完本批翻卡，才能开始本轮测试（自定义词库或无每日词库时直接放行）
  bool canStartDailyQuiz({String? deckId}) {
    if (deckId != null) {
      final d = deckById(deckId);
      if (d == null || !d.hasWordPool || !d.dailyAutoUpdate) return true;
      return dailyBatchStatusForDeck(deckId)?.flashcardsDone ?? false;
    }
    if (autoUpdateDecks.isEmpty) return true;
    return decksReadyForQuiz.isNotEmpty;
  }

  /// 当前已背完的每日词库是否全部完成了「选词快测」
  bool get isDailyChoiceQuizDone =>
      decksReadyForQuiz.isNotEmpty &&
      decksReadyForQuiz.every((d) => d.isChoiceQuizDoneForCurrentBatch);

  /// 当前已背完的每日词库是否全部完成了「拼写听写」
  bool get isDailySpellingQuizDone =>
      decksReadyForQuiz.isNotEmpty &&
      decksReadyForQuiz.every((d) => d.isSpellingQuizDoneForCurrentBatch);

  /// 标记一轮「选词快测 / 拼写听写 / 本周错题周期回顾」已完整结束
  /// - 若对应每日更新词库已完成本批翻卡，则自动打卡对应测验关；
  /// - 若选词 + 拼写两关均已完成且当前已是次日补考，将立即自动解锁今日新一批单词！
  Future<String?> markQuizSessionCompleted({
    required bool isSpelling,
    String? deckId,
    bool isWeeklyMistakeReview = false,
    DateTime? now,
  }) async {
    final currentNow = now ?? DateTime.now();
    final today = StudyDateUtils.todayKey(currentNow);
    final nowMs = currentNow.millisecondsSinceEpoch;

    if (isWeeklyMistakeReview) {
      _settings = _settings.copyWith(lastWeeklyMistakeReviewDateKey: today);
      notifyListeners();
      await _storage.saveSettings(_settings);
      return '已完成本周错题周期回顾！本轮仍答错的词已重新进入双重核对监控。';
    }

    final targetDeckIds = <String>[];
    if (deckId != null) {
      final st = dailyBatchStatusForDeck(deckId);
      if (st != null && st.flashcardsDone) {
        targetDeckIds.add(deckId);
      }
    } else {
      for (final d in decksReadyForQuiz) {
        targetDeckIds.add(d.id);
      }
    }

    if (targetDeckIds.isEmpty) return null;

    bool decksChanged = false;
    bool unlockedAnyOverdue = false;
    final passedNames = <String>[];
    final stillWaitingNames = <String>[];

    for (final id in targetDeckIds) {
      final idx = _decks.indexWhere((d) => d.id == id);
      if (idx == -1) continue;
      final d = _decks[idx];
      final batchKey = d.currentBatchDateKey ?? today;
      final updated = isSpelling
          ? d.copyWith(
              lastSpellingQuizCompletedBatchDateKey: batchKey,
              updatedAt: nowMs,
            )
          : d.copyWith(
              lastChoiceQuizCompletedBatchDateKey: batchKey,
              updatedAt: nowMs,
            );
      _decks[idx] = updated;
      decksChanged = true;

      final newlyCompleted = _refreshBatchCompletionForDeck(id, now: currentNow);
      if (newlyCompleted) {
        passedNames.add(updated.name);
        if (d.currentBatchDateKey != null &&
            today.compareTo(d.currentBatchDateKey!) > 0) {
          unlockedAnyOverdue = true;
        }
      } else if (!updated.isChoiceQuizDoneForCurrentBatch ||
          !updated.isSpellingQuizDoneForCurrentBatch) {
        stillWaitingNames.add(updated.name);
      }
    }

    if (decksChanged) {
      await _storage.saveDecks(_decks);
      notifyListeners();
      _scheduleAutoSync();
    }

    // 若刚刚补完了前一天遗留的测验，立刻自动解锁今日新词！
    if (unlockedAnyOverdue) {
      final released = await checkAndRunDailyAutoUpdates(now: currentNow);
      if (released.isNotEmpty) {
        return '🎉 上批测试全部通关，已为你立即解锁今日新词：${released.join("，")}！';
      }
    }

    if (passedNames.isNotEmpty) {
      return '🎉 ${passedNames.join("、")} 今日三关（背词 + 选词 + 拼写）全部通关！明天打开将自动解锁下一批新词。';
    }
    if (stillWaitingNames.isNotEmpty) {
      final nextStep = isSpelling ? '选词快测' : '拼写听写';
      return '本轮${isSpelling ? "拼写听写" : "选词快测"}已通关！再完成「$nextStep」即可解锁明日更新。';
    }
    return null;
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
        randomOrder: deck.poolAssetPath != WordPoolService.cefrA1Asset,
      );
      if (sliced.cards.isNotEmpty) {
        for (final c in sliced.cards) {
          _deletedCards.remove(c.id);
        }
        if (deck.poolAssetPath == WordPoolService.cefrA1Asset) {
          _cards.addAll(sliced.cards);
        } else {
          _cards.insertAll(0, sliced.cards);
        }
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
        final nowAllFlashcardsDone = remainingCards.isNotEmpty &&
            remainingCards.every((c) => c.lastReviewedAt != null);
        final nowAllGatesDone = nowAllFlashcardsDone &&
            deck.isChoiceQuizDoneForCurrentBatch &&
            deck.isSpellingQuizDoneForCurrentBatch;

        _decks[deckIdx] = deck.copyWith(
          poolReleasedCount: newReleased,
          currentBatchCardIds: remainingIds,
          lastBatchCompletedDateKey: nowAllGatesDone
              ? (deck.lastBatchCompletedDateKey ?? StudyDateUtils.todayKey())
              : null,
          clearLastBatchCompletedDateKey: !nowAllGatesDone,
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
  /// - 对开启每日自动更新的大词池：本批还有未学词时精准返回「本批剩余未学词数」（改 10 词就严格显示“学 10”，绝不叠加旧错题导致“学 12”）；
  ///   本批全部学完后，返回到期的旧词复习数。
  /// - 对已从今日计划中暂停的大词池：返回 0，不占用今日待学数。
  int dueCountForDeck(String deckId) {
    final now = DateTime.now();
    final deck = deckById(deckId);
    if (deck != null && deck.hasWordPool) {
      if (!deck.dailyAutoUpdate) return 0;
      final batchSet = deck.currentBatchCardIds.toSet();
      final batchRemaining = _cards
          .where((c) =>
              c.deckId == deckId &&
              batchSet.contains(c.id) &&
              c.lastReviewedAt == null)
          .length;
      if (batchRemaining > 0) {
        return batchRemaining;
      }
      return _cards
          .where((c) =>
              c.deckId == deckId &&
              c.lastReviewedAt != null &&
              c.isDue(now))
          .length;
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
    int sum = 0;
    for (final d in _decks) {
      sum += dueCountForDeck(d.id);
    }
    return sum;
  }

  /// 生词本（星标收藏 + 仍在监控中的活跃错题）
  List<VocabCard> get notebookCards {
    final list = _cards.where((c) => c.isInNotebook).toList();
    list.sort((a, b) {
      if (a.isActiveMistake != b.isActiveMistake) {
        return a.isActiveMistake ? -1 : 1;
      }
      final lapseCmp = b.lapseCount.compareTo(a.lapseCount);
      if (lapseCmp != 0) return lapseCmp;
      if (a.isStarred != b.isStarred) return a.isStarred ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  /// 活跃错题监控列表（含 0/2 待初核 与 1/2 待二次复核，均尚未获得白名单）
  List<VocabCard> get activeMistakeCards {
    final list = _cards.where((c) => c.isActiveMistake).toList();
    list.sort((a, b) {
      if (a.isPendingSecondCheck != b.isPendingSecondCheck) {
        return a.isPendingSecondCheck ? -1 : 1;
      }
      final lapseCmp = b.lapseCount.compareTo(a.lapseCount);
      if (lapseCmp != 0) return lapseCmp;
      return (b.lastMistakeAt ?? b.createdAt)
          .compareTo(a.lastMistakeAt ?? a.createdAt);
    });
    return list;
  }

  /// 已做对 1 次、等待后续再次核对才可给白名单的错题（1/2）
  List<VocabCard> get pendingSecondCheckCards =>
      _cards.where((c) => c.isPendingSecondCheck).toList();

  /// 已通过 2 次独立核对获得白名单的历史错题
  List<VocabCard> get whitelistedMistakeCards {
    final list = _cards.where((c) => c.isMistakeWhitelisted).toList();
    list.sort((a, b) => (b.lastMistakeVerifyAt ?? b.lastReviewedAt ?? 0)
        .compareTo(a.lastMistakeVerifyAt ?? a.lastReviewedAt ?? 0));
    return list;
  }

  /// 近 7 天积累的全部错题（用于每周周期回顾：把一星期积累的错题统一再做一次）
  List<VocabCard> weeklyMistakeCards({DateTime? now}) {
    final list = _cards.where((c) => c.isWeeklyMistake(now)).toList();
    list.sort((a, b) {
      if (a.isActiveMistake != b.isActiveMistake) {
        return a.isActiveMistake ? -1 : 1;
      }
      return (b.lastMistakeAt ?? b.lastReviewedAt ?? 0)
          .compareTo(a.lastMistakeAt ?? a.lastReviewedAt ?? 0);
    });
    return list;
  }

  /// 是否已到每周错题周期回顾提醒时间（有本周错题，且距上次周回顾 >= 7 天或从未做过周回顾）
  bool isWeeklyMistakeReviewDue({DateTime? now}) {
    final weekly = weeklyMistakeCards(now: now);
    if (weekly.isEmpty) return false;
    final lastKey = _settings.lastWeeklyMistakeReviewDateKey;
    if (lastKey == null || lastKey.isEmpty) return true;
    final parsed = DateTime.tryParse(lastKey);
    if (parsed == null) return true;
    final ref = now ?? DateTime.now();
    return ref.difference(parsed).inDays >= 7;
  }

  /// 测验卡片的来源标签（用于在选词快测 / 拼写听写中直观展示「本批新学」「往期回顾」「待二次复核」等状态）
  String quizOriginTag(VocabCard card) {
    if (card.isPendingSecondCheck) return '错题待二次复核 (1/2)';
    if (card.isActiveMistake) return '错题监控 (0/2)';
    final allCurrentBatchIds = <String>{};
    for (final d in autoUpdateDecks) {
      allCurrentBatchIds.addAll(d.currentBatchCardIds);
    }
    if (allCurrentBatchIds.contains(card.id)) {
      return '本批新学';
    }
    if (card.lastReviewedAt != null) {
      return '往期回顾';
    }
    return '已学词';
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
    bool activeMistakeOnly = false,
    bool weeklyMistakeOnly = false,
    bool includeNonDueFallback = false,
    int limit = 25,
    DateTime? now,
  }) {
    final currentNow = now ?? DateTime.now();
    if (weeklyMistakeOnly) {
      final list = weeklyMistakeCards(now: currentNow);
      return list.length > limit ? list.sublist(0, limit) : list;
    }
    if (activeMistakeOnly) {
      final list = activeMistakeCards;
      return list.length > limit ? list.sublist(0, limit) : list;
    }

    final deck = deckId != null ? deckById(deckId) : null;
    final pausedPoolDeckIds = _decks
        .where((d) => d.hasWordPool && !d.dailyAutoUpdate)
        .map((d) => d.id)
        .toSet();

    Iterable<VocabCard> pool = _cards;
    if (deckId != null) {
      pool = pool.where((c) => c.deckId == deckId);
    } else if (!notebookOnly) {
      // 全库智能复习时自动跳过用户已从今日计划中暂停的大词池
      pool = pool.where((c) => !pausedPoolDeckIds.contains(c.deckId));
    }
    if (notebookOnly) {
      pool = pool.where((c) => c.isInNotebook);
    }

    final batchNewCards = <VocabCard>[];
    final dueReview = <VocabCard>[];
    final otherNewCards = <VocabCard>[];
    final upcoming = <VocabCard>[];

    final currentBatchIds = deck != null
        ? deck.currentBatchCardIds.toSet()
        : autoUpdateDecks.expand((d) => d.currentBatchCardIds).toSet();

    for (final c in pool) {
      if (c.lastReviewedAt == null) {
        if (currentBatchIds.contains(c.id)) {
          batchNewCards.add(c);
        } else {
          otherNewCards.add(c);
        }
      } else if (c.isDue(currentNow)) {
        dueReview.add(c);
      } else {
        upcoming.add(c);
      }
    }

    dueReview.sort((a, b) => a.nextReviewAt.compareTo(b.nextReviewAt));
    batchNewCards.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    otherNewCards.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    // 当进入指定每日更新词库且本批还有未学新词时，严格只排本批剩余新词（点击“学 10”就正好学 10 张，绝不多出旧词）
    if (deck != null &&
        deck.hasWordPool &&
        deck.dailyAutoUpdate &&
        !notebookOnly &&
        batchNewCards.isNotEmpty) {
      return batchNewCards.length > limit
          ? batchNewCards.sublist(0, limit)
          : batchNewCards;
    }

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

  /// 按权重无放回随机抽样（让活跃错题与薄弱旧词拥有更高复现概率，同时普通已学旧词也有概率被抽到回顾）
  List<VocabCard> _weightedSample(List<VocabCard> candidates, int count) {
    if (count <= 0 || candidates.isEmpty) return const [];
    if (candidates.length <= count) {
      return List<VocabCard>.from(candidates)..shuffle(_random);
    }
    final remaining = List<VocabCard>.from(candidates);
    final picked = <VocabCard>[];

    int weightOf(VocabCard c) {
      if (c.isPendingSecondCheck) return 5; // 待二次复核错题优先安排再核对
      if (c.isActiveMistake) return 4; // 活跃错题高频抽查
      if (c.isDue()) return 2;
      return 1; // 已掌握往期旧词也保留稳定回顾概率
    }

    while (picked.length < count && remaining.isNotEmpty) {
      final totalWeight = remaining.fold<int>(0, (sum, c) => sum + weightOf(c));
      var r = _random.nextInt(totalWeight);
      int chosenIdx = 0;
      for (int i = 0; i < remaining.length; i++) {
        r -= weightOf(remaining[i]);
        if (r < 0) {
          chosenIdx = i;
          break;
        }
      }
      picked.add(remaining.removeAt(chosenIdx));
    }
    return picked;
  }

  /// 构建测验题目集（选词快测 / 拼写听写 / 错题复核 / 每周错题周期回顾）
  /// - 默认 [learnedOnly] = true：严格只从「已经学过」的词中抽题，绝不考未学过的生词；
  /// - 滚动回顾机制：从第 2 天起（存在往期已学词时），自动以约 30% 的比例按权重随机混入前面几天学过的单词进行回顾练习！
  List<VocabCard> buildQuizCards({
    String? deckId,
    bool notebookOnly = false,
    bool activeMistakeOnly = false,
    bool weeklyMistakeOnly = false,
    bool learnedOnly = true,
    int limit = 20,
    DateTime? now,
  }) {
    if (weeklyMistakeOnly) {
      final weekly = weeklyMistakeCards(now: now);
      if (weekly.isEmpty) return const [];
      // 周期回顾完整覆盖近 7 天积累错题（若超过上限则优先考仍活跃错题）
      final cap = max(limit, weekly.length);
      return weekly.take(cap).toList()..shuffle(_random);
    }

    if (activeMistakeOnly) {
      final active = activeMistakeCards;
      if (active.isEmpty) return const [];
      return active.take(max(limit, active.length)).toList()..shuffle(_random);
    }

    if (notebookOnly) {
      final nb = notebookCards.where((c) {
        if (deckId != null && c.deckId != deckId) return false;
        return true;
      }).toList();
      return _weightedSample(nb, limit);
    }

    final pausedPoolDeckIds = deckId == null
        ? _decks
            .where((d) => d.hasWordPool && !d.dailyAutoUpdate)
            .map((d) => d.id)
            .toSet()
        : const <String>{};

    final pool = _cards.where((c) {
      if (deckId != null && c.deckId != deckId) return false;
      if (deckId == null && pausedPoolDeckIds.contains(c.deckId)) return false;
      if (learnedOnly && c.lastReviewedAt == null) return false;
      return true;
    }).toList();
    if (pool.isEmpty) return const [];

    // 区分「本批新学词」与「往期已学回顾词」
    final currentBatchIdSet = <String>{};
    if (deckId != null) {
      final d = deckById(deckId);
      if (d != null) {
        currentBatchIdSet.addAll(d.currentBatchCardIds);
      }
    } else {
      for (final d in autoUpdateDecks) {
        currentBatchIdSet.addAll(d.currentBatchCardIds);
      }
    }

    final currentBatchLearned = <VocabCard>[];
    final historicalLearned = <VocabCard>[];
    for (final c in pool) {
      if (currentBatchIdSet.contains(c.id)) {
        currentBatchLearned.add(c);
      } else {
        historicalLearned.add(c);
      }
    }

    // 第 2 天及以后存在往期已学词：按约 30% 比例概率混入前面学过的单词回顾（优先复核 1/2 错题与薄弱词，同时随机回顾已掌握旧词）
    if (historicalLearned.isNotEmpty && currentBatchLearned.isNotEmpty) {
      final histQuota = min(
        historicalLearned.length,
        max(1, (limit * 0.30).round()),
      );
      final pickedHistorical = _weightedSample(historicalLearned, histQuota);

      final currentQuota = max(0, limit - pickedHistorical.length);
      final pickedCurrent = _weightedSample(currentBatchLearned, currentQuota);

      final selected = <VocabCard>[...pickedCurrent, ...pickedHistorical];

      // 若本批词数少于目标，用剩余往期词补齐
      if (selected.length < limit) {
        final selectedIds = selected.map((e) => e.id).toSet();
        final extraHistorical = historicalLearned
            .where((c) => !selectedIds.contains(c.id))
            .toList();
        selected.addAll(
          _weightedSample(extraHistorical, limit - selected.length),
        );
      }

      selected.shuffle(_random);
      return selected;
    }

    // 第 1 天仅含本批已学词（或全部为历史词）
    return _weightedSample(pool, limit);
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
    final accent = accentOverride ?? _settings.englishAccent;
    final locale = resolveLocaleForCard(card, accentOverride: accentOverride);
    if (locale.toLowerCase().startsWith('en')) {
      return _tts.speak(
        card.word,
        locale: locale,
        speechRate: (_settings.speechRate * accent.rateScale).clamp(0.25, 0.85),
        pitch: accent.pitch,
        preferredVoices: accent.preferredVoices,
        voiceKey: 'en:${accent.code}',
      );
    }
    return speakText(card.word, locale: locale);
  }

  /// 通用语音朗读（日语优先播放所选离线神经网络声库 Nanami/软糯甜声/Keita，词表外长句或英语按所选声线风格走 TTS）
  Future<bool> speakText(
    String text, {
    required String locale,
    double? rate,
  }) async {
    final lower = locale.toLowerCase();
    if (lower.startsWith('ja')) {
      final jaStyle = _settings.japaneseVoice;
      final isSlow = rate != null && rate < 0.42;
      final playedOffline = await _jaAudio.playIfAvailable(
        text,
        assetFolder: jaStyle.assetFolder,
        slow: isSlow,
      );
      if (playedOffline) {
        return true;
      }
      final preferredJa = jaStyle == JapaneseVoiceStyle.keita
          ? const ['keita', 'ichiro', 'otoya', 'male']
          : const [
              'nanami',
              'shiori',
              'mayu',
              'aoi',
              'kyoko',
              'o-ren',
              'haruka',
              'sayaka',
              'female',
            ];
      return _tts.speak(
        text,
        locale: locale,
        speechRate:
            ((rate ?? _settings.speechRate) * jaStyle.ttsRateScale).clamp(0.25, 0.85),
        pitch: jaStyle.ttsPitch,
        preferredVoices: preferredJa,
        voiceKey: 'ja:${jaStyle.code}',
      );
    }
    if (lower.startsWith('en')) {
      final accent = _settings.englishAccent;
      return _tts.speak(
        text,
        locale: locale,
        speechRate:
            ((rate ?? _settings.speechRate) * accent.rateScale).clamp(0.25, 0.85),
        pitch: accent.pitch,
        preferredVoices: accent.preferredVoices,
        voiceKey: 'en:${accent.code}',
      );
    }
    return _tts.speak(
      text,
      locale: locale,
      speechRate: rate ?? _settings.speechRate,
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

  Future<VocabCard?> recordQuizOutcome(
    String cardId,
    bool isCorrect, {
    DateTime? now,
  }) async {
    final index = _cards.indexWhere((c) => c.id == cardId);
    if (index == -1) return null;

    final current = _cards[index];
    final wasNew = current.lastReviewedAt == null;
    final quality = isCorrect ? ReviewQuality.good : ReviewQuality.again;
    final updated = Sm2Service.review(current, quality, now: now);
    _cards[index] = updated;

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
    return updated;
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
    // 取消星标；若仍是活跃错题，仅移除星标不绕过双重核对白名单监控
    _cards[idx] = _cards[idx].copyWith(isStarred: false);
    notifyListeners();
    await _storage.saveCards(_cards);
    _scheduleAutoSync();
  }

  /// 撤销翻卡页面刚刚误触的一次评分（原样还原卡片状态、今日统计计数及词库本批完成标记）
  Future<void> undoSm2Review({
    required VocabCard previousCard,
    required bool wasNew,
    required bool wasCorrect,
    DateTime? now,
  }) async {
    final idx = _cards.indexWhere((c) => c.id == previousCard.id);
    if (idx == -1) return;

    _cards[idx] = previousCard;

    // 同步回退今日打卡统计中的误触 +1
    final key = StudyDateUtils.todayKey(now);
    final existing = _stats[key];
    if (existing != null) {
      _stats[key] = existing.copyWith(
        reviewedCount: max(0, existing.reviewedCount - 1),
        newLearnedCount:
            max(0, existing.newLearnedCount - (wasNew ? 1 : 0)),
        correctCount:
            max(0, existing.correctCount - (wasCorrect ? 1 : 0)),
      );
    }

    // 如果回退后该词变成未学且属于词库当前批次，撤销本批已完成状态
    bool deckChanged = false;
    final deckIdx = _decks.indexWhere((d) => d.id == previousCard.deckId);
    if (deckIdx != -1 &&
        previousCard.lastReviewedAt == null &&
        _decks[deckIdx].currentBatchCardIds.contains(previousCard.id) &&
        _decks[deckIdx].lastBatchCompletedDateKey != null) {
      _decks[deckIdx] = _decks[deckIdx].copyWith(
        clearLastBatchCompletedDateKey: true,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      deckChanged = true;
    }

    notifyListeners();
    await Future.wait([
      _storage.saveCards(_cards),
      _storage.saveStats(_stats),
      if (deckChanged) _storage.saveDecks(_decks),
    ]);
    _scheduleAutoSync();
  }

  /// 将单张误触的单词卡片重置为「未学习」状态（重新回到今日待学队列）
  Future<void> resetCardProgress(String cardId) async {
    final idx = _cards.indexWhere((c) => c.id == cardId);
    if (idx == -1) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final target = _cards[idx];
    _cards[idx] = target.copyWith(
      repetitions: 0,
      intervalDays: 0,
      easeFactor: Sm2Service.defaultEaseFactor,
      nextReviewAt: now,
      clearLastReviewedAt: true,
      correctCount: 0,
      lapseCount: 0,
      mistakeConsecutiveCorrect: 0,
      clearLastMistakeAt: true,
      clearLastMistakeVerifyAt: true,
      mistakeCleared: false,
    );

    bool deckChanged = false;
    final deckIdx = _decks.indexWhere((d) => d.id == target.deckId);
    if (deckIdx != -1 &&
        _decks[deckIdx].currentBatchCardIds.contains(target.id)) {
      _decks[deckIdx] = _decks[deckIdx].copyWith(
        clearLastBatchCompletedDateKey: true,
        clearLastChoiceQuizCompletedBatchDateKey: true,
        clearLastSpellingQuizCompletedBatchDateKey: true,
        updatedAt: now,
      );
      deckChanged = true;
    }

    notifyListeners();
    await Future.wait([
      _storage.saveCards(_cards),
      if (deckChanged) _storage.saveDecks(_decks),
    ]);
    _scheduleAutoSync();
  }

  /// 仅重置每日更新词库「当前批次今日新词」的学习进度（保留往期已学记录）
  Future<void> resetCurrentBatchProgress(String deckId) async {
    final deckIdx = _decks.indexWhere((d) => d.id == deckId);
    if (deckIdx == -1) return;
    final deck = _decks[deckIdx];
    final batchSet = deck.currentBatchCardIds.toSet();
    if (batchSet.isEmpty) {
      await resetDeckProgress(deckId);
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    _cards = _cards.map((c) {
      if (c.deckId != deckId || !batchSet.contains(c.id)) return c;
      return c.copyWith(
        repetitions: 0,
        intervalDays: 0,
        easeFactor: Sm2Service.defaultEaseFactor,
        nextReviewAt: now,
        clearLastReviewedAt: true,
        correctCount: 0,
        lapseCount: 0,
        mistakeConsecutiveCorrect: 0,
        clearLastMistakeAt: true,
        clearLastMistakeVerifyAt: true,
        mistakeCleared: false,
      );
    }).toList();

    _decks[deckIdx] = deck.copyWith(
      clearLastBatchCompletedDateKey: true,
      clearLastChoiceQuizCompletedBatchDateKey: true,
      clearLastSpellingQuizCompletedBatchDateKey: true,
      updatedAt: now,
    );

    notifyListeners();
    await _persistDecksAndCards();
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
        mistakeConsecutiveCorrect: 0,
        clearLastMistakeAt: true,
        clearLastMistakeVerifyAt: true,
        mistakeCleared: false,
      );
    }).toList();
    final idx = _decks.indexWhere((d) => d.id == deckId);
    if (idx != -1) {
      _decks[idx] = _decks[idx].copyWith(
        clearLastBatchCompletedDateKey: true,
        clearLastChoiceQuizCompletedBatchDateKey: true,
        clearLastSpellingQuizCompletedBatchDateKey: true,
        updatedAt: now,
      );
    }
    notifyListeners();
    await _persistDecksAndCards();
    await _storage.saveDeletedCards(_deletedCards);
    _scheduleAutoSync();
  }

  /// 重置「今日复习统计」：将今日已复习数/正确率/进度环清零；
  /// 当 [resetBatchCards] 为 true 时，同步将所有今日计划词库的本批新词重置为未学，并清空今日测验通关标记
  Future<void> resetTodayProgress({
    bool resetBatchCards = true,
    DateTime? now,
  }) async {
    final currentNow = now ?? DateTime.now();
    final todayKey = StudyDateUtils.todayKey(currentNow);
    final nowMs = currentNow.millisecondsSinceEpoch;

    _stats.remove(todayKey);

    if (resetBatchCards) {
      final batchCardIds = <String>{};
      for (int i = 0; i < _decks.length; i++) {
        final d = _decks[i];
        if (!d.dailyAutoUpdate && d.hasWordPool) continue;
        if (d.currentBatchCardIds.isNotEmpty) {
          batchCardIds.addAll(d.currentBatchCardIds);
        }
        _decks[i] = d.copyWith(
          clearLastBatchCompletedDateKey: true,
          clearLastChoiceQuizCompletedBatchDateKey: true,
          clearLastSpellingQuizCompletedBatchDateKey: true,
          updatedAt: nowMs,
        );
      }

      if (batchCardIds.isNotEmpty) {
        _cards = _cards.map((c) {
          if (!batchCardIds.contains(c.id)) return c;
          return c.copyWith(
            repetitions: 0,
            intervalDays: 0,
            easeFactor: Sm2Service.defaultEaseFactor,
            nextReviewAt: nowMs,
            clearLastReviewedAt: true,
            correctCount: 0,
            lapseCount: 0,
            mistakeConsecutiveCorrect: 0,
            clearLastMistakeAt: true,
            clearLastMistakeVerifyAt: true,
            mistakeCleared: false,
          );
        }).toList();
      }
    }

    notifyListeners();
    await Future.wait([
      _storage.saveStats(_stats),
      if (resetBatchCards) _storage.saveDecks(_decks),
      if (resetBatchCards) _storage.saveCards(_cards),
    ]);
    _scheduleAutoSync();
  }

  // ===================== 多设备云端同步 =====================

  Future<void> updateSyncConfig(CloudSyncConfig next) async {
    _syncConfig = next;
    notifyListeners();
    await _storage.saveSyncConfig(_syncConfig);
  }

  /// 全局下拉刷新统一入口：
  /// 1. 已配置飞牛 WebDAV / Gist 云同步时，立即拉取并智能合并多设备最新数据（无需关后台重启）；
  /// 2. 自动检查跨日更新与批次对齐并通知全应用界面刷新。
  Future<String> refreshAll() async {
    if (_syncConfig.isConfigured) {
      return syncNow(silent: true);
    }
    final notices = await checkAndRunDailyAutoUpdates();
    if (await _sanitizeAutoUpdateDecks()) {
      await _persistAll();
    }
    notifyListeners();
    if (notices.isNotEmpty) {
      return '已刷新并解锁新词：${notices.join("，")}';
    }
    return '已刷新最新学习状态（配置飞牛云同步后下拉可自动拉取其他设备进度）';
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

  /// 手动补充或恢复内置词库「CEFR A1（零基础生存）」（不影响用户自定义词库与现有学习进度）
  Future<String> restoreBuiltInDecks() async {
    final seedDecks = SeedData.buildDecks(
      dailyBatchSize: _settings.dailyGoal.clamp(1, 200),
    );
    int restoredDecks = 0;

    final deckIds = _decks.map((d) => d.id).toSet();
    for (final d in seedDecks) {
      if (!deckIds.contains(d.id)) {
        _decks.add(d);
        _deletedDecks.remove(d.id);
        restoredDecks += 1;
      }
    }

    await _releaseInitialPoolBatches();
    notifyListeners();
    await _persistAll();
    _scheduleAutoSync();
    return restoredDecks > 0
        ? '已恢复内置词库《${SeedData.cefrA1DeckName}》'
        : '内置词库《${SeedData.cefrA1DeckName}》已在列表中';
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

  Future<void> appendJaTutorMessage(AiTutorMessage msg) async {
    _jaTutorMessages = [..._jaTutorMessages, msg];
    if (_jaTutorMessages.length > 40) {
      _jaTutorMessages =
          _jaTutorMessages.sublist(_jaTutorMessages.length - 40);
    }
    notifyListeners();
    await _storage.saveJaTutorHistory(_jaTutorMessages);
  }

  Future<void> clearJaTutorHistory() async {
    _jaTutorMessages = [];
    notifyListeners();
    await _storage.saveJaTutorHistory(_jaTutorMessages);
  }

  /// 切换五十音假名「已掌握」打卡状态
  Future<void> toggleMasteredKana(String hiragana) async {
    final next = Set<String>.from(_masteredKana);
    final isNowMastered = next.add(hiragana);
    if (!isNowMastered) {
      next.remove(hiragana);
    }
    _masteredKana = next;
    final nextKanaStatus = Map<String, String>.from(_jaProgress.kanaStatus);
    nextKanaStatus[hiragana] = isNowMastered
        ? JaMasteryStatus.mastered.code
        : JaMasteryStatus.unlearned.code;
    _jaProgress = _jaProgress.copyWith(kanaStatus: nextKanaStatus);
    notifyListeners();
    await Future.wait([
      _storage.saveMasteredKana(_masteredKana),
      _storage.saveJaProgress(_jaProgress),
    ]);
  }

  /// 日语专属：设置某个五十音清音的三态打卡状态（未学习 / 记忆中 / 已掌握），完全独立于英语统计
  Future<void> setJaKanaStatus(
    String hiragana,
    JaMasteryStatus status, {
    bool countInTodayStat = false,
  }) async {
    final nextKanaStatus = Map<String, String>.from(_jaProgress.kanaStatus);
    nextKanaStatus[hiragana] = status.code;

    final nextMastered = Set<String>.from(_masteredKana);
    if (status == JaMasteryStatus.mastered) {
      nextMastered.add(hiragana);
    } else {
      nextMastered.remove(hiragana);
    }
    _masteredKana = nextMastered;

    Map<String, DailyStudyStat> nextStats = _jaProgress.dailyStats;
    if (countInTodayStat) {
      final todayKey = StudyDateUtils.todayKey();
      final oldStat =
          _jaProgress.dailyStats[todayKey] ?? DailyStudyStat(dateKey: todayKey);
      nextStats = Map<String, DailyStudyStat>.from(_jaProgress.dailyStats);
      nextStats[todayKey] = oldStat.copyWith(
        reviewedCount: oldStat.reviewedCount + 1,
        correctCount: oldStat.correctCount +
            (status == JaMasteryStatus.mastered ? 1 : 0),
      );
    }

    _jaProgress = _jaProgress.copyWith(
      kanaStatus: nextKanaStatus,
      dailyStats: nextStats,
    );
    notifyListeners();
    await Future.wait([
      _storage.saveMasteredKana(_masteredKana),
      _storage.saveJaProgress(_jaProgress),
    ]);
  }

  /// 日语专属：在 200 必背词中记录一次翻卡/测验复习并独立累加日语今日统计
  Future<void> recordJaWordReview({
    required int wordId,
    required JaMasteryStatus status,
    required bool isCorrect,
    DateTime? now,
  }) async {
    final todayKey = StudyDateUtils.todayKey(now);
    final oldStat =
        _jaProgress.dailyStats[todayKey] ?? DailyStudyStat(dateKey: todayKey);
    final wasUnlearned =
        _jaProgress.statusOfWord(wordId) == JaMasteryStatus.unlearned;

    final nextWordStatus = Map<int, String>.from(_jaProgress.wordStatus);
    nextWordStatus[wordId] = status.code;

    final nextCounts = Map<int, int>.from(_jaProgress.wordReviewCount);
    nextCounts[wordId] = (nextCounts[wordId] ?? 0) + 1;

    final nextStats = Map<String, DailyStudyStat>.from(_jaProgress.dailyStats);
    nextStats[todayKey] = oldStat.copyWith(
      reviewedCount: oldStat.reviewedCount + 1,
      newLearnedCount: oldStat.newLearnedCount + (wasUnlearned ? 1 : 0),
      correctCount: oldStat.correctCount + (isCorrect ? 1 : 0),
    );

    _jaProgress = _jaProgress.copyWith(
      wordStatus: nextWordStatus,
      wordReviewCount: nextCounts,
      dailyStats: nextStats,
    );
    notifyListeners();
    await _storage.saveJaProgress(_jaProgress);
  }

  /// 日语专属：撤回刚刚在 200 必背词翻卡中的一次误触打卡
  Future<void> undoJaWordReview({
    required int wordId,
    required JaMasteryStatus previousStatus,
    required int previousReviewCount,
    required bool wasUnlearned,
    required bool wasCorrect,
    DateTime? now,
  }) async {
    final todayKey = StudyDateUtils.todayKey(now);
    final nextWordStatus = Map<int, String>.from(_jaProgress.wordStatus);
    nextWordStatus[wordId] = previousStatus.code;

    final nextCounts = Map<int, int>.from(_jaProgress.wordReviewCount);
    nextCounts[wordId] = max(0, previousReviewCount);

    final nextStats = Map<String, DailyStudyStat>.from(_jaProgress.dailyStats);
    final oldStat = nextStats[todayKey];
    if (oldStat != null) {
      nextStats[todayKey] = oldStat.copyWith(
        reviewedCount: max(0, oldStat.reviewedCount - 1),
        newLearnedCount:
            max(0, oldStat.newLearnedCount - (wasUnlearned ? 1 : 0)),
        correctCount: max(0, oldStat.correctCount - (wasCorrect ? 1 : 0)),
      );
    }

    _jaProgress = _jaProgress.copyWith(
      wordStatus: nextWordStatus,
      wordReviewCount: nextCounts,
      dailyStats: nextStats,
    );
    notifyListeners();
    await _storage.saveJaProgress(_jaProgress);
  }

  /// 日语专属：手动切换 200 必背词掌握状态（未学习 / 记忆中 / 已掌握）
  Future<void> setJaWordStatus(int wordId, JaMasteryStatus status) async {
    final nextWordStatus = Map<int, String>.from(_jaProgress.wordStatus);
    nextWordStatus[wordId] = status.code;
    _jaProgress = _jaProgress.copyWith(wordStatus: nextWordStatus);
    notifyListeners();
    await _storage.saveJaProgress(_jaProgress);
  }

  /// 日语专属：保存 200 必背词个人易错笔记
  Future<void> setJaWordNote(int wordId, String note) async {
    final nextNotes = Map<int, String>.from(_jaProgress.wordNotes);
    final trimmed = note.trim();
    if (trimmed.isEmpty) {
      nextNotes.remove(wordId);
    } else {
      nextNotes[wordId] = trimmed;
    }
    _jaProgress = _jaProgress.copyWith(wordNotes: nextNotes);
    notifyListeners();
    await _storage.saveJaProgress(_jaProgress);
  }

  /// 日语专属：独立设置每日日语目标词数（完全不影响英语 dailyGoal）
  Future<void> setJaDailyGoal(int goal) async {
    _jaProgress = _jaProgress.copyWith(dailyGoal: goal.clamp(5, 200));
    notifyListeners();
    await _storage.saveJaProgress(_jaProgress);
  }

  /// 日语专属：切换翻卡正面是否隐藏罗马音（尽早丢罗马音）
  Future<void> setJaHideRomaji(bool hide) async {
    _jaProgress = _jaProgress.copyWith(hideRomaji: hide);
    notifyListeners();
    await _storage.saveJaProgress(_jaProgress);
  }

  /// 日语专属：重置今日日语统计（可选连同清空指定天或全部日语打卡，完全不影响英语板块）
  Future<void> resetJaProgress({
    bool resetTodayStatOnly = true,
    bool resetAllWords = false,
    bool resetAllKana = false,
    List<int>? resetWordIds,
    DateTime? now,
  }) async {
    final todayKey = StudyDateUtils.todayKey(now);
    final nextStats = Map<String, DailyStudyStat>.from(_jaProgress.dailyStats);
    nextStats.remove(todayKey);

    var nextWordStatus = Map<int, String>.from(_jaProgress.wordStatus);
    var nextWordCounts = Map<int, int>.from(_jaProgress.wordReviewCount);
    var nextKanaStatus = Map<String, String>.from(_jaProgress.kanaStatus);

    if (!resetTodayStatOnly) {
      if (resetAllWords) {
        nextWordStatus = {};
        nextWordCounts = {};
      } else if (resetWordIds != null) {
        for (final id in resetWordIds) {
          nextWordStatus.remove(id);
          nextWordCounts.remove(id);
        }
      }
      if (resetAllKana) {
        nextKanaStatus = {};
        _masteredKana = {};
      }
    }

    _jaProgress = _jaProgress.copyWith(
      dailyStats: nextStats,
      wordStatus: nextWordStatus,
      wordReviewCount: nextWordCounts,
      kanaStatus: nextKanaStatus,
    );
    notifyListeners();
    await Future.wait([
      _storage.saveJaProgress(_jaProgress),
      if (resetAllKana) _storage.saveMasteredKana(_masteredKana),
    ]);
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
    _jaAudio.dispose();
    super.dispose();
  }
}
