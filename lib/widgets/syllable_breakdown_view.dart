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

  /// 点击单个音标胶囊：离线播放该国际音标的标准真人单音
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
      _activeSegmentIndex = segIdx;
      _activeTokenKey = key;
    });

    await store.ipaAudio.playSymbol(token);

    Future.delayed(const Duration(milliseconds: 520), () {
      if (mounted && _activeTokenKey == key && !_isSpellingOut) {
        setState(() {
          _activeTokenKey = null;
          _activeSegmentIndex = -1;
        });
      }
    });
  }

  /// 点击整个音节积木：依次连播该音节内的所有音标真人发音
  Future<void> _onTapSegment(
    int segIdx,
    List<IpaSymbolToken> segTokens,
  ) async {
    final store = AppScope.read(context);
    if (!widget.isEnglish) {
      await store.speakCardWord(widget.card);
      return;
    }
    final playable = segTokens.where((t) => t.isPlayable).toList();
    if (playable.isEmpty) {
      await store.speakCardWord(widget.card);
      return;
    }

    setState(() {
      _isSpellingOut = false;
      _activeSegmentIndex = segIdx;
      _activeTokenKey = null;
    });

    await store.ipaAudio.playTokenSequence(
      segTokens,
      gap: const Duration(milliseconds: 60),
      onHighlightIndex: (tokIdx) {
        if (!mounted) return;
        setState(() {
          if (tokIdx < 0) {
            _activeTokenKey = null;
            _activeSegmentIndex = -1;
          } else {
            _activeSegmentIndex = segIdx;
            _activeTokenKey = '$segIdx:$tokIdx';
          }
        });
      },
    );
  }

  /// 逐音拼读：从头到尾依次高亮播放每个音标真人单音，最后慢速连读完整单词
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

    // 展平全词音标序列并保留 (segIdx, tokIdx) 映射
    final flatTokens = <IpaSymbolToken>[];
    final flatMap = <({int segIdx, int tokIdx})>[];
    for (int s = 0; s < segTokenLists.length; s++) {
      for (int t = 0; t < segTokenLists[s].length; t++) {
        flatTokens.add(segTokenLists[s][t]);
        flatMap.add((segIdx: s, tokIdx: t));
      }
    }

    if (flatTokens.every((t) => !t.isPlayable)) {
      await store.speakCardWordSlow(widget.card);
      return;
    }

    setState(() => _isSpellingOut = true);

    final finished = await store.ipaAudio.playTokenSequence(
      flatTokens,
      gap: const Duration(milliseconds: 70),
      onHighlightIndex: (flatIdx) {
        if (!mounted) return;
        setState(() {
          if (flatIdx < 0 || flatIdx >= flatMap.length) {
            _activeSegmentIndex = -1;
            _activeTokenKey = null;
          } else {
            final loc = flatMap[flatIdx];
            _activeSegmentIndex = loc.segIdx;
            _activeTokenKey = '${loc.segIdx}:${loc.tokIdx}';
          }
        });
      },
    );

    if (finished && mounted && _isSpellingOut) {
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (mounted && _isSpellingOut) {
        await store.speakCardWordSlow(widget.card);
      }
    }

    if (mounted) {
      setState(() {
        _isSpellingOut = false;
        _activeSegmentIndex = -1;
        _activeTokenKey = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final segments = PhonicsSplitter.resolveForCard(
      widget.card,
      isEnglish: widget.isEnglish,
    );
    final segTokenLists = segments
        .map((s) => widget.isEnglish ? IpaAudioService.parseTokens(s.ipa) : const <IpaSymbolToken>[])
        .toList();
    final hasAnyPlayableIpa = segTokenLists.any(
      (list) => list.any((t) => t.isPlayable),
    );
    final cs = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 彩色音节积木 + 逐个可点击音标胶囊
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: 6,
          runSpacing: 12,
          children: List.generate(segments.length, (segIdx) {
            final seg = segments[segIdx];
            final tokens = segTokenLists[segIdx];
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
                    onTap: () => _onTapSegment(segIdx, tokens),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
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
                              fontSize: segments.length >= 5 ? 20 : 24,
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
                            color: isTokActive
                                ? color
                                : color.withAlpha(24),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isTokActive
                                  ? color
                                  : color.withAlpha(70),
                            ),
                          ),
                          child: Text(
                            tok.display,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isTokActive
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isTokActive
                                  ? Colors.white
                                  : cs.onSurface,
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
          }),
        ),

        if (widget.isEnglish && hasAnyPlayableIpa) ...[
          const SizedBox(height: 10),
          Text(
            '点击单个音标听标准单音 · 点击色块连读本音节',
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
                _isSpellingOut ? '停止逐音拼读' : '逐音标拼读 + 慢速连读',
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
