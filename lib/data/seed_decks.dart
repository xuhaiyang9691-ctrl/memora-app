import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../services/word_pool_service.dart';

/// 学习模块默认内置词库：仅保留 Gemini 定制的「CEFR A1（零基础生存）」1,000 词每日自动更新词库
/// （查词、翻译与 AI 外教模块的离线大词库保持完整不动）
class SeedData {
  static const String cefrA1DeckId = 'deck_cefr_a1';
  static const String cefrA1DeckName = 'CEFR A1（零基础生存）';

  static List<VocabDeck> buildDecks({int dailyBatchSize = 20}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      VocabDeck(
        id: cefrA1DeckId,
        name: cefrA1DeckName,
        description:
            'Gemini 定制 1,000 个零基础生存核心词（含 AI 助记、辨析用法与真实场景例句），每日自动更新',
        language: DeckLanguage.english,
        category: DeckCategory.core,
        colorValue: 0xFF4F46E5,
        iconKey: 'auto_awesome',
        isBuiltIn: true,
        createdAt: now,
        poolAssetPath: WordPoolService.cefrA1Asset,
        poolTotalCount: 1000,
        dailyAutoUpdate: true,
        dailyBatchSize: dailyBatchSize.clamp(1, 200),
      ),
    ];
  }

  /// 所有学习词条均由离线词池按每日更新批次释放，不再预塞旧默认词库卡片
  static List<VocabCard> buildCards() => const [];
}
