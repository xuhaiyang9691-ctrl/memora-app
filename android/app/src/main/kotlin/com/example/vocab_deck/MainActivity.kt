package com.example.vocab_deck

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.example.vocab_deck/gemini_bridge"
    private var methodChannel: MethodChannel? = null
    private var pendingSharedText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent, notifyFlutter = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, notifyFlutter = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedText" -> {
                    val text = pendingSharedText
                    pendingSharedText = null
                    result.success(text)
                }
                "openOfficialGeminiApp" -> {
                    result.success(launchOfficialGemini())
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun handleIncomingIntent(intent: Intent?, notifyFlutter: Boolean) {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
            if (!text.isNullOrEmpty()) {
                if (notifyFlutter && methodChannel != null) {
                    methodChannel?.invokeMethod("onSharedText", text)
                } else {
                    pendingSharedText = text
                }
            }
        }
    }

    private fun launchOfficialGemini(): Boolean {
        return try {
            // 优先直接唤起官方 Google Gemini 客户端
            val geminiLaunch = packageManager.getLaunchIntentForPackage("com.google.android.apps.bard")
            if (geminiLaunch != null) {
                geminiLaunch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(geminiLaunch)
                true
            } else {
                // 若未安装独立 Gemini App，自动打开浏览器前往 gemini.google.com
                val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://gemini.google.com/app"))
                webIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(webIntent)
                true
            }
        } catch (_: Exception) {
            false
        }
    }
}
