import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import 'translation_service.dart';

/// Gemini 官方 API 与 OpenAI 兼容双协议 AI 服务
class GeminiService {
  final http.Client _client;

  GeminiService({http.Client? client}) : _client = client ?? http.Client();

  /// 一键检测 API 连通性，返回友好中文结果与响应耗时
  Future<String> testConnection(AiConfig config) async {
    _ensureConfig(config);
    final sw = Stopwatch()..start();
    final reply = await _completeText(
      config: config,
      systemPrompt: '你是一个简洁的连通性测试助手，只回复“OK”两个字母。',
      userPrompt: 'ping',
      temperature: 0.0,
      maxOutputTokens: 32,
    );
    sw.stop();
    final preview = reply.trim().isEmpty ? '已响应' : reply.trim();
    return '连接成功 (${sw.elapsedMilliseconds}ms) · 模型 ${config.model} · 回复：$preview';
  }

  /// 能力 1：背词 / 查词页一键「问 Gemini 助记」
  Future<AiWordInsight> explainWord({
    required AiConfig config,
    required String word,
    required String meaning,
    required DeckLanguage language,
  }) async {
    _ensureConfig(config);
    const systemPrompt = '''
你是顶级双语记忆教练。请严格返回纯 JSON 对象（不要输出 Markdown 代码块或多余解释），字段如下：
{
  "memoryTip": "用词根词缀、画面联想或故事法帮助 10 秒记住该词（简洁生动，60-120字中文）",
  "examples": [
    {"en": "真实生活场景地道例句1（目标语言）", "zh": "对应自然中文翻译"},
    {"en": "真实生活场景地道例句2（目标语言）", "zh": "对应自然中文翻译"}
  ],
  "nuanceAndPitfalls": "常见近义词辨析、固定搭配或中式表达避坑提醒（60-120字中文）"
}
''';
    final userPrompt =
        '目标语言：${language.label}\n词条：$word\n参考释义：${meaning.isEmpty ? "请补充准确释义" : meaning}';

    final raw = await _completeText(
      config: config,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      expectJson: true,
      temperature: 0.5,
      maxOutputTokens: 900,
    );
    final map = _decodeJsonObject(raw);
    final rawExamples = (map['examples'] as List<dynamic>?) ?? const [];
    final examples = <({String en, String zh})>[];
    for (final item in rawExamples) {
      if (item is Map<String, dynamic>) {
        final en = (item['en'] ?? item['text'] ?? '').toString().trim();
        final zh = (item['zh'] ?? item['translation'] ?? '').toString().trim();
        if (en.isNotEmpty) {
          examples.add((en: en, zh: zh));
        }
      }
    }

    return AiWordInsight(
      word: word,
      memoryTip: (map['memoryTip'] ?? '').toString().trim(),
      examples: examples,
      nuanceAndPitfalls: (map['nuanceAndPitfalls'] ?? '').toString().trim(),
    );
  }

  /// 能力 2：翻译页「Gemini 专家精翻 + 语法精讲 + 重点生词提取」
  Future<AiGrammarTranslation> translateWithGrammar({
    required AiConfig config,
    required String text,
    required TranslateLang from,
    required TranslateLang to,
  }) async {
    _ensureConfig(config);
    const systemPrompt = '''
你是专业双语翻译与语法私教。请严格返回纯 JSON 对象（不要 Markdown 代码块），字段如下：
{
  "translatedText": "信达雅的自然流畅译文",
  "grammarNotes": ["核心语法/句型/固定搭配精讲1（中文简洁说明）", "精讲2"],
  "nativeAlternatives": ["更地道的母语口语或书面替代表达1（附简短中文说明）", "替代表达2"],
  "keyVocab": [
    {
      "word": "重点单词或短语（外语）",
      "phonetic": "美式国际音标或日语假名（如 /rɪˈzɪliənt/）",
      "partOfSpeech": "词性（如 adj. / phrase）",
      "meaning": "简洁中文释义",
      "example": "简短例句",
      "exampleTranslation": "例句中文"
    }
  ]
}
''';
    final userPrompt =
        '请将以下内容从「${from.label}」精准翻译为「${to.label}」，并给出语法精讲与 2-4 个值得背诵的重点外语词条：\n$text';

    final raw = await _completeText(
      config: config,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      expectJson: true,
      temperature: 0.3,
      maxOutputTokens: 1200,
    );
    final map = _decodeJsonObject(raw);
    final notes = ((map['grammarNotes'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final alts = ((map['nativeAlternatives'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final vocab = ((map['keyVocab'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AiGeneratedCardItem.fromJson)
        .where((e) => e.word.isNotEmpty && e.meaning.isNotEmpty)
        .toList();

    final translated = (map['translatedText'] ?? '').toString().trim();
    if (translated.isEmpty) {
      throw const FormatException('Gemini 返回译文为空，请稍后重试');
    }

    return AiGrammarTranslation(
      translatedText: translated,
      grammarNotes: notes,
      nativeAlternatives: alts,
      keyVocab: vocab,
    );
  }

  /// 能力 3：独立「AI 外教」多轮情景对话 + 实时表达纠错 + 生词提取
  Future<AiTutorMessage> chatAsTutor({
    required AiConfig config,
    required AiTutorScenario scenario,
    required List<AiTutorMessage> history,
    required String userText,
    List<String> todayStudyWords = const [],
  }) async {
    _ensureConfig(config);
    final langHint = scenario == AiTutorScenario.japanese
        ? '日语（reply 中使用自然日语，可适度附带假名，translationZh 放准确中文翻译）'
        : (scenario == AiTutorScenario.free
            ? '根据用户提问灵活使用中英双语解答（若用户用英文练习则以自然英文回复）'
            : '自然地道的英语（reply 用英文对话推进，translationZh 放自然中文翻译）');
    final todayHint = todayStudyWords.isEmpty
        ? ''
        : '\n用户今日正在背诵的词汇参考：${todayStudyWords.take(12).join(", ")}。如果话题合适，可自然穿插其中 1-2 个词帮助巩固。';

    final systemPrompt = '''
你是 Memora 专属 AI 外教，当前情景：「${scenario.label}」（${scenario.description}）。
回复语言要求：$langHint。$todayHint
请严格返回纯 JSON 对象（不要输出 Markdown 代码块），字段如下：
{
  "reply": "外教的自然回复（简明生动，2-4 句话，末尾可抛一个引导问题鼓励用户继续开口）",
  "translationZh": "reply 的自然中文翻译（如果 reply 本身主要是中文则留空字符串）",
  "correctionTip": "如果用户的外语句子有语法错误或可以更地道，用简短中文给出优化建议；如果用户说得很好或只是中文提问，留空字符串",
  "vocabChips": [
    {
      "word": "本轮回复中 1-3 个值得背诵的高价值外语词或短语",
      "phonetic": "音标或假名",
      "partOfSpeech": "词性",
      "meaning": "简洁中文释义",
      "example": "地道短例句",
      "exampleTranslation": "例句中文"
    }
  ]
}
''';

    // 保留最近 12 轮历史上下文
    final recent = history.length > 12
        ? history.sublist(history.length - 12)
        : history;
    final turns = <({String role, String text})>[
      for (final m in recent)
        (role: m.isUser ? 'user' : 'model', text: m.text),
      (role: 'user', text: userText),
    ];

    final raw = await _completeConversation(
      config: config,
      systemPrompt: systemPrompt,
      turns: turns,
      expectJson: true,
      temperature: 0.7,
      maxOutputTokens: 1000,
    );

    Map<String, dynamic> map;
    try {
      map = _decodeJsonObject(raw);
    } catch (_) {
      // 容错：若模型返回纯文本，则直接作为外教回复展示
      return AiTutorMessage(
        id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        text: raw.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
    }

    final chips = ((map['vocabChips'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AiGeneratedCardItem.fromJson)
        .where((e) => e.word.isNotEmpty && e.meaning.isNotEmpty)
        .toList();

    final replyText = (map['reply'] ?? '').toString().trim();
    return AiTutorMessage(
      id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      text: replyText.isEmpty ? raw.trim() : replyText,
      translationZh: (map['translationZh'] ?? '').toString().trim(),
      correctionTip: (map['correctionTip'] ?? '').toString().trim(),
      vocabChips: chips,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// 能力 3B：日语专属「零基础 AI 助教」多轮对话（五十音纠音 / 200词造句 / 礼貌体情景对话 / 助词语法答疑）
  Future<AiTutorMessage> chatAsJapaneseAssistant({
    required AiConfig config,
    required String modeTitle,
    required String modeInstruction,
    required List<AiTutorMessage> history,
    required String userText,
    List<String> learningJaWords = const [],
  }) async {
    _ensureConfig(config);
    final wordsContext = learningJaWords.isEmpty
        ? ''
        : '\n用户近期正在学习的零基础日语 200 词参考：${learningJaWords.take(15).join("、")}。如果合适可自然融入 1~2 个帮助巩固。';

    final systemPrompt = '''
你是 Memora 专属「日语零基础 AI 助教」（帮助学习者从五十音零基础一路通关到 JLPT N5→N2）。
当前助教模式：【$modeTitle】— $modeInstruction。$wordsContext
教学风格要求：
1. 讲解通俗友好，面向零基础，避免晦涩术语；
2. 凡是出现日语句子或例词，务必使用自然的礼貌体（です / ます形），并在括号中附带平假名读音与罗马音（例如：ありがとう (arigatou)）；
3. 请严格返回纯 JSON 对象（不要输出 Markdown 代码块），字段如下：
{
  "reply": "助教的主要回复内容（若是对话练习请用自然简短日语 1-3 句；若是发音/语法答疑请用清晰中文穿插日语例句）",
  "translationZh": "若 reply 主体是日语，给出自然中文翻译；若 reply 本身已是中文答疑则留空字符串",
  "correctionTip": "针对用户的日语表达纠错、发音嘴型提醒或易混避坑小贴士（没有则留空字符串）",
  "vocabChips": [
    {
      "word": "本轮提到的 1-3 个高价值日语词（如 食べる）",
      "phonetic": "平假名 + 罗马音（如 たべる / taberu）",
      "partOfSpeech": "词性（如 一段动词 / な形容词）",
      "meaning": "简洁中文释义",
      "example": "简短礼貌体日语例句",
      "exampleTranslation": "例句中文翻译"
    }
  ]
}
''';

    final recent =
        history.length > 8 ? history.sublist(history.length - 8) : history;
    final turns = <({String role, String text})>[
      for (final m in recent)
        (role: m.isUser ? 'user' : 'model', text: m.text),
      (role: 'user', text: userText),
    ];

    final raw = await _completeConversation(
      config: config,
      systemPrompt: systemPrompt,
      turns: turns,
      expectJson: true,
      temperature: 0.65,
      maxOutputTokens: 1100,
    );

    Map<String, dynamic> map;
    try {
      map = _decodeJsonObject(raw);
    } catch (_) {
      return AiTutorMessage(
        id: 'ja_ai_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        text: raw.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
    }

    final chips = ((map['vocabChips'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AiGeneratedCardItem.fromJson)
        .where((e) => e.word.isNotEmpty && e.meaning.isNotEmpty)
        .take(3)
        .toList();

    final replyText = (map['reply'] ?? '').toString().trim();
    return AiTutorMessage(
      id: 'ja_ai_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      text: replyText.isEmpty ? raw.trim() : replyText,
      translationZh: (map['translationZh'] ?? '').toString().trim(),
      correctionTip: (map['correctionTip'] ?? '').toString().trim(),
      vocabChips: chips,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// 能力 4：AI 一键生成专属词库
  Future<List<AiGeneratedCardItem>> generateVocabDeck({
    required AiConfig config,
    required String topic,
    required DeckLanguage language,
    required int count,
    required String difficulty,
  }) async {
    _ensureConfig(config);
    final safeCount = count.clamp(5, 50);
    const systemPrompt = '''
你是专业语言教研专家。请根据用户给定的主题、语种、难度与数量，生成高质量可背诵的单词或常用短语列表。
严格返回纯 JSON 对象（不要输出 Markdown 代码块），格式如下：
{
  "items": [
    {
      "word": "单词或短语（不要重复）",
      "phonetic": "英语用美式国际音标如 /ˈsɪnərdʒi/，日语用平假名+罗马音",
      "partOfSpeech": "词性，如 n. / v. / adj. / phrase",
      "meaning": "精准简明的中文释义",
      "example": "贴合主题的自然例句",
      "exampleTranslation": "例句中文翻译",
      "note": "简短助记技巧或常见搭配"
    }
  ]
}
''';
    final userPrompt =
        '主题：$topic\n语种：${language.label}\n难度：$difficulty\n数量：请生成正好 $safeCount 条最实用、不重复的词汇或短语。';

    final raw = await _completeText(
      config: config,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      expectJson: true,
      temperature: 0.6,
      maxOutputTokens: 4096,
    );
    final map = _decodeJsonObject(raw);
    final rawItems = (map['items'] as List<dynamic>?) ?? const [];
    final seen = <String>{};
    final result = <AiGeneratedCardItem>[];
    for (final item in rawItems) {
      if (item is! Map<String, dynamic>) continue;
      final parsed = AiGeneratedCardItem.fromJson(item);
      if (parsed.word.isEmpty || parsed.meaning.isEmpty) continue;
      final key = parsed.word.toLowerCase();
      if (seen.add(key)) {
        result.add(parsed);
      }
    }
    if (result.isEmpty) {
      throw const FormatException('未能解析出有效词条，请更换主题描述重试');
    }
    return result;
  }

  /// 联动增强：用 Gemini 从任意剪贴板/官方客户端回复文本中精准提取生词卡片
  Future<List<AiGeneratedCardItem>> extractVocabFromText({
    required AiConfig config,
    required String rawText,
  }) async {
    _ensureConfig(config);
    const systemPrompt = '''
请从用户粘贴的学习对话、文章或词表中，提取所有值得背诵的外语单词、短语或表达（最多 30 条），补齐缺失的音标、词性、精准中文释义与简短例句。
严格返回纯 JSON 对象（不要输出 Markdown 代码块）：
{
  "items": [
    {
      "word": "单词或短语",
      "phonetic": "国际音标或日语假名",
      "partOfSpeech": "词性",
      "meaning": "简洁中文释义",
      "example": "地道短例句",
      "exampleTranslation": "例句中文翻译",
      "note": "简短用法提示"
    }
  ]
}
''';
    final truncated =
        rawText.length > 4000 ? rawText.substring(0, 4000) : rawText;
    final raw = await _completeText(
      config: config,
      systemPrompt: systemPrompt,
      userPrompt: truncated,
      expectJson: true,
      temperature: 0.2,
      maxOutputTokens: 3072,
    );
    final map = _decodeJsonObject(raw);
    final rawItems = (map['items'] as List<dynamic>?) ?? const [];
    final seen = <String>{};
    final out = <AiGeneratedCardItem>[];
    for (final item in rawItems) {
      if (item is! Map<String, dynamic>) continue;
      final parsed = AiGeneratedCardItem.fromJson(item);
      if (parsed.word.isEmpty || parsed.meaning.isEmpty) continue;
      if (seen.add(parsed.word.toLowerCase())) {
        out.add(parsed);
      }
    }
    return out;
  }

  void _ensureConfig(AiConfig config) {
    if (!config.isConfigured) {
      throw const FormatException('请先在「Gemini AI 设置」中填写 API Key');
    }
  }

  Future<String> _completeText({
    required AiConfig config,
    required String systemPrompt,
    required String userPrompt,
    bool expectJson = false,
    double temperature = 0.5,
    int maxOutputTokens = 1024,
  }) {
    return _completeConversation(
      config: config,
      systemPrompt: systemPrompt,
      turns: [(role: 'user', text: userPrompt)],
      expectJson: expectJson,
      temperature: temperature,
      maxOutputTokens: maxOutputTokens,
    );
  }

  Future<String> _completeConversation({
    required AiConfig config,
    required String systemPrompt,
    required List<({String role, String text})> turns,
    bool expectJson = false,
    double temperature = 0.5,
    int maxOutputTokens = 1024,
  }) async {
    if (config.protocol == AiProtocol.openaiCompatible) {
      return _callOpenAiCompatible(
        config: config,
        systemPrompt: systemPrompt,
        turns: turns,
        expectJson: expectJson,
        temperature: temperature,
        maxOutputTokens: maxOutputTokens,
      );
    }
    return _callGeminiOfficial(
      config: config,
      systemPrompt: systemPrompt,
      turns: turns,
      expectJson: expectJson,
      temperature: temperature,
      maxOutputTokens: maxOutputTokens,
    );
  }

  Future<String> _callGeminiOfficial({
    required AiConfig config,
    required String systemPrompt,
    required List<({String role, String text})> turns,
    required bool expectJson,
    required double temperature,
    required int maxOutputTokens,
  }) async {
    final base = config.effectiveBaseUrl;
    final model = config.model.trim();
    final uri = Uri.parse(
      '$base/v1beta/models/$model:generateContent?key=${Uri.encodeQueryComponent(config.apiKey.trim())}',
    );

    final generationConfig = <String, dynamic>{
      'temperature': temperature,
      'maxOutputTokens': maxOutputTokens,
    };
    if (expectJson) {
      generationConfig['responseMimeType'] = 'application/json';
    }

    final payload = <String, dynamic>{
      'systemInstruction': {
        'parts': [
          {'text': systemPrompt},
        ],
      },
      'contents': turns
          .map(
            (t) => {
              'role': t.role == 'model' ? 'model' : 'user',
              'parts': [
                {'text': t.text},
              ],
            },
          )
          .toList(),
      'generationConfig': generationConfig,
    };

    final resp = await _client
        .post(
          uri,
          headers: const {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 45));

    final bodyText = utf8.decode(resp.bodyBytes);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw FormatException(_extractErrorMessage(resp.statusCode, bodyText));
    }

    final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
    final candidates = (decoded['candidates'] as List<dynamic>?) ?? const [];
    if (candidates.isEmpty) {
      throw const FormatException('Gemini 未返回候选结果，请调整输入或重试');
    }
    final content =
        (candidates.first as Map<String, dynamic>)['content'] as Map<String, dynamic>?;
    final parts = (content?['parts'] as List<dynamic>?) ?? const [];
    final buf = StringBuffer();
    for (final p in parts) {
      if (p is Map<String, dynamic> && p['text'] != null) {
        buf.write(p['text'].toString());
      }
    }
    final text = buf.toString().trim();
    if (text.isEmpty) {
      throw const FormatException('Gemini 返回内容为空');
    }
    return text;
  }

  Future<String> _callOpenAiCompatible({
    required AiConfig config,
    required String systemPrompt,
    required List<({String role, String text})> turns,
    required bool expectJson,
    required double temperature,
    required int maxOutputTokens,
  }) async {
    final base = config.effectiveBaseUrl;
    final endpoint = base.endsWith('/chat/completions')
        ? base
        : '$base/chat/completions';
    final uri = Uri.parse(endpoint);

    final messages = <Map<String, String>>[
      {'role': 'system', 'content': systemPrompt},
      for (final t in turns)
        {
          'role': t.role == 'model' ? 'assistant' : 'user',
          'content': t.text,
        },
    ];

    final payload = <String, dynamic>{
      'model': config.model.trim(),
      'messages': messages,
      'temperature': temperature,
      'max_tokens': maxOutputTokens,
    };
    if (expectJson) {
      payload['response_format'] = {'type': 'json_object'};
    }

    final resp = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'Authorization': 'Bearer ${config.apiKey.trim()}',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 45));

    final bodyText = utf8.decode(resp.bodyBytes);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw FormatException(_extractErrorMessage(resp.statusCode, bodyText));
    }

    final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
    final choices = (decoded['choices'] as List<dynamic>?) ?? const [];
    if (choices.isEmpty) {
      throw const FormatException('AI 接口未返回内容');
    }
    final msg =
        (choices.first as Map<String, dynamic>)['message'] as Map<String, dynamic>?;
    final text = (msg?['content'] ?? '').toString().trim();
    if (text.isEmpty) {
      throw const FormatException('AI 返回内容为空');
    }
    return text;
  }

  static String _extractErrorMessage(int statusCode, String bodyText) {
    try {
      final decoded = jsonDecode(bodyText);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic> && err['message'] != null) {
          return 'HTTP $statusCode：${err['message']}';
        }
        if (err != null) return 'HTTP $statusCode：$err';
      }
    } catch (_) {}
    if (statusCode == 401 || statusCode == 403) {
      return 'API Key 无效或权限不足 (HTTP $statusCode)，请检查配置';
    }
    if (statusCode == 429) {
      return '请求过于频繁或已达免费额度上限 (HTTP 429)，请稍后再试';
    }
    return 'AI 服务请求失败 (HTTP $statusCode)，请确认代理已开启且地址正确';
  }

  /// 健壮提取并解析 JSON 对象（自动去除 ```json 代码块包裹）
  static Map<String, dynamic> _decodeJsonObject(String raw) {
    var cleaned = raw.trim();
    cleaned = cleaned.replaceAll(RegExp(r'^```(?:json)?\s*', multiLine: true), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s*```$', multiLine: true), '');
    cleaned = cleaned.trim();

    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace >= 0 && lastBrace > firstBrace) {
      cleaned = cleaned.substring(firstBrace, lastBrace + 1);
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw const FormatException('AI 返回格式不是有效 JSON 对象');
  }
}
