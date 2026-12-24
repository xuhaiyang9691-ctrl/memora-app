/// AI 接口协议类型（Gemini 官方协议与 OpenAI 标准兼容协议）
enum AiProtocol {
  gemini('gemini', 'Gemini 官方直连'),
  openaiCompatible('openai', 'OpenAI 兼容协议');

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

/// 三大内置 AI 一键切换预设（仅保留 DeepSeek / Gemini / OpenAI）
enum AiProviderPreset {
  deepseek(
    code: 'deepseek',
    label: 'DeepSeek',
    badge: '国内免代理直连',
    protocol: AiProtocol.openaiCompatible,
    defaultBaseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-chat',
    recommendedModels: ['deepseek-chat', 'deepseek-reasoner'],
    keyHint: 'sk-...',
    keyGuideUrl: 'https://platform.deepseek.com/api_keys',
    keyGuideSteps:
        '1. 无需代理，直接打开 platform.deepseek.com/api_keys 登录\n'
        '2. 点击「创建 API Key」复制密钥（sk-...）\n'
        '3. 粘贴到下方输入框并点「保存并测试连接」，手机外出不开代理也能随时用！',
  ),
  gemini(
    code: 'gemini',
    label: 'Gemini',
    badge: '官方直连',
    protocol: AiProtocol.gemini,
    defaultBaseUrl: 'https://generativelanguage.googleapis.com',
    defaultModel: 'gemini-3.5-flash-lite',
    recommendedModels: [
      'gemini-3.5-flash-lite',
      'gemini-3.5-flash',
      'gemini-3.5-pro',
      'gemini-2.5-flash',
    ],
    keyHint: 'AIzaSy... / AQ...',
    keyGuideUrl: 'https://aistudio.google.com/apikey',
    keyGuideSteps:
        '1. 开启代理，用 Google 账号打开 aistudio.google.com/apikey\n'
        '2. 点击「Create API Key」免费生成密钥（个人学习免费额度充裕）\n'
        '3. 粘贴到下方输入框并点「保存并测试连接」即可解锁！',
  ),
  openai(
    code: 'openai',
    label: 'OpenAI',
    badge: 'GPT 系列',
    protocol: AiProtocol.openaiCompatible,
    defaultBaseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
    recommendedModels: ['gpt-4o-mini', 'gpt-4o', 'gpt-4.1-mini', 'gpt-4.1'],
    keyHint: 'sk-...',
    keyGuideUrl: 'https://platform.openai.com/api-keys',
    keyGuideSteps:
        '1. 打开 platform.openai.com/api-keys 创建 API Key（或填兼容中转站 Key）\n'
        '2. 模型推荐选 gpt-4o-mini（速度快性价比高）或 gpt-4o\n'
        '3. 如用中转站，只需把下方 API 地址改为中转域名/v1 即可。',
  );

  final String code;
  final String label;
  final String badge;
  final AiProtocol protocol;
  final String defaultBaseUrl;
  final String defaultModel;
  final List<String> recommendedModels;
  final String keyHint;
  final String keyGuideUrl;
  final String keyGuideSteps;

  const AiProviderPreset({
    required this.code,
    required this.label,
    required this.badge,
    required this.protocol,
    required this.defaultBaseUrl,
    required this.defaultModel,
    required this.recommendedModels,
    required this.keyHint,
    required this.keyGuideUrl,
    required this.keyGuideSteps,
  });

  static AiProviderPreset fromCode(String? code) {
    return AiProviderPreset.values.firstWhere(
      (e) => e.code == code,
      orElse: () => AiProviderPreset.gemini,
    );
  }

  /// 兼容旧版本配置：根据协议、接口地址或模型名自动推断归属预设
  static AiProviderPreset infer({
    required AiProtocol protocol,
    required String baseUrl,
    required String model,
  }) {
    final lowerUrl = baseUrl.toLowerCase();
    final lowerModel = model.toLowerCase();
    if (lowerUrl.contains('deepseek') || lowerModel.contains('deepseek')) {
      return AiProviderPreset.deepseek;
    }
    if (protocol == AiProtocol.openaiCompatible ||
        lowerUrl.contains('openai') ||
        lowerModel.startsWith('gpt-') ||
        lowerModel.startsWith('o1') ||
        lowerModel.startsWith('o3') ||
        lowerModel.startsWith('o4')) {
      return AiProviderPreset.openai;
    }
    return AiProviderPreset.gemini;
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

/// AI 全局配置（支持 DeepSeek / Gemini / OpenAI 三大预设独立记忆 Key/模型/地址，一键秒切）
class AiConfig {
  static const String defaultGeminiBaseUrl =
      'https://generativelanguage.googleapis.com';
  static const String defaultGeminiModel = 'gemini-3.5-flash-lite';

  static const List<String> recommendedGeminiModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.5-flash',
    'gemini-3.5-pro',
    'gemini-2.5-flash',
  ];

  final AiProviderPreset provider;
  final AiProtocol protocol;
  final String apiKey;
  final String model;
  final String baseUrl;

  /// 各预设独立保存的 API Key、模型名称与 API 地址，切换预设时无损秒切不互相覆盖
  final Map<String, String> savedApiKeys;
  final Map<String, String> savedModels;
  final Map<String, String> savedBaseUrls;

  /// 是否允许将 API Key 随飞牛 WebDAV / Gist 云同步到其他设备（默认关闭保护隐私）
  final bool syncApiKeyWithCloud;

  /// 傻瓜式一键发给 Gemini 客户端时的默认玩法
  final GeminiBridgeMode defaultBridgeMode;

  /// AI 外教回复是否自动语音朗读
  final bool autoSpeakTutorReply;

  final int updatedAt;

  const AiConfig({
    this.provider = AiProviderPreset.gemini,
    this.protocol = AiProtocol.gemini,
    this.apiKey = '',
    this.model = defaultGeminiModel,
    this.baseUrl = defaultGeminiBaseUrl,
    this.savedApiKeys = const {},
    this.savedModels = const {},
    this.savedBaseUrls = const {},
    this.syncApiKeyWithCloud = false,
    this.defaultBridgeMode = GeminiBridgeMode.speaking,
    this.autoSpeakTutorReply = true,
    this.updatedAt = 0,
  });

  bool get isConfigured => apiKey.trim().isNotEmpty && model.trim().isNotEmpty;

  /// 查询指定预设是否已保存过有效 API Key
  bool hasKeyForProvider(AiProviderPreset target) {
    if (target == provider && apiKey.trim().isNotEmpty) return true;
    return (savedApiKeys[target.code] ?? '').trim().isNotEmpty;
  }

  /// 获取指定预设已记住的模型名（无记录时回退默认推荐模型）
  String modelForProvider(AiProviderPreset target) {
    if (target == provider && model.trim().isNotEmpty) return model.trim();
    final saved = (savedModels[target.code] ?? '').trim();
    return saved.isNotEmpty ? saved : target.defaultModel;
  }

  /// 获取指定预设已记住的接口地址（无记录时回退官方默认地址）
  String baseUrlForProvider(AiProviderPreset target) {
    if (target == provider && baseUrl.trim().isNotEmpty) return baseUrl.trim();
    final saved = (savedBaseUrls[target.code] ?? '').trim();
    return saved.isNotEmpty ? saved : target.defaultBaseUrl;
  }

  /// 获取指定预设已记住的 API Key
  String apiKeyForProvider(AiProviderPreset target) {
    if (target == provider) return apiKey.trim();
    return (savedApiKeys[target.code] ?? '').trim();
  }

  String get effectiveBaseUrl {
    final trimmed = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) return trimmed;
    return provider.defaultBaseUrl;
  }

  /// 一键切换到指定 AI 预设（先归档当前预设参数，再无缝载入目标预设的 Key/模型/地址）
  AiConfig switchProvider(
    AiProviderPreset target, {
    String? modelOverride,
  }) {
    final nextKeys = Map<String, String>.from(savedApiKeys);
    final nextModels = Map<String, String>.from(savedModels);
    final nextUrls = Map<String, String>.from(savedBaseUrls);

    // 归档当前正在编辑/使用的预设
    nextKeys[provider.code] = apiKey.trim();
    if (model.trim().isNotEmpty) {
      nextModels[provider.code] = model.trim();
    }
    if (baseUrl.trim().isNotEmpty) {
      nextUrls[provider.code] = baseUrl.trim();
    }

    final targetKey = (nextKeys[target.code] ?? '').trim();
    final targetModel = (modelOverride ?? nextModels[target.code] ?? '').trim();
    final targetUrl = (nextUrls[target.code] ?? '').trim();

    final resolvedModel =
        targetModel.isNotEmpty ? targetModel : target.defaultModel;
    final resolvedUrl =
        targetUrl.isNotEmpty ? targetUrl : target.defaultBaseUrl;
    nextModels[target.code] = resolvedModel;
    nextUrls[target.code] = resolvedUrl;

    return copyWith(
      provider: target,
      protocol: target.protocol,
      apiKey: targetKey,
      model: resolvedModel,
      baseUrl: resolvedUrl,
      savedApiKeys: nextKeys,
      savedModels: nextModels,
      savedBaseUrls: nextUrls,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// 在当前预设下快速切换模型名称
  AiConfig selectModel(String newModel) {
    final trimmed = newModel.trim();
    if (trimmed.isEmpty) return this;
    final nextModels = Map<String, String>.from(savedModels)
      ..[provider.code] = trimmed;
    return copyWith(
      model: trimmed,
      savedModels: nextModels,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  AiConfig copyWith({
    AiProviderPreset? provider,
    AiProtocol? protocol,
    String? apiKey,
    String? model,
    String? baseUrl,
    Map<String, String>? savedApiKeys,
    Map<String, String>? savedModels,
    Map<String, String>? savedBaseUrls,
    bool? syncApiKeyWithCloud,
    GeminiBridgeMode? defaultBridgeMode,
    bool? autoSpeakTutorReply,
    int? updatedAt,
  }) {
    return AiConfig(
      provider: provider ?? this.provider,
      protocol: protocol ?? this.protocol,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
      savedApiKeys: savedApiKeys ?? this.savedApiKeys,
      savedModels: savedModels ?? this.savedModels,
      savedBaseUrls: savedBaseUrls ?? this.savedBaseUrls,
      syncApiKeyWithCloud: syncApiKeyWithCloud ?? this.syncApiKeyWithCloud,
      defaultBridgeMode: defaultBridgeMode ?? this.defaultBridgeMode,
      autoSpeakTutorReply: autoSpeakTutorReply ?? this.autoSpeakTutorReply,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson({bool includeApiKey = true}) {
    return {
      'provider': provider.code,
      'protocol': protocol.code,
      'apiKey': includeApiKey ? apiKey : '',
      'model': model,
      'baseUrl': baseUrl,
      'savedApiKeys': includeApiKey ? savedApiKeys : const <String, String>{},
      'savedModels': savedModels,
      'savedBaseUrls': savedBaseUrls,
      'syncApiKeyWithCloud': syncApiKeyWithCloud,
      'defaultBridgeMode': defaultBridgeMode.code,
      'autoSpeakTutorReply': autoSpeakTutorReply,
      'updatedAt': updatedAt,
    };
  }

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    final protocol = AiProtocol.fromCode(json['protocol'] as String?);
    final rawBaseUrl = (json['baseUrl'] as String?) ?? defaultGeminiBaseUrl;
    final rawModel = (json['model'] as String?)?.trim().isNotEmpty == true
        ? (json['model'] as String).trim()
        : defaultGeminiModel;
    final provider = json['provider'] is String
        ? AiProviderPreset.fromCode(json['provider'] as String)
        : AiProviderPreset.infer(
            protocol: protocol,
            baseUrl: rawBaseUrl,
            model: rawModel,
          );

    Map<String, String> readMap(dynamic raw) {
      if (raw is! Map) return const {};
      return raw.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
    }

    final savedKeys = Map<String, String>.from(readMap(json['savedApiKeys']));
    final savedModels = Map<String, String>.from(readMap(json['savedModels']));
    final savedUrls = Map<String, String>.from(readMap(json['savedBaseUrls']));
    final apiKey = (json['apiKey'] as String?) ?? '';
    if (apiKey.trim().isNotEmpty) {
      savedKeys.putIfAbsent(provider.code, () => apiKey.trim());
    }
    if (rawModel.isNotEmpty) {
      savedModels.putIfAbsent(provider.code, () => rawModel);
    }
    if (rawBaseUrl.trim().isNotEmpty) {
      savedUrls.putIfAbsent(provider.code, () => rawBaseUrl.trim());
    }

    return AiConfig(
      provider: provider,
      protocol: protocol,
      apiKey: apiKey,
      model: rawModel,
      baseUrl: rawBaseUrl,
      savedApiKeys: savedKeys,
      savedModels: savedModels,
      savedBaseUrls: savedUrls,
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
