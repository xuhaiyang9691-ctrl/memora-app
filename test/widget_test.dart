import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/main.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  testWidgets('VocabDeckApp V4.0 启动并验证五标签底栏（学习/查词/翻译/AI外教/词库）、联动入口与统计页',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = VocabStore();
    await tester.runAsync(() => store.initialize());

    await tester.pumpWidget(VocabDeckApp(store: store));
    await tester.pumpAndSettle();

    // 学习页专注每日学习，3 个每日计划卡片各自内置「一键发给 Gemini 练」与「一键吸入新词」
    expect(find.text('Memora'), findsOneWidget);
    expect(find.text('我的词库组'), findsNothing);
    expect(find.text('一键发给 Gemini 练'), findsAtLeastNWidgets(1));
    expect(find.text('一键吸入新词'), findsAtLeastNWidgets(1));
    await tester.scrollUntilVisible(
      find.text('日语常用核心词汇'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('日语常用核心词汇'), findsOneWidget);
    expect(find.text('🌸 零基础'), findsOneWidget);

    // 验证底部导航栏 5 个入口全部就位（AI外教成为独立一级 Tab）
    final navBar = find.byType(NavigationBar);
    expect(navBar, findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('学习')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('查词')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('翻译')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('AI外教')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('词库')), findsOneWidget);

    // 切换到「AI外教」页
    await tester.tap(find.descendant(of: navBar, matching: find.text('AI外教')));
    await tester.pumpAndSettle();
    expect(find.text('Gemini AI 外教'), findsOneWidget);

    // 切换到「词库」页：验证「我的词库组」「AI生成」「吸词」与常见英语词组均已就位
    await tester.tap(find.descendant(of: navBar, matching: find.text('词库')));
    await tester.pumpAndSettle();
    expect(find.text('我的词库组'), findsOneWidget);
    expect(find.text('AI生成'), findsOneWidget);
    expect(find.text('吸词'), findsOneWidget);
    expect(find.text('英语高频核心词汇'), findsOneWidget);

    // 切换到「查词」与「翻译」页确认无渲染异常
    await tester.tap(find.descendant(of: navBar, matching: find.text('查词')));
    await tester.pumpAndSettle();
    expect(find.text('全库查词'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('翻译')));
    await tester.pumpAndSettle();
    expect(find.text('Gemini精翻'), findsOneWidget);

    // 切回「学习」页，点击右上角「学习统计与全局设置」图标验证可进入统计与 Gemini 设置
    await tester.tap(find.descendant(of: navBar, matching: find.text('学习')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('学习统计与全局设置'));
    await tester.pumpAndSettle();
    expect(find.text('学习统计与设置'), findsOneWidget);

    store.dispose();
  });
}
