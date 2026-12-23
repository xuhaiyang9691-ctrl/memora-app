# 保留 Google ML Kit、Firebase ComponentRegistrar、VisionKit JNI 及语音识别插件全部反射类
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.components.** { *; }
-keep class com.google.android.libraries.vision.** { *; }
-dontwarn com.google.android.libraries.vision.**
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class com.csdcorp.speech_to_text.** { *; }
