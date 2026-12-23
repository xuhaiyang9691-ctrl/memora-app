/// AI 接口协议类型（主推 Gemini 官方直连，同时兼容 OpenAI 协议中转站/国产模型）
enum AiProtocol {
  gemini('gemini', 'Gemini 官方直连'),
  openaiCompatible('openai', 'OpenAI 兼容接口 / 中转');

  final String code;
  final String label;

  const AiProtocol(this.code, this.label);

  static AiProtocol fromCode(String? code) {
    return AiProtocol.values.firstWhere(
      (e) => e.code == code,
      orElse: () => AiProtocol.gemini,
    );
  }
}

/// 一键联动官方 Gemini 客户端的默认玩法模式
enum GeminiBridgeMode {
  speaking('speaking', '口语实战', '让 Gemini 当外教引导你在对话里用出这些词'),
  story('story', '故事串联', '把今日词汇编成 150 词地道短文并高亮精讲'),
  quiz('quiz', '薄弱抽测', '针对今日遗忘词与新词出造句小测与辨析'),
  plainList('list', '纯词清单', '仅导出精炼词汇表，供你自由向 Gemini 提问');

  final String code;
  final String label;
  final String subtitle;

  const GeminiBridgeMode(this.code, this.label, this.subtitle);

  static GeminiBridgeMode fromCode(String? code) {
    return GeminiBridgeMode.values.firstWhere(
      (e) => e.code == code,
      orElse: () => GeminiBridgeMode.speaking,
    );
  }
}

/// Gemini / AI 全局配置（本地持久化，可选随飞牛 WebDAV 云同步）
class AiConfig {
  static const String defaultGeminiBaseUrl =
      'https://generativelanguage.googleapis.com';
  static const String defaultGeminiModel = 'gemini-2.5-flash';

  static const List<String> recommendedGeminiModels = [
    'gemini-2.5-flash',
    'gemini-2.5-pro',
    'gemini-2.0-flash',
  ];

  final AiProtocol protocol;
  final String apiKey;
  final String model;
  final String baseUrl;

  /// 是否允许将 API Key 随飞牛 WebDAV / Gist 云同步到其他设备（默认关闭保护隐私）
  final bool syncApiKeyWithCloud;

  /// 傻瓜式一键发给 Gemini 客户端时的默认玩法
  final GeminiBridgeMode defaultBridgeMode;

  /// AI 外教回复是否自动语音朗读
  final bool autoSpeakTutorReply;

  final int updatedAt;

  const AiConfig({
    this.protocol = AiProtocol.gemini,
    this.apiKey = '',
    this.model = defaultGeminiModel,
    this.baseUrl = defaultGeminiBaseUrl,
    this.syncApiKeyWithCloud = false,
    this.defaultBridgeMode = GeminiBridgeMode.speaking,
    this.autoSpeakTutorReply = true,
    this.updatedAt = 0,
  });

  bool get isConfigured => apiKey.trim().isNotEmpty && model.trim().isNotEmpty;

  String get effectiveBaseUrl {
    final trimmed = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) return trimmed;
    return protocol == AiProtocol.gemini
        ? defaultGeminiBaseUrl
        : 'https://api.openai.com/v1';
  }

  AiConfig copyWith({
    AiProtocol? protocol,
    String? apiKey,
    String? model,
    String? baseUrl,
    bool? syncApiKeyWithCloud,
    GeminiBridgeMode? defaultBridgeMode,
    bool? autoSpeakTutorReply,
    int? updatedAt,
  }) {
    return AiConfig(
      protocol: protocol ?? this.protocol,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
      syncApiKeyWithCloud: syncApiKeyWithCloud ?? this.syncApiKeyWithCloud,
      defaultBridgeMode: defaultBridgeMode ?? this.defaultBridgeMode,
      autoSpeakTutorReply: autoSpeakTutorReply ?? this.autoSpeakTutorReply,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson({bool includeApiKey = true}) {
    return {
      'protocol': protocol.code,
      'apiKey': includeApiKey ? apiKey : '',
      'model': model,
      'baseUrl': baseUrl,
      'syncApiKeyWithCloud': syncApiKeyWithCloud,
      'defaultBridgeMode': defaultBridgeMode.code,
      'autoSpeakTutorReply': autoSpeakTutorReply,
      'updatedAt': updatedAt,
    };
  }

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    return AiConfig(
      protocol: AiProtocol.fromCode(json['protocol'] as String?),
      apiKey: (json['apiKey'] as String?) ?? '',
      model: (json['model'] as String?)?.trim().isNotEmpty == true
          ? (json['model'] as String).trim()
          : defaultGeminiModel,
      baseUrl: (json['baseUrl'] as String?) ?? defaultGeminiBaseUrl,
      syncApiKeyWithCloud: (json['syncApiKeyWithCloud'] as bool?) ?? false,
      defaultBridgeMode:
          GeminiBridgeMode.fromCode(json['defaultBridgeMode'] as String?),
      autoSpeakTutorReply: (json['autoSpeakTutorReply'] as bool?) ?? true,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 单词/短语的 Gemini 深度助记结果
class AiWordInsight {
  final String word;
  final String memoryTip;
  final List<({String en, String zh})> examples;
  final String nuanceAndPitfalls;

  const AiWordInsight({
    required this.word,
    required this.memoryTip,
    this.examples = const [],
    this.nuanceAndPitfalls = '',
  });

  /// 格式化为简洁紧凑的卡片记忆笔记，方便一键写入并离线复习
  String toCompactNote() {
    final buf = StringBuffer();
    if (memoryTip.trim().isNotEmpty) {
      buf.writeln('【AI助记】${memoryTip.trim()}');
    }
    if (nuanceAndPitfalls.trim().isNotEmpty) {
      buf.writeln('【辨析/用法】${nuanceAndPitfalls.trim()}');
    }
    if (examples.isNotEmpty) {
      buf.write('【场景例句】${examples.first.en} (${examples.first.zh})');
    }
    return buf.toString().trim();
  }
}

/// 翻译页 Gemini 专家精翻 + 语法精讲结果
class AiGrammarTranslation {
  final String translatedText;
  final List<String> grammarNotes;
  final List<String> nativeAlternatives;
  final List<AiGeneratedCardItem> keyVocab;

  const AiGrammarTranslation({
    required this.translatedText,
    this.grammarNotes = const [],
    this.nativeAlternatives = const [],
    this.keyVocab = const [],
  });
}

/// AI 外教陪练 6 大情景
enum AiTutorScenario {
  free('free', '自由问答', 'en-US', 'en_US', '任何语言学习问题、作文润色或中英日答疑'),
  daily('daily', '日常口语', 'en-US', 'en_US', '轻松生活闲聊，用自然地道英语对话'),
  work('work', '职场商务', 'en-US', 'en_US', '面试、会议、汇报与商务邮件实战'),
  travel('travel', '出国旅行', 'en-US', 'en_US', '机场、酒店、点餐、问路与购物对话'),
  ielts('ielts', '雅思口语', 'en-GB', 'en_GB', '考官追问 + 7.5+ 高分表达替换'),
  japanese('japanese', '日语实战', 'ja-JP', 'ja_JP', 'N5-N2 日语实用会话，附假名与中文对照');

  final String code;
  final String label;
  final String ttsLocale;
  final String sttLocale;
  final String description;

  const AiTutorScenario(
    this.code,
    this.label,
    this.ttsLocale,
    this.sttLocale,
    this.description,
  );
}

/// AI 生成词库 / 对话生词 / Gemini 吸词回流通用的候选词条
class AiGeneratedCardItem {
  final String word;
  final String phonetic;
  final String partOfSpeech;
  final String meaning;
  final String example;
  final String exampleTranslation;
  final String note;
  bool selected;

  AiGeneratedCardItem({
    required this.word,
    this.phonetic = '',
    this.partOfSpeech = '',
    required this.meaning,
    this.example = '',
    this.exampleTranslation = '',
    this.note = '',
    this.selected = true,
  });

  Map<String, dynamic> toJson() => {
        'word': word,
        'phonetic': phonetic,
        'partOfSpeech': partOfSpeech,
        'meaning': meaning,
        'example': example,
        'exampleTranslation': exampleTranslation,
        'note': note,
      };

  factory AiGeneratedCardItem.fromJson(Map<String, dynamic> json) {
    return AiGeneratedCardItem(
      word: (json['word'] ?? json['w'] ?? '').toString().trim(),
      phonetic: (json['phonetic'] ?? json['p'] ?? '').toString().trim(),
      partOfSpeech:
          (json['partOfSpeech'] ?? json['pos'] ?? '').toString().trim(),
      meaning: (json['meaning'] ?? json['m'] ?? '').toString().trim(),
      example: (json['example'] ?? json['ex'] ?? '').toString().trim(),
      exampleTranslation:
          (json['exampleTranslation'] ?? json['exz'] ?? '').toString().trim(),
      note: (json['note'] ?? json['n'] ?? '').toString().trim(),
    );
  }
}

/// AI 外教聊天消息模型
class AiTutorMessage {
  final String id;
  final bool isUser;
  final String text;
  final String translationZh;
  final String correctionTip;
  final List<AiGeneratedCardItem> vocabChips;
  final int createdAt;

  const AiTutorMessage({
    required this.id,
    required this.isUser,
    required this.text,
    this.translationZh = '',
    this.correctionTip = '',
    this.vocabChips = const [],
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'isUser': isUser,
        'text': text,
        'translationZh': translationZh,
        'correctionTip': correctionTip,
        'vocabChips': vocabChips.map((e) => e.toJson()).toList(),
        'createdAt': createdAt,
      };

  factory AiTutorMessage.fromJson(Map<String, dynamic> json) {
    final rawChips = (json['vocabChips'] as List<dynamic>?) ?? const [];
    return AiTutorMessage(
      id: (json['id'] as String?) ?? '',
      isUser: (json['isUser'] as bool?) ?? false,
      text: (json['text'] as String?) ?? '',
      translationZh: (json['translationZh'] as String?) ?? '',
      correctionTip: (json['correctionTip'] as String?) ?? '',
      vocabChips: rawChips
          .whereType<Map<String, dynamic>>()
          .map(AiGeneratedCardItem.fromJson)
          .where((e) => e.word.isNotEmpty)
          .toList(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}
