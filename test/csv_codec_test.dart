import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_deck/models/vocab_card.dart';
import 'package:vocab_deck/services/import_export_service.dart';
import 'package:vocab_deck/utils/csv_codec.dart';

void main() {
  group('CsvCodec & ImportExportService 导入导出测试', () {
    test('支持包含逗号、引号与中文的 CSV 往返编解码', () {
      final rows = [
        ['word', 'meaning', 'example'],
        ['hello, world', '你好，"世界"', 'Say "hello, world"\nright now!'],
      ];

      final encoded = CsvCodec.encode(rows, includeBom: true);
      final decoded = CsvCodec.decode(encoded);

      expect(decoded.length, 2);
      expect(decoded[1][0], 'hello, world');
      expect(decoded[1][1], '你好，"世界"');
      expect(decoded[1][2], 'Say "hello, world"\nright now!');
    });

    test('能正确解析导出的 CSV 并还原单词卡片字段', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final cards = [
        VocabCard(
          id: 'c1',
          deckId: 'd1',
          word: 'pragmatic',
          phonetic: '/præɡˈmætɪk/',
          partOfSpeech: 'adj.',
          meaning: '务实的；讲究实效的',
          example: 'We need a pragmatic approach, not theory.',
          exampleTranslation: '我们需要务实的方法，而不是空谈理论。',
          note: '高频词',
          tags: const ['高频', '思维'],
          nextReviewAt: now,
          createdAt: now,
        ),
      ];

      final csvText = ImportExportService.exportCardsToCsv(cards);
      final payload = ImportExportService.parseText(
        csvText,
        targetDeckId: 'd1',
      );

      expect(payload.cards.length, 1);
      final parsed = payload.cards.first;
      expect(parsed.word, 'pragmatic');
      expect(parsed.phonetic, '/præɡˈmætɪk/');
      expect(parsed.meaning, '务实的；讲究实效的');
      expect(parsed.tags, ['高频', '思维']);
    });

    test('支持中文表头或无表头两列 CSV 快速导入', () {
      const simpleCsv = 'serendipity,机缘巧合\nresilient,有韧性的';
      final payload = ImportExportService.parseText(
        simpleCsv,
        targetDeckId: 'custom_deck',
      );

      expect(payload.cards.length, 2);
      expect(payload.cards[0].word, 'serendipity');
      expect(payload.cards[1].meaning, '有韧性的');
    });
  });
}
