import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_config.dart';
import '../models/japanese_course.dart';
import '../models/study_stats.dart';
import '../models/sync_config.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';

/// 基于 SharedPreferences 的轻量级全平台本地存储服务（V2.0 支持同步配置与删除墓碑）
class StorageService {
  static const String _keyInitialized = 'vocab_deck_initialized_v1';
  static const String _keySchemaVersion = 'vocab_deck_schema_version';
  static const String _keyDecks = 'vocab_deck_decks_v1';
  static const String _keyCards = 'vocab_deck_cards_v1';
  static const String _keyStats = 'vocab_deck_stats_v1';
  static const String _keySettings = 'vocab_deck_settings_v1';
  static const String _keySyncConfig = 'vocab_deck_sync_config_v2';
  static const String _keyDeletedDecks = 'vocab_deck_deleted_decks_v2';
  static const String _keyDeletedCards = 'vocab_deck_deleted_cards_v2';
  static const String _keyAiConfig = 'vocab_deck_ai_config_v4';
  static const String _keyTutorHistory = 'vocab_deck_tutor_history_v4';
  static const String _keyMasteredKana = 'vocab_deck_mastered_kana_v4';
  static const String _keyJaProgress = 'vocab_deck_ja_progress_v1';
  static const String _keyJaTutorHistory = 'vocab_deck_ja_tutor_history_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  Future<bool> isInitialized() async {
    final prefs = await _instance();
    return prefs.getBool(_keyInitialized) ?? false;
  }

  Future<void> markInitialized() async {
    final prefs = await _instance();
    await prefs.setBool(_keyInitialized, true);
  }

  Future<int> getSchemaVersion() async {
    final prefs = await _instance();
    return prefs.getInt(_keySchemaVersion) ?? 1;
  }

  Future<void> setSchemaVersion(int version) async {
    final prefs = await _instance();
    await prefs.setInt(_keySchemaVersion, version);
  }

  Future<List<VocabDeck>> loadDecks() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyDecks);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((item) => VocabDeck.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveDecks(List<VocabDeck> decks) async {
    final prefs = await _instance();
    final encoded = jsonEncode(decks.map((d) => d.toJson()).toList());
    await prefs.setString(_keyDecks, encoded);
  }

  Future<List<VocabCard>> loadCards() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyCards);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((item) => VocabCard.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveCards(List<VocabCard> cards) async {
    final prefs = await _instance();
    final encoded = jsonEncode(cards.map((c) => c.toJson()).toList());
    await prefs.setString(_keyCards, encoded);
  }

  Future<Map<String, DailyStudyStat>> loadStats() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyStats);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map(
      (key, value) => MapEntry(
        key,
        DailyStudyStat.fromJson(value as Map<String, dynamic>),
      ),
    );
  }

  Future<void> saveStats(Map<String, DailyStudyStat> stats) async {
    final prefs = await _instance();
    final encoded = jsonEncode(
      stats.map((key, value) => MapEntry(key, value.toJson())),
    );
    await prefs.setString(_keyStats, encoded);
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keySettings);
    if (raw == null || raw.isEmpty) return const AppSettings();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return AppSettings.fromJson(decoded);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await _instance();
    await prefs.setString(_keySettings, jsonEncode(settings.toJson()));
  }

  Future<CloudSyncConfig> loadSyncConfig() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keySyncConfig);
    if (raw == null || raw.isEmpty) return const CloudSyncConfig();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return CloudSyncConfig.fromJson(decoded);
  }

  Future<void> saveSyncConfig(CloudSyncConfig config) async {
    final prefs = await _instance();
    await prefs.setString(_keySyncConfig, jsonEncode(config.toJson()));
  }

  Future<Map<String, int>> loadDeletedDecks() async {
    return _loadIntMap(_keyDeletedDecks);
  }

  Future<void> saveDeletedDecks(Map<String, int> map) async {
    await _saveIntMap(_keyDeletedDecks, map);
  }

  Future<Map<String, int>> loadDeletedCards() async {
    return _loadIntMap(_keyDeletedCards);
  }

  Future<void> saveDeletedCards(Map<String, int> map) async {
    await _saveIntMap(_keyDeletedCards, map);
  }

  Future<AiConfig> loadAiConfig() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyAiConfig);
    if (raw == null || raw.isEmpty) return const AiConfig();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return AiConfig.fromJson(decoded);
  }

  Future<void> saveAiConfig(AiConfig config) async {
    final prefs = await _instance();
    await prefs.setString(_keyAiConfig, jsonEncode(config.toJson()));
  }

  Future<List<AiTutorMessage>> loadTutorHistory() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyTutorHistory);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(AiTutorMessage.fromJson)
        .toList();
  }

  Future<void> saveTutorHistory(List<AiTutorMessage> messages) async {
    final prefs = await _instance();
    final trimmed = messages.length > 40
        ? messages.sublist(messages.length - 40)
        : messages;
    await prefs.setString(
      _keyTutorHistory,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  Future<Set<String>> loadMasteredKana() async {
    final prefs = await _instance();
    final list = prefs.getStringList(_keyMasteredKana);
    return list == null ? <String>{} : list.toSet();
  }

  Future<void> saveMasteredKana(Set<String> mastered) async {
    final prefs = await _instance();
    await prefs.setStringList(_keyMasteredKana, mastered.toList());
  }

  Future<JaStudyProgress> loadJaProgress() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyJaProgress);
    if (raw == null || raw.isEmpty) return const JaStudyProgress();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return JaStudyProgress.fromJson(decoded);
  }

  Future<void> saveJaProgress(JaStudyProgress progress) async {
    final prefs = await _instance();
    await prefs.setString(_keyJaProgress, jsonEncode(progress.toJson()));
  }

  Future<List<AiTutorMessage>> loadJaTutorHistory() async {
    final prefs = await _instance();
    final raw = prefs.getString(_keyJaTutorHistory);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(AiTutorMessage.fromJson)
        .toList();
  }

  Future<void> saveJaTutorHistory(List<AiTutorMessage> messages) async {
    final prefs = await _instance();
    final trimmed = messages.length > 40
        ? messages.sublist(messages.length - 40)
        : messages;
    await prefs.setString(
      _keyJaTutorHistory,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  Future<Map<String, int>> _loadIntMap(String key) async {
    final prefs = await _instance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
  }

  Future<void> _saveIntMap(String key, Map<String, int> map) async {
    final prefs = await _instance();
    await prefs.setString(key, jsonEncode(map));
  }
}
