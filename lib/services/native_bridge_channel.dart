import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 原生桥接通道：
/// 1. 傻瓜式一键唤起手机上的官方 Gemini 客户端（Android）；
/// 2. 接收从官方 Gemini 客户端通过系统「分享 → Memora」发回的文本，实现 1 秒吸词入库！
class NativeBridgeChannel {
  static const MethodChannel _channel =
      MethodChannel('com.example.vocab_deck/gemini_bridge');

  static void Function(String sharedText)? _onSharedText;

  /// 初始化监听从其他 App（如 Gemini 客户端）分享到 Memora 的文本
  static Future<void> initialize({
    required void Function(String sharedText) onSharedText,
  }) async {
    _onSharedText = onSharedText;
    if (kIsWeb) return;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText') {
        final text = (call.arguments as String?)?.trim() ?? '';
        if (text.isNotEmpty) {
          _onSharedText?.call(text);
        }
      }
    });

    // 冷启动场景：检查是否带着分享文本启动
    try {
      final initial =
          await _channel.invokeMethod<String>('getInitialSharedText');
      if (initial != null && initial.trim().isNotEmpty) {
        _onSharedText?.call(initial.trim());
      }
    } catch (_) {
      // 非 Android 平台或测试环境忽略
    }
  }

  /// 一键打开手机上的官方 Gemini 客户端（若未安装则自动用浏览器打开 gemini.google.com/app）
  /// 返回 true 表示已成功拉起，false 表示当前为 Web/桌面端（提示用户手动切换标签页粘贴）
  static Future<bool> openOfficialGeminiApp() async {
    if (kIsWeb) return false;
    try {
      final opened =
          await _channel.invokeMethod<bool>('openOfficialGeminiApp');
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }
}
