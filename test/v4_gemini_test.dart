import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/data/japanese_beginner_data.dart';
import 'package:vocab_deck/models/ai_config.dart';
import 'package:vocab_deck/models/vocab_card.dart';
import 'package:vocab_deck/services/cloud_sync_service.dart';
import 'package:vocab_deck/services/gemini_bridge_service.dart';
import 'package:vocab_deck/services/gemini_service.dart';
import 'package:vocab_deck/services/sm2_service.dart';
import 'package:vocab_deck/services/translation_service.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testConfig = AiConfig(
    protocol: AiProtocol.gemini,
    apiKey: 'AIzaTestKey123456',
    model: 'gemini-2.5-flash',
  );

  http.Response geminiJsonReply(Map<String, dynamic> innerJson) {
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': jsonEncode(innerJson)},
                ],
              },
            },
          ],
        }),
      ),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  group('V4.0.0 内置 Gemini AI 与客户端一键联动测试', () {
    test('GeminiService 四大核心能力（助记、精翻语法、AI外教、AI生成词库）解析完整', () async {
      final mockClient = MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final sys =
            (((body['systemInstruction'] as Map)['parts'] as List).first as Map)['text']
                .toString();

        if (sys.contains('记忆教练')) {
          return geminiJsonReply({
            'memoryTip': '词根 re-(回) + sil-(跳)，跌倒还能弹回来就是有韧性。',
            'examples': [
              {
                'en': 'She stayed resilient despite the setbacks.',
                'zh': '尽管遭遇挫折，她依然保持韧性。',
              }
            ],
            'nuanceAndPitfalls': 'resilient 强调恢复弹性，tough 更偏向强硬耐扛。',
          });
        }
        if (sys.contains('翻译与语法私教')) {
          return geminiJsonReply({
            'translatedText': '养成可持续的学习习惯比临时抱佛脚重要得多。',
            'grammarNotes': ['动名词短语 Building... 作主语，谓语动词用单数 matters'],
            'nativeAlternatives': ['Consistency beats cramming every time.（更地道的口语说法）'],
            'keyVocab': [
              {
                'word': 'sustainable',
                'phonetic': '/səˈsteɪnəbl/',
                'partOfSpeech': 'adj.',
                'meaning': '可持续的',
              }
            ],
          });
        }
        if (sys.contains('AI 外教')) {
          return geminiJsonReply({
            'reply': 'Great job! How do you stay resilient when work gets tough?',
            'translationZh': '说得太棒了！工作很辛苦时你是怎么保持韧性的？',
            'correctionTip': '建议把 very tired 换成 exhausted 更地道。',
            'vocabChips': [
              {
                'word': 'exhausted',
                'phonetic': '/ɪɡˈzɔːstɪd/',
                'partOfSpeech': 'adj.',
                'meaning': '筋疲力尽的',
              }
            ],
          });
        }
        if (sys.contains('语言教研专家')) {
          return geminiJsonReply({
            'items': [
              {
                'word': 'deliverable',
                'phonetic': '/dɪˈlɪvərəbl/',
                'partOfSpeech': 'n.',
                'meaning': '项目可交付成果',
                'example': 'Let us align on the Q3 deliverables.',
                'exampleTranslation': '让我们对齐一下第三季度的交付成果。',
              },
              {
                'word': 'follow up',
                'phonetic': '/ˈfɑːloʊ ʌp/',
                'partOfSpeech': 'phrase',
                'meaning': '跟进，后续联系',
                'example': 'I will follow up with the client tomorrow.',
                'exampleTranslation': '我明天会跟进这位客户。',
              },
            ],
          });
        }
        return geminiJsonReply({'ok': true});
      });

      final gemini = GeminiService(client: mockClient);

      final insight = await gemini.explainWord(
        config: testConfig,
        word: 'resilient',
        meaning: '有韧性的',
        language: DeckLanguage.english,
      );
      expect(insight.memoryTip, contains('词根'));
      expect(insight.examples.length, 1);
      expect(insight.toCompactNote(), contains('AI助记'));

      final trans = await gemini.translateWithGrammar(
        config: testConfig,
        text: 'Building a sustainable habit matters.',
        from: TranslateLang.en,
        to: TranslateLang.zh,
      );
      expect(trans.translatedText, contains('可持续'));
      expect(trans.grammarNotes, isNotEmpty);
      expect(trans.nativeAlternatives, isNotEmpty);
      expect(trans.keyVocab.first.word, 'sustainable');

      final reply = await gemini.chatAsTutor(
        config: testConfig,
        scenario: AiTutorScenario.daily,
        history: const [],
        userText: 'I am very tired today.',
        todayStudyWords: const ['resilient'],
      );
      expect(reply.text, contains('resilient'));
      expect(reply.correctionTip, contains('exhausted'));
      expect(reply.vocabChips.first.word, 'exhausted');

      final deckItems = await gemini.generateVocabDeck(
        config: testConfig,
        topic: '外企职场高频',
        language: DeckLanguage.english,
        count: 10,
        difficulty: '进阶实用',
      );
      expect(deckItems.length, 2);
      expect(deckItems.first.word, 'deliverable');
    });

    test('傻瓜式一键导出（今日已学/薄弱词/7天档案）与一键离线吸词入库闭环', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 模拟今日复习 2 个词，其中 1 个点了忘记（薄弱词）
      final enCards = store.cardsInDeck('deck_en_core').take(2).toList();
      await store.submitSm2Review(enCards[0].id, ReviewQuality.good);
      await store.submitSm2Review(enCards[1].id, ReviewQuality.again);

      // 1. 一键采集今日词汇包并生成口语实战 Prompt（含按词库精准限定日语词库）
      final bundle = GeminiBridgeService.collectTodayBundle(store);
      expect(bundle.isUsingFallbackDue, isFalse);
      expect(bundle.studiedToday.length, 2);
      expect(bundle.weakCards.any((c) => c.id == enCards[1].id), isTrue);

      final prompt = GeminiBridgeService.buildTodayExportPrompt(
        bundle: bundle,
        mode: GeminiBridgeMode.speaking,
      );
      expect(prompt, contains(enCards[0].word));
      expect(prompt, contains('【重点薄弱】'));

      final jaDeck = store.deckById('deck_ja_n5n4')!;
      final jaBundle = GeminiBridgeService.collectTodayBundle(
        store,
        deckId: jaDeck.id,
      );
      expect(jaBundle.totalCount, 20);
      final jaPrompt = GeminiBridgeService.buildTodayExportPrompt(
        bundle: jaBundle,
        mode: GeminiBridgeMode.speaking,
        deck: jaDeck,
      );
      expect(jaPrompt, contains('《日语常用核心词汇》'));
      expect(jaPrompt, contains('日语外教'));

      // 2. 生成近 7 天 Markdown 档案（给 Gem 知识库用）
      final md = GeminiBridgeService.buildRecent7DaysMarkdown(store);
      expect(md, contains('# Memora 学习进度档案'));
      expect(md, contains(enCards[1].word));

      // 3. 傻瓜式离线吸词：粘贴官方 Gemini 客户端回复（Markdown 列表），自动匹配本地词池补音标并一键入库
      const geminiClientReply = '''
今天聊得太棒了！为你整理几个刚用到的地道词汇：
- **resilient** — 有韧性的，能迅速恢复的
- **come up with** — 想出，提出（主意或方案）
- **serendipity** /ˌserənˈdɪpəti/ — 意外发现珍奇事物的运气
''';
      final extracted = await GeminiBridgeService.parseVocabOffline(
        geminiClientReply,
        store.wordPool,
      );
      expect(extracted.length, 3);
      // resilient 自动从本地 6000 词池补齐了音标
      expect(
        extracted
            .firstWhere((e) => e.word.toLowerCase() == 'resilient')
            .phonetic
            .isNotEmpty,
        isTrue,
      );

      // 一键收入默认「Gemini 联动生词本」（自动建库 + 自动音节拆分）
      final imported = await store.importAiCards(items: extracted);
      expect(imported.addedCount, 3);
      expect(imported.deck.name, GeminiBridgeService.defaultInboxDeckName);
      final savedCard = store
          .cardsInDeck(imported.deck.id)
          .firstWhere((c) => c.word.toLowerCase() == 'resilient');
      expect(savedCard.segments, isNotEmpty);

      // 一键把 AI 助记写入卡片笔记
      await store.appendNoteToCard(savedCard.id, '【AI助记】re+sil 弹回来');
      final refreshed = store.cards.firstWhere((c) => c.id == savedCard.id);
      expect(refreshed.note, contains('【AI助记】'));
    });

    test('AI 配置三大预设（DeepSeek/Gemini/OpenAI）独立记忆密钥与模型，且云同步隐私保护生效', () {
      expect(AiProviderPreset.values.length, 3);
      expect(
        AiProviderPreset.values.map((e) => e.label).toList(),
        ['DeepSeek', 'Gemini', 'OpenAI'],
      );

      // 配置 Gemini Key 后一键切到 DeepSeek 再切到 OpenAI，再切回 Gemini，各自 Key 与模型独立保留
      var cfg = const AiConfig(
        provider: AiProviderPreset.gemini,
        apiKey: 'AIza-gem-key',
        model: 'gemini-2.5-pro',
        syncApiKeyWithCloud: false,
        updatedAt: 1000,
      );
      cfg = cfg.switchProvider(AiProviderPreset.deepseek).copyWith(
            apiKey: 'sk-deepseek-key',
          );
      expect(cfg.protocol, AiProtocol.openaiCompatible);
      expect(cfg.baseUrl, 'https://api.deepseek.com/v1');
      expect(cfg.model, 'deepseek-chat');

      cfg = cfg.selectModel('deepseek-reasoner');
      expect(cfg.model, 'deepseek-reasoner');

      cfg = cfg.switchProvider(AiProviderPreset.openai).copyWith(
            apiKey: 'sk-openai-key',
          );
      expect(cfg.baseUrl, 'https://api.openai.com/v1');
      expect(cfg.model, 'gpt-4o-mini');

      // 切回 Gemini：自动恢复之前保存的 Gemini Key 和 gemini-2.5-pro
      cfg = cfg.switchProvider(AiProviderPreset.gemini);
      expect(cfg.apiKey, 'AIza-gem-key');
      expect(cfg.model, 'gemini-2.5-pro');
      expect(cfg.hasKeyForProvider(AiProviderPreset.deepseek), isTrue);
      expect(cfg.hasKeyForProvider(AiProviderPreset.openai), isTrue);

      final snap = SyncSnapshot(
        exportedAt: 1000,
        decks: const [],
        cards: const [],
        stats: const {},
        aiConfig: cfg,
      );
      final json = snap.toJson();
      final decoded = SyncSnapshot.fromJson(json);
      expect(decoded.aiConfig?.apiKey, isEmpty);
      expect(decoded.aiConfig?.savedApiKeys, isEmpty);
      expect(decoded.aiConfig?.model, 'gemini-2.5-pro');
    });

    test('日语零基础入门道场数据完整（46清音/25浊半浊音/33拗音/50生存句）且打卡可持久化', () async {
      expect(JapaneseBeginnerData.seionList.length, 46);
      expect(JapaneseBeginnerData.dakuonList.length, 25);
      expect(JapaneseBeginnerData.yoonList.length, 33);
      expect(JapaneseBeginnerData.pronunciationRules.length, 3);
      expect(JapaneseBeginnerData.coreParticles.length, 6);
      expect(JapaneseBeginnerData.survivalPhrases.length, 50);

      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();
      await store.toggleMasteredKana('あ');
      await store.toggleMasteredKana('の');
      expect(store.masteredKana.contains('あ'), isTrue);
      expect(store.masteredKana.contains('の'), isTrue);
      await store.toggleMasteredKana('あ');
      expect(store.masteredKana.contains('あ'), isFalse);
    });
  });
}
