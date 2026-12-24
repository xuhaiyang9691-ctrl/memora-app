import '../models/phonics_segment.dart';
import '../models/vocab_card.dart';

/// 跨语种音节与音标对齐拆分引擎（优先读取离线预计算高质量分段，并对用户自建/词组/日语卡片提供实时切分）
class PhonicsSplitter {
  static final List<String> _ipaVowels = [
    'eɪ', 'aɪ', 'ɔɪ', 'aʊ', 'əʊ', 'oʊ', 'ɪə', 'eə', 'ɛə', 'ʊə',
    'iː', 'ɑː', 'ɔː', 'uː', 'ɜː', 'ɝ', 'ɚ',
    'ɪ', 'e', 'æ', 'ɒ', 'ʊ', 'ʌ', 'ə', 'i', 'u', 'o', 'a', 'ɑ', 'ɔ', 'ɛ', 'ɜ',
  ]..sort((a, b) => b.length.compareTo(a.length));

  static final List<String> _ipaConsonants = [
    'tʃ', 'dʒ', 'tr', 'dr', 'ts', 'dz',
    'p', 'b', 't', 'd', 'k', 'g', 'ɡ', 'f', 'v', 'θ', 'ð',
    's', 'z', 'ʃ', 'ʒ', 'm', 'n', 'ŋ', 'l', 'r', 'j', 'w', 'h',
  ]..sort((a, b) => b.length.compareTo(a.length));

  static const Set<String> _validIpaOnsets = {
    'pr', 'br', 'tr', 'dr', 'kr', 'gr', 'ɡr', 'fr', 'θr',
    'pl', 'bl', 'kl', 'gl', 'ɡl', 'fl', 'sl',
    'sp', 'st', 'sk', 'sm', 'sn', 'sw',
    'kw', 'tw', 'dw', 'pj', 'bj', 'kj', 'fj', 'mj', 'nj', 'hj',
  };

  static const Set<String> _validLetterOnsets = {
    'bl', 'br', 'ch', 'cl', 'cr', 'dr', 'fl', 'fr', 'gh', 'gl', 'gr',
    'ph', 'pl', 'pr', 'sc', 'sh', 'sk', 'sl', 'sm', 'sn', 'sp', 'st',
    'sw', 'th', 'tr', 'tw', 'wh', 'wr', 'qu',
  };

  static const List<String> _commonSuffixes = [
    'ation', 'ition', 'ution', 'sion', 'tion', 'cious', 'tious',
    'ible', 'able', 'ment', 'ness', 'less', 'ful', 'ing', 'ous',
    'ive', 'ity', 'ize', 'ise', 'ist', 'ism', 'ary', 'ory', 'age',
    'ure', 'ble', 'ple', 'tle', 'dle', 'gle', 'kle',
  ];

  /// 为任意单词卡片获取音节-音标分段列表
  static List<PhonicsSegment> resolveForCard(
    VocabCard card, {
    required bool isEnglish,
  }) {
    if (card.segments.isNotEmpty) {
      if (isEnglish && card.word.trim().contains(' ')) {
        return _refinePhraseSegmentsIfNeeded(card.word, card.phonetic, card.segments);
      }
      return card.segments;
    }
    if (isEnglish) {
      return splitEnglishWord(card.word, card.phonetic);
    }
    // 日语：若含假名注音（如 "しゅうかん · shuukan"），提供清爽的假名分拍提示
    return _splitNonEnglishFallback(card);
  }

  /// 兼容老版本按整词存储的短语 segments：自动细化为与单词一致的「逐词逐音节」拆分
  static List<PhonicsSegment> _refinePhraseSegmentsIfNeeded(
    String rawWord,
    String rawIpa,
    List<PhonicsSegment> stored,
  ) {
    final hasWordMarkers = stored.any((s) => s.startsNewWord);
    final hasUnsplitMultiSyllable = stored.any(
      (s) =>
          s.letters.contains(' ') ||
          splitIpaIntoSyllables(s.ipa).length > 1,
    );
    if (hasWordMarkers && !hasUnsplitMultiSyllable) {
      return stored;
    }

    // 如果老数据每个 segment 就是一个完整单词（不含新词标记），保留每词原有音标并逐词做音节拆分
    if (!hasWordMarkers && stored.length > 1 && stored.every((s) => !s.letters.contains(' '))) {
      final refined = <PhonicsSegment>[];
      for (int i = 0; i < stored.length; i++) {
        final wSegs = _splitSingleEnglishWord(stored[i].letters, stored[i].ipa);
        for (int j = 0; j < wSegs.length; j++) {
          final s = wSegs[j];
          refined.add(
            PhonicsSegment(
              letters: s.letters,
              ipa: s.ipa,
              stressLevel: s.stressLevel,
              startsNewWord: i > 0 && j == 0,
            ),
          );
        }
      }
      return refined;
    }

    return splitEnglishWord(rawWord, rawIpa);
  }

  /// 对任意英语单词或短语进行音节切分与 IPA 逐段对齐
  /// 短语中的每个单词都严格按照单词标准进行音节与音标拆分，并通过 startsNewWord 标记词间边界
  static List<PhonicsSegment> splitEnglishWord(String word, String rawIpa) {
    final trimmedWord = word.trim();
    if (trimmedWord.isEmpty) return const [];

    // 英语短语（含多个空格分隔的词）：先按词对齐 IPA，再对其中每个词按单词标准拆分音节
    if (trimmedWord.contains(' ')) {
      final words = trimmedWord.split(RegExp(r'\s+'));
      final cleanIpa = rawIpa
          .trim()
          .split(';')
          .first
          .replaceAll('/', '')
          .replaceAll('[', '')
          .replaceAll(']', '')
          .trim();
      final ipaWords =
          cleanIpa.isEmpty ? const <String>[] : cleanIpa.split(RegExp(r'\s+'));

      final segments = <PhonicsSegment>[];
      for (int i = 0; i < words.length; i++) {
        final w = words[i];
        final ip = i < ipaWords.length ? ipaWords[i] : '';
        final wordSegs = _splitSingleEnglishWord(w, ip);
        for (int j = 0; j < wordSegs.length; j++) {
          final s = wordSegs[j];
          segments.add(
            PhonicsSegment(
              letters: s.letters,
              ipa: s.ipa,
              stressLevel: s.stressLevel,
              startsNewWord: i > 0 && j == 0,
            ),
          );
        }
      }
      return segments;
    }

    return _splitSingleEnglishWord(trimmedWord, rawIpa);
  }

  /// 对单个英语词按音标元音核与自然拼读规则进行音节切分
  static List<PhonicsSegment> _splitSingleEnglishWord(
    String trimmedWord,
    String rawIpa,
  ) {
    if (trimmedWord.isEmpty) return const [];

    final ipaSyllables = splitIpaIntoSyllables(rawIpa);
    if (ipaSyllables.isEmpty) {
      final target = trimmedWord.length <= 4
          ? 1
          : (trimmedWord.length / 3).round().clamp(1, 4);
      final letters = splitLetters(trimmedWord, target);
      return letters.map((l) => PhonicsSegment(letters: l)).toList();
    }

    final letterParts = splitLetters(trimmedWord, ipaSyllables.length);
    final alignedIpa = List<({String ipa, int stress})>.from(ipaSyllables);
    while (alignedIpa.length > letterParts.length && alignedIpa.length > 1) {
      final last = alignedIpa.removeLast();
      final prev = alignedIpa.removeLast();
      final stress = prev.stress == 1 || last.stress == 1
          ? 1
          : (prev.stress == 2 || last.stress == 2 ? 2 : 0);
      alignedIpa.add((ipa: prev.ipa + last.ipa, stress: stress));
    }

    final result = <PhonicsSegment>[];
    for (int i = 0; i < letterParts.length; i++) {
      final ip = i < alignedIpa.length ? alignedIpa[i] : (ipa: '', stress: 0);
      result.add(
        PhonicsSegment(
          letters: letterParts[i],
          ipa: ip.ipa,
          stressLevel: ip.stress,
        ),
      );
    }
    return result;
  }

  /// 将音节列表还原为原始单词或短语文本（短语自动在 startsNewWord 处补回空格）
  static String reconstructText(List<PhonicsSegment> segments) {
    final buf = StringBuffer();
    for (int i = 0; i < segments.length; i++) {
      if (i > 0 && segments[i].startsNewWord) {
        buf.write(' ');
      }
      buf.write(segments[i].letters);
    }
    return buf.toString();
  }

  /// 将 IPA 音标按元音核和重音切分为音节列表
  static List<({String ipa, int stress})> splitIpaIntoSyllables(String rawIpa) {
    if (rawIpa.trim().isEmpty) return const [];
    final s = rawIpa
        .trim()
        .split(';')
        .first
        .replaceAll('/', '')
        .replaceAll('[', '')
        .replaceAll(']', '')
        .replaceAll("'", 'ˈ')
        .replaceAll(',', 'ˌ')
        .replaceAll(':', 'ː')
        .replaceAll(RegExp(r'\([^)]*\)'), '')
        .trim();

    final tokens = <({String text, bool isVowel, int stress})>[];
    int i = 0;
    int pendingStress = 0;
    while (i < s.length) {
      final ch = s[i];
      if (ch == 'ˈ') {
        pendingStress = 1;
        i += 1;
        continue;
      }
      if (ch == 'ˌ') {
        pendingStress = 2;
        i += 1;
        continue;
      }
      if (ch == ' ' || ch == '.' || ch == '·' || ch == '-') {
        i += 1;
        continue;
      }

      String? matched;
      bool isVowel = false;
      for (final v in _ipaVowels) {
        if (s.startsWith(v, i)) {
          matched = v;
          isVowel = true;
          break;
        }
      }
      if (matched == null) {
        for (final c in _ipaConsonants) {
          if (s.startsWith(c, i)) {
            matched = c;
            isVowel = false;
            break;
          }
        }
      }
      if (matched == null) {
        i += 1;
        continue;
      }

      tokens.add((text: matched, isVowel: isVowel, stress: pendingStress));
      pendingStress = 0;
      i += matched.length;
    }

    if (tokens.isEmpty) return const [];

    // 找出所有元音核，并识别词尾成节辅音（如 ʃn / bl / tl / pl / dl / kl / gl）
    final nuclei = <int>[];
    for (int idx = 0; idx < tokens.length; idx++) {
      if (tokens[idx].isVowel) {
        nuclei.add(idx);
      }
    }
    if (tokens.length >= 2 && nuclei.isNotEmpty) {
      final last = tokens.last.text;
      final prev = tokens[tokens.length - 2].text;
      final lastIsSyllabicTail = (last == 'l' &&
              const {'b', 'p', 't', 'd', 'k', 'g', 'ɡ', 'f', 'v', 's', 'z'}
                  .contains(prev)) ||
          (last == 'n' && const {'ʃ', 'ʒ', 't', 'd', 's', 'z'}.contains(prev));
      if (lastIsSyllabicTail && nuclei.last < tokens.length - 2) {
        nuclei.add(tokens.length - 1);
      }
    }

    if (nuclei.isEmpty) {
      return [(ipa: tokens.map((e) => e.text).join(), stress: 0)];
    }

    final boundaries = <int>[0];
    for (int k = 0; k < nuclei.length - 1; k++) {
      final v1 = nuclei[k];
      final v2 = nuclei[k + 1];

      int? stressCut;
      for (int idx = v1 + 1; idx <= v2; idx++) {
        if (tokens[idx].stress != 0) {
          stressCut = idx;
          break;
        }
      }
      if (stressCut != null) {
        boundaries.add(stressCut);
        continue;
      }

      final consCount = v2 - v1 - 1;
      if (consCount <= 0) {
        boundaries.add(v2);
      } else if (consCount == 1) {
        boundaries.add(tokens[v1 + 1].text == 'ŋ' ? v2 : v1 + 1);
      } else {
        final pair = tokens[v2 - 2].text + tokens[v2 - 1].text;
        boundaries.add(_validIpaOnsets.contains(pair) ? v2 - 2 : v2 - 1);
      }
    }
    boundaries.add(tokens.length);

    final result = <({String ipa, int stress})>[];
    for (int b = 0; b < boundaries.length - 1; b++) {
      final chunk = tokens.sublist(boundaries[b], boundaries[b + 1]);
      if (chunk.isEmpty) continue;
      int stress = 0;
      for (final t in chunk) {
        if (t.stress == 1) {
          stress = 1;
          break;
        } else if (t.stress == 2 && stress == 0) {
          stress = 2;
        }
      }
      final prefix = stress == 1 ? 'ˈ' : (stress == 2 ? 'ˌ' : '');
      result.add((ipa: '$prefix${chunk.map((e) => e.text).join()}', stress: stress));
    }
    return result;
  }

  /// 按自然拼读规则把英语单词字母切分成目标块数（保证拼接 100% 还原原单词）
  static List<String> splitLetters(String word, int targetCount) {
    if (targetCount <= 1 || word.length <= 3) return [word];

    final low = word.toLowerCase();
    bool isVowel(String ch) => 'aeiouy'.contains(ch);

    final clusters = <({int start, int end})>[];
    int i = 0;
    while (i < low.length) {
      if (isVowel(low[i])) {
        final s = i;
        while (i < low.length && isVowel(low[i])) {
          i += 1;
        }
        clusters.add((start: s, end: i));
      } else {
        i += 1;
      }
    }

    // 去除词尾静音 e（非 -le 结尾）
    if (clusters.length > 1 &&
        clusters.last.start == low.length - 1 &&
        low.endsWith('e')) {
      final isConsonantLe = low.length >= 3 &&
          low[low.length - 2] == 'l' &&
          !isVowel(low[low.length - 3]);
      if (!isConsonantLe) {
        clusters.removeLast();
      }
    }

    final cuts = <int>[];
    for (int k = 0; k < clusters.length - 1; k++) {
      final end1 = clusters[k].end;
      final start2 = clusters[k + 1].start;
      final gap = start2 - end1;
      if (gap <= 0) {
        cuts.add(start2);
      } else if (gap == 1) {
        cuts.add(end1);
      } else if (gap == 2) {
        final pair = low.substring(end1, start2);
        cuts.add(_validLetterOnsets.contains(pair) ? end1 : end1 + 1);
      } else {
        final pair = low.substring(start2 - 2, start2);
        cuts.add(_validLetterOnsets.contains(pair) ? start2 - 2 : start2 - 1);
      }
    }

    for (final suf in _commonSuffixes) {
      if (low.endsWith(suf) && low.length > suf.length + 1) {
        final sufIdx = low.length - suf.length;
        bool adjusted = false;
        for (int idx = 0; idx < cuts.length; idx++) {
          if ((cuts[idx] - sufIdx).abs() <= 1) {
            cuts[idx] = sufIdx;
            adjusted = true;
            break;
          }
        }
        if (!adjusted && cuts.length + 1 < targetCount) {
          cuts.add(sufIdx);
        }
        break;
      }
    }

    final cleanCuts = cuts.where((c) => c >= 1 && c < word.length).toSet().toList()
      ..sort();

    final parts = <String>[];
    int prev = 0;
    for (final c in cleanCuts) {
      parts.add(word.substring(prev, c));
      prev = c;
    }
    parts.add(word.substring(prev));

    while (parts.length > targetCount && parts.length > 1) {
      int bestIdx = 0;
      int bestLen = 999;
      for (int idx = 0; idx < parts.length - 1; idx++) {
        final combined = parts[idx].length + parts[idx + 1].length;
        if (combined < bestLen) {
          bestLen = combined;
          bestIdx = idx;
        }
      }
      parts.replaceRange(
        bestIdx,
        bestIdx + 2,
        [parts[bestIdx] + parts[bestIdx + 1]],
      );
    }

    while (parts.length < targetCount) {
      int longestIdx = 0;
      for (int idx = 1; idx < parts.length; idx++) {
        if (parts[idx].length > parts[longestIdx].length) {
          longestIdx = idx;
        }
      }
      final seg = parts[longestIdx];
      if (seg.length < 4) break;
      final mid = seg.length ~/ 2;
      parts.replaceRange(
        longestIdx,
        longestIdx + 1,
        [seg.substring(0, mid), seg.substring(mid)],
      );
    }

    return parts;
  }

  /// 日语等非英语卡片：将假名读音按拍/词块简洁展示
  static List<PhonicsSegment> _splitNonEnglishFallback(VocabCard card) {
    final kanaPart = card.phonetic.contains('·')
        ? card.phonetic.split('·').first.trim()
        : card.phonetic.trim();
    if (kanaPart.isEmpty || card.word.length <= 1) {
      return [PhonicsSegment(letters: card.word, ipa: kanaPart)];
    }
    // 若为日语词，将长假名按 2-3 拍分组便于跟读记忆
    if (RegExp(r'[\u3040-\u30ff]').hasMatch(kanaPart) && kanaPart.length >= 3) {
      final groups = <PhonicsSegment>[];
      int i = 0;
      while (i < kanaPart.length) {
        int end = (i + 2).clamp(0, kanaPart.length);
        // 不把拗音/促音/长音符号（ゃゅょっー）切到下一段开头
        while (end < kanaPart.length &&
            'ゃゅょャュョっッーぁぃぅぇぉァィゥェォんン'.contains(kanaPart[end])) {
          end += 1;
        }
        groups.add(PhonicsSegment(letters: kanaPart.substring(i, end)));
        i = end;
      }
      return groups;
    }
    return [PhonicsSegment(letters: card.word, ipa: kanaPart)];
  }
}
