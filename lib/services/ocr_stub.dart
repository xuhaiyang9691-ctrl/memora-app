import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// Web 端或桌面端 OCR 识别实现（利用开放 OCR 接口实现图片文字提取，并允许手动校对）
Future<String> recognizeImageTextPlatform(
  XFile imageFile, {
  required String langCode,
}) async {
  final bytes = await imageFile.readAsBytes();
  final base64Img = base64Encode(bytes);
  final ext = imageFile.name.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';

  String ocrLang = 'eng';
  if (langCode.startsWith('zh')) {
    ocrLang = 'chs';
  } else if (langCode.startsWith('ja')) {
    ocrLang = 'jpn';
  }

  final resp = await http
      .post(
        Uri.parse('https://api.ocr.space/parse/image'),
        body: {
          'apikey': 'helloworld',
          'base64Image': 'data:image/$ext;base64,$base64Img',
          'language': ocrLang,
          'isOverlayRequired': 'false',
          'OCREngine': '2',
        },
      )
      .timeout(const Duration(seconds: 20));

  if (resp.statusCode != 200) {
    throw FormatException('在线图片识别服务响应异常（HTTP ${resp.statusCode}）');
  }
  final decoded = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
  final results = decoded['ParsedResults'] as List<dynamic>?;
  if (results == null || results.isEmpty) {
    throw const FormatException('未能从图片中识别出清晰文字，请换一张更清晰的图片重试');
  }
  final text =
      (results.first as Map<String, dynamic>)['ParsedText']?.toString().trim() ??
          '';
  if (text.isEmpty) {
    throw const FormatException('图片中未检测到可读文字');
  }
  return text;
}
