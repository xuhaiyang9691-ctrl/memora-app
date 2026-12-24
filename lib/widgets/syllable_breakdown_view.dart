import 'package:flutter/material.dart';

import '../models/phonics_segment.dart';
import '../models/vocab_card.dart';
import '../services/ipa_audio_service.dart';
import '../services/phonics_splitter.dart';
import '../state/app_scope.dart';

/// 彩色音节积木 + 可逐个点击发声的 IPA 音标点读视图
class SyllableBreakdownView extends StatefulWidget {
  final VocabCard card;
  final bool isEnglish;

  /// 是否在底部展示「逐音拼读」快捷按钮
  final bool showSpellOutButton;

  const SyllableBreakdownView({
    super.key,
    required this.card,
    required this.isEnglish,
    this.showSpellOutButton = true,
  });

  @override
  State<SyllableBreakdownView> createState() => _SyllableBreakdownViewState();
}

class _SyllableBreakdownViewState extends State<SyllableBreakdownView> {
  static const List<Color> _palette = [
    Color(0xFF4F46E5), // 靛蓝
    Color(0xFF059669), // 青翠
    Color(0xFFD97706), // 琥珀
    Color(0xFFDB2777), // 玫紫
    Color(0xFF0284C7), // 晴蓝
  ];

  /// 当前高亮中的音节索引（-1 表示无）
  int _activeSegmentIndex = -1;

  /// 当前高亮中的音标全局键（"$segIdx:$tokIdx"）
  String? _activeTokenKey;

  bool _isSpellingOut = false;

  @override
  void didUpdateWidget(covariant SyllableBreakdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card.id != widget.card.id) {
      _activeSegmentIndex = -1;
      _activeTokenKey = null;
      _isSpellingOut = false;
    }
  }

  /// 点击下方单个音标胶囊：完全独立，仅播放该国际音标的标准真人单音（不触发上方拆分块）
  Future<void> _onTapSingleSymbol(
    int segIdx,
    int tokIdx,
    IpaSymbolToken token,
  ) async {
    if (!token.isPlayable) return;
    final store = AppScope.read(context);
    final key = '$segIdx:$tokIdx';
    setState(() {
      _isSpellingOut = false;
      _activeSegmentIndex = -1; // 与上方彩色拆分块彻底独立，只高亮下方当前音标
      _activeTokenKey = key;
    });

    await store.ipaAudio.playSymbol(token);

    Future.delayed(const Duration(milliseconds: 520), () {
      if (mounted && _activeTokenKey == key && !_isSpellingOut) {
        setState(() {
          _activeTokenKey = null;
        });
      }
    });
  }

  static const Set<String> _ipaVowels = {
    'eɪ', 'aɪ', 'ɔɪ', 'aʊ', 'əʊ', 'oʊ', 'ɪə', 'eə', 'ɛə', 'ʊə',
    'iː', 'ɑː', 'ɔː', 'uː', 'ɜː', 'ɝ', 'ɚ',
    'ɪ', 'i', 'e', 'ɛ', 'æ', 'ɒ', 'ɑ', 'ɔ', 'o', 'a', 'ʊ', 'u', 'ʌ', 'ə', 'ɜ',
  };

  /// 纯辅音首尾块（如 l / br / ph / ch / str / gg / ble）或单音素元音块（如 e / y / ea / oi）
  /// 直接播放对应 IPA 离线真人自然拼读音，避免英文 TTS 误读成字母名称（如把 ph 念成 pee-aitch）
  bool _shouldUseIpaAudioForSegment(List<IpaSymbolToken> segTokens) {
    final playable = segTokens.where((t) => t.isPlayable).toList();
    if (playable.isEmpty) return false;
    if (playable.length == 1) return true;
    return !playable.any((t) => _ipaVowels.contains(t.display));
  }

  /// 点击上方彩色拆分块：完全独立，直接读出该拆分块本身（不串播下方单音标高亮）
  Future<void> _onTapSegment(
    int segIdx,
    PhonicsSegment seg,
    List<IpaSymbolToken> segTokens,
  ) async {
    final store = AppScope.read(context);
    if (!widget.isEnglish) {
      await store.speakCardWord(widget.card);
      return;
    }

    await store.stopSpeaking();
    setState(() {
      _isSpellingOut = false;
      _activeSegmentIndex = segIdx; // 只高亮上方当前拆分块，与下方音标互不干扰
      _activeTokenKey = null;
    });

    if (_shouldUseIpaAudioForSegment(segTokens)) {
      await store.ipaAudio.playTokenSequence(
        segTokens,
        gap: const Duration(milliseconds: 25),
      );
    } else {
      await store.speakSyllable(seg.letters, widget.card);
    }

    Future.delayed(const Duration(milliseconds: 520), () {
      if (mounted && _activeSegmentIndex == segIdx && !_isSpellingOut) {
        setState(() {
          _activeSegmentIndex = -1;
        });
      }
    });
  }

  /// 逐段合读 → 整词连读：上方依次朗读每个拆分块，最后合读完整单词/词组
  Future<void> _toggleSpellOut(
    List<PhonicsSegment> segments,
    List<List<IpaSymbolToken>> segTokenLists,
  ) async {
    final store = AppScope.read(context);
    if (_isSpellingOut) {
      await store.stopSpeaking();
      if (mounted) {
        setState(() {
          _isSpellingOut = false;
          _activeSegmentIndex = -1;
          _activeTokenKey = null;
        });
      }
      return;
    }

    setState(() {
      _isSpellingOut = true;
      _activeTokenKey = null;
    });

    try {
      if (segments.length > 1) {
        for (int s = 0; s < segments.length; s++) {
          if (!mounted || !_isSpellingOut) return;
          setState(() {
            _activeSegmentIndex = s;
            _activeTokenKey = null;
          });
          final segTokens =
              s < segTokenLists.length ? segTokenLists[s] : const <IpaSymbolToken>[];
          if (_shouldUseIpaAudioForSegment(segTokens)) {
            await store.ipaAudio.playTokenSequence(
              segTokens,
              gap: const Duration(milliseconds: 25),
            );
          } else {
            await store.speakSyllable(
              segments[s].letters,
              widget.card,
              wait: true,
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
      }

      if (mounted && _isSpellingOut) {
        setState(() {
          _activeSegmentIndex = -1;
          _activeTokenKey = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 160));
        if (mounted && _isSpellingOut) {
          await store.speakCardWordSlowAndWait(widget.card);
        }
        await Future<void>.delayed(const Duration(milliseconds: 220));
        if (mounted && _isSpellingOut) {
          await store.speakCardWordAndWait(widget.card);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSpellingOut = false;
          _activeSegmentIndex = -1;
          _activeTokenKey = null;
        });
      }
    }
  }

  /// 构建单个彩色音节块 + 下方独立音标胶囊列
  Widget _buildSegmentColumn(
    BuildContext context,
    int segIdx,
    PhonicsSegment seg,
    List<IpaSymbolToken> tokens,
    int totalSegments,
  ) {
    final cs = Theme.of(context).colorScheme;
    final color = _palette[segIdx % _palette.length];
    final isSegActive = _activeSegmentIndex == segIdx;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 字母音节积木块
        Material(
          color: isSegActive
              ? color
              : color.withAlpha(seg.isPrimaryStress ? 36 : 20),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () => _onTapSegment(segIdx, seg, tokens),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSegActive
                      ? color
                      : color.withAlpha(seg.isPrimaryStress ? 200 : 85),
                  width: seg.isPrimaryStress || isSegActive ? 2.0 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (seg.isPrimaryStress) ...[
                    Icon(
                      Icons.bolt_rounded,
                      size: 14,
                      color: isSegActive ? Colors.white : color,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Text(
                    seg.letters,
                    style: TextStyle(
                      fontSize: totalSegments >= 5 ? 20 : 24,
                      fontWeight: seg.isPrimaryStress
                          ? FontWeight.w900
                          : FontWeight.w700,
                      color: isSegActive ? Colors.white : color,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 音节正下方的逐个可点击 IPA 音标胶囊
        if (tokens.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 3,
            runSpacing: 3,
            children: List.generate(tokens.length, (tokIdx) {
              final tok = tokens[tokIdx];
              final key = '$segIdx:$tokIdx';
              final isTokActive = _activeTokenKey == key;

              if (tok.isStressMark) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: Text(
                    tok.display,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                );
              }

              return GestureDetector(
                onTap: () => _onTapSingleSymbol(segIdx, tokIdx, tok),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isTokActive ? color : color.withAlpha(24),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isTokActive ? color : color.withAlpha(70),
                    ),
                  ),
                  child: Text(
                    tok.display,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isTokActive ? FontWeight.w800 : FontWeight.w600,
                      color: isTokActive ? Colors.white : cs.onSurface,
                    ),
                  ),
                ),
              );
            }),
          ),
        ] else if (seg.ipa.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            seg.ipa,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final segments = PhonicsSplitter.resolveForCard(
      widget.card,
      isEnglish: widget.isEnglish,
    );
    final segTokenLists = segments
        .map((s) => widget.isEnglish
            ? IpaAudioService.parseTokens(s.ipa)
            : const <IpaSymbolToken>[])
        .toList();
    final hasAnyPlayableIpa = segTokenLists.any(
      (list) => list.any((t) => t.isPlayable),
    );
    final cs = Theme.of(context).colorScheme;

    // 按 startsNewWord 将音节聚合成词组（单个单词只有 1 组；短语中每个词自成 1 组，词内紧排、词间留白）
    final wordGroups = <List<int>>[];
    for (int i = 0; i < segments.length; i++) {
      if (i == 0 || segments[i].startsNewWord) {
        wordGroups.add([i]);
      } else {
        wordGroups.last.add(i);
      }
    }
    final isMultiWordPhrase = wordGroups.length > 1;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 彩色音节积木 + 逐个可点击音标胶囊
        if (!isMultiWordPhrase)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 6,
            runSpacing: 12,
            children: List.generate(
              segments.length,
              (segIdx) => _buildSegmentColumn(
                context,
                segIdx,
                segments[segIdx],
                segTokenLists[segIdx],
                segments.length,
              ),
            ),
          )
        else
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 18,
            runSpacing: 14,
            children: wordGroups.map((group) {
              return Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.start,
                spacing: 5,
                runSpacing: 8,
                children: group
                    .map(
                      (segIdx) => _buildSegmentColumn(
                        context,
                        segIdx,
                        segments[segIdx],
                        segTokenLists[segIdx],
                        segments.length,
                      ),
                    )
                    .toList(),
              );
            }).toList(),
          ),

        if (widget.isEnglish && hasAnyPlayableIpa) ...[
          const SizedBox(height: 10),
          Text(
            '点上方彩色拆分块读该段 · 点下方音标听单音（互不干扰）',
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurfaceVariant,
            ),
          ),
          if (widget.showSpellOutButton) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _toggleSpellOut(segments, segTokenLists),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
              icon: Icon(
                _isSpellingOut
                    ? Icons.stop_circle_outlined
                    : Icons.graphic_eq_rounded,
                size: 18,
              ),
              label: Text(
                _isSpellingOut ? '停止连读' : '逐段合读 → 整词连读',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
