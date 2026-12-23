import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // 注册 Memora ⇄ 官方 Gemini 客户端一键唤起通道
    let bridgeChannel = FlutterMethodChannel(
      name: "com.example.vocab_deck/gemini_bridge",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    bridgeChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "getInitialSharedText":
        result(nil)
      case "openOfficialGeminiApp":
        DispatchQueue.main.async {
          let appUrl = URL(string: "googlegemini://")!
          let webUrl = URL(string: "https://gemini.google.com/app")!
          if UIApplication.shared.canOpenURL(appUrl) {
            UIApplication.shared.open(appUrl, options: [:]) { ok in
              result(ok)
            }
          } else {
            UIApplication.shared.open(webUrl, options: [:]) { ok in
              result(ok)
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
