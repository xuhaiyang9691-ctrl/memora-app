import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/main.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  testWidgets('VocabDeckApp V5.0 启动并验证四栏底栏、红底巩固实战营与学习页词库集成入口',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = VocabStore();
    await tester.runAsync(() => store.initialize());

    await tester.pumpWidget(VocabDeckApp(store: store));
    await tester.pumpAndSettle();

    // 验证底部导航栏精简为 4 栏（词库已整合到学习页）
    final navBar = find.byType(NavigationBar);
    expect(navBar, findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('学习')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('查词')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('翻译')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('AI外教')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('词库')), findsNothing);

    // 验证红底「巩固实战营」包含三大合并入口
    expect(find.text('Memora'), findsOneWidget);
    expect(find.text('巩固实战营'), findsOneWidget);
    expect(find.text('选词快测'), findsOneWidget);
    expect(find.text('拼写听写'), findsOneWidget);
    expect(find.text('错题监控'), findsOneWidget);

    // 滚动到学习页最下方，验证词库管理集成入口与日语零基础按钮
    await tester.scrollUntilVisible(
      find.text('全部词库'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('我的词库与管理中心'), findsOneWidget);
    expect(find.text('🌸 零基础'), findsOneWidget);

    // 点击「我的词库与管理中心」可进入完整词库管理页
    await tester.ensureVisible(find.text('我的词库与管理中心'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的词库与管理中心'));
    await tester.pumpAndSettle();
    expect(find.text('我的词库组'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 验证其他底栏页面正常切换
    await tester.tap(find.descendant(of: navBar, matching: find.text('查词')));
    await tester.pumpAndSettle();
    expect(find.text('全库查词'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('翻译')));
    await tester.pumpAndSettle();
    expect(find.text('Gemini精翻'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('AI外教')));
    await tester.pumpAndSettle();
    expect(find.text('AI 外教'), findsOneWidget);
    expect(find.text('DeepSeek'), findsOneWidget);
    expect(find.text('Gemini'), findsOneWidget);
    expect(find.text('OpenAI'), findsOneWidget);

    store.dispose();
  });
}
