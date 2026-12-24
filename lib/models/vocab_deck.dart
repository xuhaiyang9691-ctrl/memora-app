import 'vocab_card.dart';

/// 词库分类标签
enum DeckCategory {
  core('高频核心'),
  phrases('常见词组'),
  daily('日常口语'),
  business('职场商务'),
  exam('四六级/雅思'),
  japanese('日语专栏'),
  multilingual('多语种'),
  custom('自定义');

  final String label;
  const DeckCategory(this.label);

  static DeckCategory fromName(String? name) {
    return DeckCategory.values.firstWhere(
      (e) => e.name == name,
      orElse: () => DeckCategory.custom,
    );
  }
}

/// 词库（Deck）数据模型（V2.0 支持离线大词池每日自动更新与多设备同步时间戳）
class VocabDeck {
  final String id;
  final String name;
  final String description;
  final DeckLanguage language;
  final DeckCategory category;

  /// 主题色（ARGB 整数值）
  final int colorValue;

  /// 封面图标标识（映射到 Material Icons）
  final String iconKey;

  /// 是否为内置词库（仅做标记，所有词库均允许用户自由删除与编辑）
  final bool isBuiltIn;

  /// 创建时间（毫秒时间戳）
  final int createdAt;

  /// 最后更新时间（用于多设备云端同步合并）
  final int updatedAt;

  // ---- V2.0 离线大词池 & 每日自动更新状态字段 ----
  /// 绑定的离线大词池 Asset 路径（如 assets/vocab/en_core_6000.json）
  final String? poolAssetPath;

  /// 离线大词池总词数（如 6000 / 3000）
  final int poolTotalCount;

  /// 是否启用每日自动更新（完成当前批次练习后，次日自动解锁下一批；未完成则不更新）
  final bool dailyAutoUpdate;

  /// 每次自动更新的新词数量（默认 20 词，可自由调节）
  final int dailyBatchSize;

  /// 已从离线词池解锁到本词库的词条总数
  final int poolReleasedCount;

  /// 当前最新批次释放的日期键（YYYY-MM-DD）
  final String? currentBatchDateKey;

  /// 当前最新批次包含的卡片 ID 列表（用于判定用户是否完成当日批次练习）
  final List<String> currentBatchCardIds;

  /// 当前批次完成全部三关（翻卡 + 选词快测 + 拼写听写）的日期键（YYYY-MM-DD；为 null 表示尚未通关）
  final String? lastBatchCompletedDateKey;

  /// 已完成「选词快测」对应的批次日期键（需与 currentBatchDateKey 一致才算本批已通过选词快测）
  final String? lastChoiceQuizCompletedBatchDateKey;

  /// 已完成「拼写听写」对应的批次日期键（需与 currentBatchDateKey 一致才算本批已通过拼写听写）
  final String? lastSpellingQuizCompletedBatchDateKey;

  const VocabDeck({
    required this.id,
    required this.name,
    required this.description,
    required this.language,
    required this.category,
    required this.colorValue,
    this.iconKey = 'book',
    this.isBuiltIn = false,
    required this.createdAt,
    int? updatedAt,
    this.poolAssetPath,
    this.poolTotalCount = 0,
    this.dailyAutoUpdate = false,
    this.dailyBatchSize = 20,
    this.poolReleasedCount = 0,
    this.currentBatchDateKey,
    this.currentBatchCardIds = const [],
    this.lastBatchCompletedDateKey,
    this.lastChoiceQuizCompletedBatchDateKey,
    this.lastSpellingQuizCompletedBatchDateKey,
  }) : updatedAt = updatedAt ?? createdAt;

  /// 是否绑定了海量离线词池
  bool get hasWordPool =>
      poolAssetPath != null && poolAssetPath!.isNotEmpty && poolTotalCount > 0;

  /// 离线词池是否还有未解锁的词条
  bool get hasMorePoolWords => hasWordPool && poolReleasedCount < poolTotalCount;

  /// 当前批次是否已完成「选词快测」通关
  bool get isChoiceQuizDoneForCurrentBatch =>
      currentBatchDateKey != null &&
      lastChoiceQuizCompletedBatchDateKey == currentBatchDateKey;

  /// 当前批次是否已完成「拼写听写」通关
  bool get isSpellingQuizDoneForCurrentBatch =>
      currentBatchDateKey != null &&
      lastSpellingQuizCompletedBatchDateKey == currentBatchDateKey;

  VocabDeck copyWith({
    String? id,
    String? name,
    String? description,
    DeckLanguage? language,
    DeckCategory? category,
    int? colorValue,
    String? iconKey,
    bool? isBuiltIn,
    int? createdAt,
    int? updatedAt,
    String? poolAssetPath,
    int? poolTotalCount,
    bool? dailyAutoUpdate,
    int? dailyBatchSize,
    int? poolReleasedCount,
    String? currentBatchDateKey,
    List<String>? currentBatchCardIds,
    String? lastBatchCompletedDateKey,
    bool clearLastBatchCompletedDateKey = false,
    String? lastChoiceQuizCompletedBatchDateKey,
    bool clearLastChoiceQuizCompletedBatchDateKey = false,
    String? lastSpellingQuizCompletedBatchDateKey,
    bool clearLastSpellingQuizCompletedBatchDateKey = false,
  }) {
    return VocabDeck(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      language: language ?? this.language,
      category: category ?? this.category,
      colorValue: colorValue ?? this.colorValue,
      iconKey: iconKey ?? this.iconKey,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      poolAssetPath: poolAssetPath ?? this.poolAssetPath,
      poolTotalCount: poolTotalCount ?? this.poolTotalCount,
      dailyAutoUpdate: dailyAutoUpdate ?? this.dailyAutoUpdate,
      dailyBatchSize: dailyBatchSize ?? this.dailyBatchSize,
      poolReleasedCount: poolReleasedCount ?? this.poolReleasedCount,
      currentBatchDateKey: currentBatchDateKey ?? this.currentBatchDateKey,
      currentBatchCardIds: currentBatchCardIds ?? this.currentBatchCardIds,
      lastBatchCompletedDateKey: clearLastBatchCompletedDateKey
          ? null
          : (lastBatchCompletedDateKey ?? this.lastBatchCompletedDateKey),
      lastChoiceQuizCompletedBatchDateKey:
          clearLastChoiceQuizCompletedBatchDateKey
              ? null
              : (lastChoiceQuizCompletedBatchDateKey ??
                  this.lastChoiceQuizCompletedBatchDateKey),
      lastSpellingQuizCompletedBatchDateKey:
          clearLastSpellingQuizCompletedBatchDateKey
              ? null
              : (lastSpellingQuizCompletedBatchDateKey ??
                  this.lastSpellingQuizCompletedBatchDateKey),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'language': language.code,
      'category': category.name,
      'colorValue': colorValue,
      'iconKey': iconKey,
      'isBuiltIn': isBuiltIn,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'poolAssetPath': poolAssetPath,
      'poolTotalCount': poolTotalCount,
      'dailyAutoUpdate': dailyAutoUpdate,
      'dailyBatchSize': dailyBatchSize,
      'poolReleasedCount': poolReleasedCount,
      'currentBatchDateKey': currentBatchDateKey,
      'currentBatchCardIds': currentBatchCardIds,
      'lastBatchCompletedDateKey': lastBatchCompletedDateKey,
      'lastChoiceQuizCompletedBatchDateKey':
          lastChoiceQuizCompletedBatchDateKey,
      'lastSpellingQuizCompletedBatchDateKey':
          lastSpellingQuizCompletedBatchDateKey,
    };
  }

  factory VocabDeck.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final created = (json['createdAt'] as num?)?.toInt() ?? now;
    return VocabDeck(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '未命名词库').toString(),
      description: (json['description'] ?? '').toString(),
      language: DeckLanguage.fromCode(json['language']?.toString()),
      category: DeckCategory.fromName(json['category']?.toString()),
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF4F46E5,
      iconKey: (json['iconKey'] ?? 'book').toString(),
      isBuiltIn: json['isBuiltIn'] == true,
      createdAt: created,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? created,
      poolAssetPath: json['poolAssetPath']?.toString(),
      poolTotalCount: (json['poolTotalCount'] as num?)?.toInt() ?? 0,
      dailyAutoUpdate: json['dailyAutoUpdate'] == true,
      dailyBatchSize: (json['dailyBatchSize'] as num?)?.toInt() ?? 20,
      poolReleasedCount: (json['poolReleasedCount'] as num?)?.toInt() ?? 0,
      currentBatchDateKey: json['currentBatchDateKey']?.toString(),
      currentBatchCardIds: (json['currentBatchCardIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      lastBatchCompletedDateKey: json['lastBatchCompletedDateKey']?.toString(),
      lastChoiceQuizCompletedBatchDateKey:
          json['lastChoiceQuizCompletedBatchDateKey']?.toString(),
      lastSpellingQuizCompletedBatchDateKey:
          json['lastSpellingQuizCompletedBatchDateKey']?.toString(),
    );
  }
}
