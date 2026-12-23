import 'package:flutter/widgets.dart';

import 'vocab_store.dart';

/// 轻量级 InheritedNotifier 容器，为子树提供响应式 VocabStore 访问
class AppScope extends InheritedNotifier<VocabStore> {
  const AppScope({
    super.key,
    required VocabStore store,
    required super.child,
  }) : super(notifier: store);

  /// 订阅并获取 VocabStore（状态变更时触发重建）
  static VocabStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, '未在 Widget 树中找到 AppScope');
    return scope!.notifier!;
  }

  /// 仅读取 VocabStore（不建立依赖订阅，适合在按钮回调中调用）
  static VocabStore read(BuildContext context) {
    final element =
        context.getElementForInheritedWidgetOfExactType<AppScope>();
    assert(element != null, '未在 Widget 树中找到 AppScope');
    return (element!.widget as AppScope).notifier!;
  }
}
