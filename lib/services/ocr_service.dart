import 'package:image_picker/image_picker.dart';

import 'ocr_stub.dart' if (dart.library.io) 'ocr_native.dart' as impl;

/// 跨平台拍照/选图 OCR 服务（Android/iOS 端侧 ML Kit 离线识别，Chrome Web 端在线识别）
class OcrService {
  final ImagePicker _picker = ImagePicker();

  /// 拍照或从相册选图并提取文字
  Future<({XFile file, String text})?> pickAndRecognize({
    required ImageSource source,
    required String langCode,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return null;

    final text = await impl.recognizeImageTextPlatform(
      picked,
      langCode: langCode,
    );
    return (file: picked, text: text);
  }
}
