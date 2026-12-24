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

  /// 点击整个音节积木：先快速拼出本音节单音标，再清晰合读本音节（彻底实现“先拆后合”）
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

    setState(() {
      _isSpellingOut = false;
      _activeSegmentIndex = segIdx;
      _activeTokenKey = null;
    });

    final playable = segTokens.where((t) => t.isPlayable).toList();
    if (playable.isNotEmpty) {
      final ok = await store.ipaAudio.playTokenSequence(
        segTokens,
        gap: const Duration(milliseconds: 35),
        onHighlightIndex: (tokIdx) {
          if (!mounted) return;
          setState(() {
            if (tokIdx < 0) {
              _activeTokenKey = null;
            } else {
              _activeSegmentIndex = segIdx;
              _activeTokenKey = '$segIdx:$tokIdx';
            }
          });
        },
      );
      if (!ok || !mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }

    if (!mounted) return;
    setState(() {
      _activeSegmentIndex = segIdx;
      _activeTokenKey = null;
    });
    // 核心修复：拼完单音标后立即把本段音节合起来读！
    await store.speakSyllable(seg.letters, widget.card);

    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted && _activeSegmentIndex == segIdx && !_isSpellingOut) {
        setState(() {
          _activeSegmentIndex = -1;
          _activeTokenKey = null;
        });
      }
    });
  }

  /// 逐段拼读 → 整词合读：每段先拆音再合读该音节，最后慢速+原速完整合读整词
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

    setState(() => _isSpellingOut = true);

    try {
      for (int s = 0; s < segments.length; s++) {
        if (!mounted || !_isSpellingOut) return;
        final seg = segments[s];
        final tokens = segTokenLists[s];
        final hasPlayable = tokens.any((t) => t.isPlayable);

        setState(() {
          _activeSegmentIndex = s;
          _activeTokenKey = null;
        });

        // 1. 拆读本音节内单个音标
        if (hasPlayable) {
          final ok = await store.ipaAudio.playTokenSequence(
            tokens,
            gap: const Duration(milliseconds: 40),
            onHighlightIndex: (tokIdx) {
              if (!mounted || !_isSpellingOut) return;
              setState(() {
                _activeSegmentIndex = s;
                _activeTokenKey = tokIdx < 0 ? null : '$s:$tokIdx';
              });
            },
          );
          if (!ok || !mounted || !_isSpellingOut) return;
          await Future<void>.delayed(const Duration(milliseconds: 70));
        }

        // 2. 合读当前这一段音节（多音节或词组时每段合读一次）
        if (segments.length > 1 && mounted && _isSpellingOut) {
          setState(() {
            _activeSegmentIndex = s;
            _activeTokenKey = null;
          });
          await store.speakSyllable(seg.letters, widget.card, wait: true);
          await Future<void>.delayed(const Duration(milliseconds: 110));
        }
      }

      // 3. 全词合并连读：先慢速清晰合读，再标准语速自然合读
      if (mounted && _isSpellingOut) {
        setState(() {
          _activeSegmentIndex = -1;
          _activeTokenKey = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 180));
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
                    onTap: () => _onTapSegment(segIdx, seg, tokens),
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
            '点击下方小音标听单音 · 点击彩色色块先拼后合读本段',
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
                _isSpellingOut ? '停止拼读合读' : '逐段拼读 → 合读整词',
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
