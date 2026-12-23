import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'ocr_stub.dart' as web_ocr;

/// 移动端（Android / iOS）端侧离线 OCR 识别实现（基于 Google ML Kit，支持拉丁/中文/日文完全离线识别）
Future<String> recognizeImageTextPlatform(
  XFile imageFile, {
  required String langCode,
}) async {
  // 桌面端（Windows/macOS/Linux）回退在线 OCR
  if (!Platform.isAndroid && !Platform.isIOS) {
    return web_ocr.recognizeImageTextPlatform(imageFile, langCode: langCode);
  }

  TextRecognitionScript script = TextRecognitionScript.latin;
  if (langCode.startsWith('zh')) {
    script = TextRecognitionScript.chinese;
  } else if (langCode.startsWith('ja')) {
    script = TextRecognitionScript.japanese;
  }

  final recognizer = TextRecognizer(script: script);
  try {
    final inputImage = InputImage.fromFilePath(imageFile.path);
    final recognized = await recognizer.processImage(inputImage);
    final text = recognized.text.trim();
    if (text.isEmpty) {
      throw const FormatException('未在照片中识别到文字，请靠近并对焦后重拍');
    }
    return text;
  } finally {
    await recognizer.close();
  }
}
