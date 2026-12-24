/// 单个音节分段模型（字母块 + 对应 IPA 音标片段 + 重音等级）
class PhonicsSegment {
  /// 该音节对应的字母拼写块（如 "stain" 或日语假名分拍）
  final String letters;

  /// 该音节对应的 IPA 音标片段（如 "ˈsteɪn"）
  final String ipa;

  /// 重音等级：0 = 非重读，1 = 主重音（ˈ），2 = 次重音（ˌ）
  final int stressLevel;

  /// 在短语中该音节是否开启了一个新单词（用于在界面上展示词间空隙及听写空格对齐）
  final bool startsNewWord;

  const PhonicsSegment({
    required this.letters,
    this.ipa = '',
    this.stressLevel = 0,
    this.startsNewWord = false,
  });

  bool get isPrimaryStress => stressLevel == 1;
  bool get isSecondaryStress => stressLevel == 2;

  /// 序列化为紧凑数组：[letters, ipa, stressLevel]（短语新词首音节追加第 4 项 1）
  List<dynamic> toCompactList() => startsNewWord
      ? [letters, ipa, stressLevel, 1]
      : [letters, ipa, stressLevel];

  factory PhonicsSegment.fromCompactList(List<dynamic> list) {
    return PhonicsSegment(
      letters: list.isNotEmpty ? list[0].toString() : '',
      ipa: list.length > 1 ? list[1].toString() : '',
      stressLevel: list.length > 2 ? (list[2] as num?)?.toInt() ?? 0 : 0,
      startsNewWord: list.length > 3 &&
          (list[3] == true || (list[3] is num && (list[3] as num) != 0)),
    );
  }
}

/// 单个可点击发声的原子 IPA 音标符号
class IpaSymbolToken {
  /// 展示文本（如 "eɪ"、"ʃ"、"ˈ"）
  final String display;

  /// 对应的离线音频文件名（如 "ei.mp3"），为 null 表示重音符号等非发声标记
  final String? assetFileName;

  /// 是否为重音标记（ˈ / ˌ）
  final bool isStressMark;

  const IpaSymbolToken({
    required this.display,
    this.assetFileName,
    this.isStressMark = false,
  });

  bool get isPlayable => assetFileName != null;
}
