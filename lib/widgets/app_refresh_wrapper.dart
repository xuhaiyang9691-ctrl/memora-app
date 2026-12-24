import 'package:flutter/material.dart';

import '../state/app_scope.dart';

/// 通用下拉刷新触发器：自动执行多设备云同步（若已配置）+ 跨日词池更新检查 + 界面状态刷新，无需关后台重启
Future<void> triggerAppPullRefresh(
  BuildContext context, {
  Future<void> Function()? onAfterRefresh,
}) async {
  final store = AppScope.read(context);
  final msg = await store.refreshAll();
  if (onAfterRefresh != null) {
    await onAfterRefresh();
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 2),
        ),
      );
  }
}
