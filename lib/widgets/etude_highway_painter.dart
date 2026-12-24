import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/etude_models.dart';
import '../theme/fretpulse_theme.dart';

/// High-contrast horizontal guitar highway painter driven directly by
/// [beatPosition] and [countInBeatPosition] ValueNotifiers for smooth 60/120fps
/// scrolling without rebuilding surrounding Flutter widgets.
class EtudeHighwayPainter extends CustomPainter {
  final Etude etude;
  final ValueNotifier<double> beatPosition;
  final ValueNotifier<double> countInBeatPosition;
  final ValueNotifier<int> beatOnePulseCounter;
  final ValueNotifier<EtudeFeedbackEvent?> feedbackNotifier;
  final StringOrder stringOrder;
  final bool inCountIn;
  final bool isPlaying;
  final int bpm;
  final bool beatOneFlashEnabled;
  final bool showNoteNames;
  final EtudeLoopMode loopMode;
  final int loopsCompletedInCycle;

  EtudeHighwayPainter({
    required this.etude,
    required this.beatPosition,
    required this.countInBeatPosition,
    required this.beatOnePulseCounter,
    required this.feedbackNotifier,
    required this.stringOrder,
    required this.inCountIn,
    required this.isPlaying,
    required this.bpm,
    required this.beatOneFlashEnabled,
    this.showNoteNames = true,
    this.loopMode = EtudeLoopMode.fullCycle,
    this.loopsCompletedInCycle = 0,
  }) : super(
          repaint: Listenable.merge([
            beatPosition,
            countInBeatPosition,
            beatOnePulseCounter,
            feedbackNotifier,
          ]),
        );

  static const double _leftRailWidth = 34.0;
  static const double _topHudZone = 34.0; // Floating headers, ball arc & shift warning
  static const double _bottomPad = 14.0;

  /// Base lookahead right of the play line in seconds (~4.4 s gives relaxed reading).
  static const double baseLookaheadSeconds = 4.4;
  /// Minimum slot width (26 dp pill + 3 dp gap) so 2-digit frets never collide.
  static const double minSlotWidthDp = 29.0;
  /// Minimum pill width required before displaying the secondary note letter.
  static const double minNoteLetterPillWidth = 38.0;

  static double _subdivisionBeats(EtudeSubdivisionFeel feel) => switch (feel) {
        EtudeSubdivisionFeel.sixteenth => 0.25,
        EtudeSubdivisionFeel.triplet => 1.0 / 3.0,
        EtudeSubdivisionFeel.eighth => 0.5,
      };

  /// Computes time-based pixels per second for a given lane width, BPM, and feel.
  /// Slowing BPM down literally widens every pill and gap (120 -> 60 -> 50 -> 25 BPM).
  static double computePixelsPerSecond({
    required double laneWidth,
    required double bpm,
    required EtudeSubdivisionFeel feel,
  }) {
    final safeBpm = bpm.clamp(10.0, 200.0);
    // ~83% of laneWidth sits right of the play line.
    final rightWidth = laneWidth * 0.83;
    final basePps = (rightWidth / baseLookaheadSeconds).clamp(96.0, 210.0);

    // High-BPM readability floor (prevents 2-digit frets colliding on fast 16ths).
    final shortestSec = _subdivisionBeats(feel) * (60.0 / safeBpm);
    final floorPps = minSlotWidthDp / shortestSec;

    // Ultra-slow lookahead cap (~4.0 beats visible right of play line so >= 6-8
    // upcoming notes stay in view even at 10% (12 BPM) and 25% (30 BPM)).
    final slowCapPps = (rightWidth / 4.2) * (safeBpm / 60.0);

    final easedBase = math.min(basePps, slowCapPps);
    return math.max(easedBase, floorPps);
  }

  /// Smoothly interpolates pixels per beat across movement boundaries (~2 bars / 8 beats)
  /// so transitions into/out of Movement III's 16ths never snap abruptly.
  double _pixelsPerBeat(double laneWidth, double currentBeat) {
    final mvt = etude.movementForBeat(currentBeat);
    final currentPps = computePixelsPerSecond(
      laneWidth: laneWidth,
      bpm: bpm.toDouble(),
      feel: mvt.subdivisionFeel,
    );
    var pps = currentPps;

    const blendBeats = 8.0; // Smooth 2-bar easing window
    final distFromStart = currentBeat - mvt.startBeat;
    if (mvt.index > 0 && distFromStart < blendBeats) {
      final prevFeel = etude.movements[mvt.index - 1].subdivisionFeel;
      final prevPps = computePixelsPerSecond(
        laneWidth: laneWidth,
        bpm: bpm.toDouble(),
        feel: prevFeel,
      );
      final t = (distFromStart / blendBeats).clamp(0.0, 1.0);
      final smooth = t * t * (3.0 - 2.0 * t); // smoothstep
      pps = prevPps + (currentPps - prevPps) * smooth;
    }

    return pps * (60.0 / bpm.clamp(10, 200));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final currentBeat = beatPosition.value;
    final ppb = _pixelsPerBeat(size.width - _leftRailWidth, currentBeat);
    final playX = _leftRailWidth + (size.width - _leftRailWidth) * 0.17;
    final laneTop = _topHudZone + 22.0;
    final laneHeight = (size.height - laneTop - _bottomPad).clamp(120.0, 600.0);
    final laneSpacing = laneHeight / 6.0;

    double laneY(int stringNumber) {
      final order = stringOrder.stringNumbers;
      final idx = order.indexOf(stringNumber);
      final clampedIdx = idx < 0 ? 0 : idx;
      return laneTop + laneSpacing * (clampedIdx + 0.5);
    }

    // 1. Background stage surface
    final bgPaint = Paint()..color = FretPulseColors.background;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final visibleMinBeat = currentBeat - ((playX - _leftRailWidth) / ppb) - 1.5;
    final visibleMaxBeat = currentBeat + ((size.width - playX) / ppb) + 2.0;

    // 2. Beat gridlines, brighter amber barlines & subtle subdivision count ticks
    final startInt = math.max(0, visibleMinBeat.floor());
    final endInt = math.min(etude.totalBeats.ceil(), visibleMaxBeat.ceil());
    final barPaint = Paint()
      ..color = FretPulseColors.amber.withValues(alpha: 0.42)
      ..strokeWidth = 1.6;
    final beatPaint = Paint()
      ..color = FretPulseColors.border.withValues(alpha: 0.55)
      ..strokeWidth = 1.0;

    for (var b = startInt; b <= endInt; b++) {
      final x = playX + (b - currentBeat) * ppb;
      if (x < _leftRailWidth || x > size.width) continue;
      final isBarline = b % etude.beatsPerMeasure == 0;
      canvas.drawLine(
        Offset(x, laneTop - 6),
        Offset(x, laneTop + laneHeight),
        isBarline ? barPaint : beatPaint,
      );
      if (b < etude.totalBeats) {
        final beatInBar = (b % etude.beatsPerMeasure) + 1;
        final mvtAtBeat = etude.movementForBeat(b.toDouble());
        if (isBarline) {
          final barNum = (b ~/ etude.beatsPerMeasure) + 1;
          _drawText(
            canvas,
            'B$barNum',
            Offset(x + 3, laneTop - 21),
            const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: FretPulseColors.amberGlow,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          );
        } else {
          _drawText(
            canvas,
            '$beatInBar',
            Offset(x + 3, laneTop - 21),
            const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: FretPulseColors.textSecondary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          );
        }

        // Subtle subdivision guides along top grid margin
        if (mvtAtBeat.subdivisionFeel == EtudeSubdivisionFeel.eighth &&
            ppb >= 72) {
          final sx = x + ppb * 0.5;
          if (sx > _leftRailWidth && sx < size.width - 8) {
            _drawText(
              canvas,
              '&',
              Offset(sx - 3, laneTop - 20),
              const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                color: FretPulseColors.textMuted,
              ),
            );
          }
        } else if (mvtAtBeat.subdivisionFeel == EtudeSubdivisionFeel.triplet &&
            ppb >= 88) {
          for (final sub in [1 / 3, 2 / 3]) {
            final sx = x + ppb * sub;
            if (sx > _leftRailWidth && sx < size.width - 8) {
              _drawText(
                canvas,
                '·',
                Offset(sx - 2, laneTop - 20),
                const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: FretPulseColors.textMuted,
                ),
              );
            }
          }
        } else if (mvtAtBeat.subdivisionFeel ==
                EtudeSubdivisionFeel.sixteenth &&
            ppb >= 104) {
          const labels = ['e', '&', 'a'];
          for (var sIdx = 0; sIdx < 3; sIdx++) {
            final sx = x + ppb * ((sIdx + 1) * 0.25);
            if (sx > _leftRailWidth && sx < size.width - 8) {
              _drawText(
                canvas,
                labels[sIdx],
                Offset(sx - 2.5, laneTop - 20),
                const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w600,
                  color: FretPulseColors.textMuted,
                ),
              );
            }
          }
        }
      }
    }

    // 3. Non-overlapping movement section headers clipped cleanly to span
    for (final m in etude.movements) {
      if (m.endBeat <= visibleMinBeat || m.startBeat >= visibleMaxBeat) continue;
      final spanStart =
          math.max(_leftRailWidth + 6, playX + (m.startBeat - currentBeat) * ppb + 2);
      final spanEnd =
          math.min(size.width - 8, playX + (m.endBeat - currentBeat) * ppb - 8);
      final availW = spanEnd - spanStart;
      if (availW < 64) continue;

      final label = '${m.shortLabel} · Frets ${m.fretZoneStart}–${m.fretZoneEnd}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: FretPulseColors.amberGlow,
            letterSpacing: 0.25,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: availW);
      tp.paint(canvas, Offset(spanStart, 5));

      // Highway boundary cue at end of movement barline (shows what comes next!)
      final endX = playX + (m.endBeat - currentBeat) * ppb;
      if (endX > _leftRailWidth + 40 && endX < size.width - 10) {
        final String cue;
        if (loopMode == EtudeLoopMode.movementLoop) {
          cue = '↻ Repeat ${m.shortLabel.split(' ·').first}';
        } else if (m.index < etude.movements.length - 1) {
          final nextNum = etude.movements[m.index + 1].shortLabel.split(' ·').first;
          cue = '→ Mvt $nextNum';
        } else {
          cue = loopsCompletedInCycle == 0 ? '→ Loop 2' : '→ Round End';
        }
        final cueTp = TextPainter(
          text: TextSpan(
            text: cue,
            style: const TextStyle(
              fontSize: 9.0,
              fontWeight: FontWeight.w800,
              color: FretPulseColors.emerald,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final cueX = endX - cueTp.width - 6;
        if (cueX > _leftRailWidth + 4) {
          cueTp.paint(canvas, Offset(cueX, laneTop + laneHeight - 13));
        }
      }
    }

    // 4. Six string lanes (subtle thickness difference: bass E A D thicker)
    for (final s in stringOrder.stringNumbers) {
      final y = laneY(s);
      final isBass = s >= 4;
      final stringPaint = Paint()
        ..color = isBass
            ? const Color(0xFF333D4D)
            : const Color(0xFF252D3A)
        ..strokeWidth = isBass ? 1.8 + (s - 4) * 0.45 : 1.0 + (s - 1) * 0.15;
      canvas.drawLine(Offset(_leftRailWidth, y), Offset(size.width, y), stringPaint);
    }

    // 5. Note pills & connectors (slides / hammer-ons / pull-offs / vibrato)
    final pillHeight = (laneSpacing * 0.66).clamp(18.0, 28.0);
    final notes = etude.notes;
    for (var i = 0; i < notes.length; i++) {
      final n = notes[i];
      if (n.endBeat < visibleMinBeat - 0.5 || n.startBeat > visibleMaxBeat + 0.5) {
        continue;
      }

      final x = playX + (n.startBeat - currentBeat) * ppb;
      final rawW = n.durationBeats * ppb - 3.0;
      final minW = 24.0;
      final w = math.max(minW, rawW);
      final y = laneY(n.string);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x + w * 0.5, y),
          width: w,
          height: pillHeight,
        ),
        Radius.circular(pillHeight * 0.44),
      );

      final isActive = !inCountIn && currentBeat >= n.startBeat && currentBeat < n.endBeat;
      final fill = EtudeFingerPalette.fillForFinger(n.finger);

      // Draw slide/hammer/pull connector to next note if applicable
      if (n.technique == EtudeTechnique.slide && i + 1 < notes.length) {
        final next = notes[i + 1];
        if (next.string == n.string) {
          final nx = playX + (next.startBeat - currentBeat) * ppb;
          final connPaint = Paint()
            ..color = FretPulseColors.amber.withValues(alpha: 0.85)
            ..strokeWidth = 2.0;
          canvas.drawLine(Offset(x + w, y + 3), Offset(nx, y - 3), connPaint);
        }
      }

      final pillPaint = Paint()
        ..color = isActive ? fill : fill.withValues(alpha: 0.92);
      canvas.drawRRect(rect, pillPaint);

      if (n.finger == 0) {
        final borderPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isActive ? 2.2 : 1.5
          ..color = isActive ? FretPulseColors.amber : EtudeFingerPalette.openBorder;
        canvas.drawRRect(rect, borderPaint);
      } else if (isActive) {
        final glowPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = Colors.white.withValues(alpha: 0.95);
        canvas.drawRRect(rect, glowPaint);
      }

      // Vibrato squiggle along sustained tail
      if (n.technique == EtudeTechnique.vibrato && w > 42) {
        final path = Path();
        final startX = x + 28;
        final endX = x + w - 8;
        path.moveTo(startX, y);
        const step = 8.0;
        var up = true;
        for (var vx = startX + step; vx < endX; vx += step) {
          path.lineTo(vx, y + (up ? -3.0 : 3.0));
          up = !up;
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = const Color(0xFF0A0C0F).withValues(alpha: 0.55),
        );
      }

      // Fret number (primary, bold, leading edge) + optional note letter (secondary, no octave)
      final techSym = n.technique.shortSymbol;
      final fretText = n.technique == EtudeTechnique.hammerOn ||
              n.technique == EtudeTechnique.pullOff
          ? '${n.fret}$techSym'
          : '${n.fret}';
      final fretSize = pillHeight > 22 ? 12.5 : 11.0;
      _drawText(
        canvas,
        fretText,
        Offset(x + 7, y - pillHeight * 0.34),
        TextStyle(
          fontSize: fretSize,
          fontWeight: FontWeight.w900,
          color: EtudeFingerPalette.textColorForFinger(n.finger),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      if (showNoteNames && w >= minNoteLetterPillWidth) {
        final noteLetter = etude.spellNote(n.midiNote);
        final fretOffset = fretText.length >= 2 ? 23.0 : 16.5;
        _drawText(
          canvas,
          noteLetter,
          Offset(x + fretOffset, y - pillHeight * 0.27),
          TextStyle(
            fontSize: pillHeight > 22 ? 10.0 : 9.0,
            fontWeight: FontWeight.w700,
            color: EtudeFingerPalette.textColorForFinger(n.finger)
                .withValues(alpha: 0.72),
          ),
        );
      }

      // High-contrast, arm's-length pick stroke glyph (directional sweep ↓/↑, never microscopic "sw")
      if (w >= 22) {
        final String pickGlyph;
        final Color pickColor;
        if (n.picking == EtudePicking.sweep) {
          // Derive physical guitar sweep direction from adjacent string transition.
          final prev = i > 0 ? notes[i - 1] : null;
          final next = i + 1 < notes.length ? notes[i + 1] : null;
          final bool goingToFloor;
          if (next != null && next.string != n.string) {
            goingToFloor = next.string < n.string; // 6(E)->1(e) = DOWN toward floor
          } else if (prev != null && prev.string != n.string) {
            goingToFloor = n.string < prev.string;
          } else {
            goingToFloor = true;
          }
          pickGlyph = goingToFloor ? '↓' : '↑';
          pickColor = FretPulseColors.amberGlow;
        } else if (n.picking == EtudePicking.down) {
          pickGlyph = '↓';
          pickColor = const Color(0xFFE2E8F0);
        } else {
          pickGlyph = '↑';
          pickColor = FretPulseColors.flatBlue;
        }

        _drawText(
          canvas,
          pickGlyph,
          Offset(x + 7, y + pillHeight * 0.44),
          TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w900,
            color: pickColor,
          ),
        );
      }
    }

    // 6. Stationary vertical play line + Beat-1 amber edge glow (no layout shift)
    final beatPhase = currentBeat - currentBeat.floor();
    final isDownbeatFlash = beatOneFlashEnabled &&
        isPlaying &&
        ((inCountIn && countInBeatPosition.value < 0.28) ||
            (!inCountIn &&
                (currentBeat.floor() % etude.beatsPerMeasure == 0) &&
                beatPhase < 0.26));

    if (isDownbeatFlash) {
      final edgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..color = FretPulseColors.amber.withValues(alpha: 0.58);
      canvas.drawRect(Rect.fromLTWH(2, 2, size.width - 4, size.height - 4), edgePaint);
    }

    final playLinePaint = Paint()
      ..color = isDownbeatFlash
          ? FretPulseColors.amber
          : Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = isDownbeatFlash ? 3.0 : 2.2;
    canvas.drawLine(
      Offset(playX, laneTop - 10),
      Offset(playX, laneTop + laneHeight),
      playLinePaint,
    );

    // 7. Bouncing timing ball above the lanes
    _drawTimingBall(canvas, playX, laneTop - 10, ppb, currentBeat);

    // 8. Upcoming shift anchor warning + active/next note finger readout
    _drawShiftWarning(canvas, size, currentBeat);
    _drawNextNoteReadout(canvas, size, playX, currentBeat);

    // 9. Reserved fixed-height Phase 3 feedback slot above play line
    final fb = feedbackNotifier.value;
    if (fb != null) {
      final fbColor = switch (fb.kind) {
        EtudeFeedbackKind.perfect => FretPulseColors.emerald,
        EtudeFeedbackKind.early => FretPulseColors.flatBlue,
        EtudeFeedbackKind.late => FretPulseColors.amber,
        EtudeFeedbackKind.miss => FretPulseColors.sharpRed,
      };
      _drawText(
        canvas,
        fb.label,
        Offset(playX - 24, _topHudZone - 14),
        TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: fbColor,
        ),
      );
    }

    // 10. Stationary left rail with string letters (Tab vs. Neck)
    final railPaint = Paint()..color = FretPulseColors.surface;
    canvas.drawRect(Rect.fromLTWH(0, 0, _leftRailWidth, size.height), railPaint);
    canvas.drawLine(
      Offset(_leftRailWidth, 0),
      Offset(_leftRailWidth, size.height),
      Paint()
        ..color = FretPulseColors.border
        ..strokeWidth = 1.2,
    );

    final labels = stringOrder.stringLabels;
    final nums = stringOrder.stringNumbers;
    for (var i = 0; i < 6; i++) {
      final y = laneY(nums[i]);
      _drawText(
        canvas,
        labels[i],
        Offset(11, y - 7.5),
        const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w900,
          color: FretPulseColors.amber,
          fontFamily: 'monospace',
        ),
      );
    }
  }

  void _drawTimingBall(
    Canvas canvas,
    double playX,
    double baselineY,
    double ppb,
    double currentBeat,
  ) {
    final ballPaint = Paint()..color = Colors.white;
    final curvePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = FretPulseColors.textMuted.withValues(alpha: 0.45);

    if (inCountIn) {
      final cb = countInBeatPosition.value;
      final frac = cb - cb.floor();
      final arcH = 18.0;
      final ballY = baselineY - math.sin(frac * math.pi) * arcH;
      canvas.drawCircle(Offset(playX, ballY - 5), 5.5, ballPaint);
      _drawText(
        canvas,
        'COUNT ${cb.floor().clamp(0, 3) + 1}',
        Offset(playX + 12, baselineY - 18),
        const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: FretPulseColors.emerald,
        ),
      );
      return;
    }

    // Bounce strictly on quarter-note beats so perceived tempo ALWAYS matches
    // the metronome (e.g., 1 calm arc every 1.20 s at 50 BPM — never rushed!).
    final frac = currentBeat - currentBeat.floor();

    // Gentle hover during long sustains (>= 2.0 beats)
    final activeHold = etude.notes.cast<EtudeNoteEvent?>().firstWhere(
          (n) =>
              n != null &&
              n.durationBeats >= 2.0 &&
              currentBeat >= n.startBeat &&
              currentBeat < n.endBeat,
          orElse: () => null,
        );

    final double ballY;
    if (activeHold != null) {
      final p = ((currentBeat - activeHold.startBeat) / activeHold.durationBeats)
          .clamp(0.0, 1.0);
      ballY = baselineY - 6.0 - math.sin(p * math.pi) * 6.0;
    } else {
      final path = Path()
        ..moveTo(playX, baselineY - 4)
        ..quadraticBezierTo(
          playX + ppb * 0.5,
          baselineY - 24,
          playX + ppb,
          baselineY - 4,
        );
      canvas.drawPath(path, curvePaint);
      ballY = baselineY - 4 - math.sin(frac * math.pi) * 16.0;
    }

    canvas.drawCircle(Offset(playX, ballY), 5.0, ballPaint);
  }

  void _drawShiftWarning(Canvas canvas, Size size, double currentBeat) {
    final anchor = etude.notes.cast<EtudeNoteEvent?>().firstWhere(
          (n) =>
              n != null &&
              n.isShiftAnchor &&
              n.shiftTargetFret != null &&
              n.startBeat > currentBeat &&
              n.startBeat - currentBeat <= 3.5,
          orElse: () => null,
        );
    if (anchor == null) return;

    final target = anchor.shiftTargetFret!;
    final dir = target >= anchor.fret ? '→' : '↓';
    final label = 'SHIFT $dir FRET $target';
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          color: Color(0xFF1A1100),
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width - tp.width - 26, 4, tp.width + 16, 20),
      const Radius.circular(10),
    );
    canvas.drawRRect(rect, Paint()..color = FretPulseColors.amber);
    tp.paint(canvas, Offset(rect.left + 8, rect.top + 3));
  }

  /// Slim, fixed-height readout in the top margin showing exact string, fret,
  /// note name, and finger for the current/next incoming note (zero lane overlap).
  void _drawNextNoteReadout(
    Canvas canvas,
    Size size,
    double playX,
    double currentBeat,
  ) {
    final nextNote = etude.notes.cast<EtudeNoteEvent?>().firstWhere(
          (n) => n != null && n.endBeat > currentBeat + 0.01,
          orElse: () => null,
        );
    if (nextNote == null) return;

    const stringNames = {6: 'E', 5: 'A', 4: 'D', 3: 'G', 2: 'B', 1: 'e'};
    final sName = stringNames[nextNote.string] ?? '?';
    final letter = etude.spellNote(nextNote.midiNote);
    final fingerLabel = nextNote.finger == 0 ? 'Open' : 'F${nextNote.finger}';
    final label = 'Next: $sName · Fret ${nextNote.fret} · $letter · $fingerLabel';

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 10.0,
          fontWeight: FontWeight.w800,
          color: FretPulseColors.textPrimary,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final left = math.max(_leftRailWidth + 8.0, playX + 8.0);
    // Avoid overlapping the shift warning pill on the far right.
    if (left + tp.width + 14 > size.width - 140) return;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, 4, tp.width + 12, 18),
      const Radius.circular(9),
    );
    canvas.drawRRect(rect, Paint()..color = FretPulseColors.surfaceElevated);
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = FretPulseColors.border,
    );
    tp.paint(canvas, Offset(rect.left + 6, rect.top + 2.5));
  }

  void _drawText(Canvas canvas, String text, Offset offset, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant EtudeHighwayPainter oldDelegate) {
    return oldDelegate.stringOrder != stringOrder ||
        oldDelegate.inCountIn != inCountIn ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.bpm != bpm ||
        oldDelegate.beatOneFlashEnabled != beatOneFlashEnabled ||
        oldDelegate.showNoteNames != showNoteNames ||
        oldDelegate.loopMode != loopMode ||
        oldDelegate.loopsCompletedInCycle != loopsCompletedInCycle ||
        oldDelegate.etude != etude;
  }
}
