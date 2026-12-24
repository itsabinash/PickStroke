import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/fretpulse_theme.dart';

class CentsGauge extends StatelessWidget {
  final double cents; // -50 to +50
  final bool hasSignal;

  const CentsGauge({
    super.key,
    required this.cents,
    required this.hasSignal,
  });

  @override
  Widget build(BuildContext context) {
    final isInTune = hasSignal && cents.abs() <= 3.0;
    final accentColor = !hasSignal
        ? FretPulseColors.textMuted
        : (isInTune
            ? FretPulseColors.emerald
            : (cents > 0 ? FretPulseColors.sharpRed : FretPulseColors.amber));

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: hasSignal ? cents.clamp(-50.0, 50.0) : 0.0),
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      builder: (context, animatedCents, _) {
        return SizedBox(
          height: 175,
          width: double.infinity,
          child: CustomPaint(
            painter: _CentsGaugePainter(
              cents: animatedCents,
              hasSignal: hasSignal,
              isInTune: isInTune,
              accentColor: accentColor,
            ),
          ),
        );
      },
    );
  }
}

class _CentsGaugePainter extends CustomPainter {
  final double cents;
  final bool hasSignal;
  final bool isInTune;
  final Color accentColor;

  _CentsGaugePainter({
    required this.cents,
    required this.hasSignal,
    required this.isInTune,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 20);
    final radius = math.min(size.width * 0.44, size.height - 34);

    // Sweeping from -145° to -35° (total 110° arc centered at -90° / straight up)
    const startAngle = -math.pi * 0.82;
    const sweepAngle = math.pi * 0.64;
    const midAngle = -math.pi / 2;

    // Background arc
    final arcPaint = Paint()
      ..color = FretPulseColors.surfaceElevated
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      arcPaint,
    );

    // Sweet-spot (±3 cents) green zone arc
    const sweetSweep = sweepAngle * (6.0 / 100.0);
    final sweetPaint = Paint()
      ..color = isInTune
          ? FretPulseColors.emerald
          : FretPulseColors.emerald.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = isInTune ? 14 : 10
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      midAngle - sweetSweep / 2,
      sweetSweep,
      false,
      sweetPaint,
    );

    // Tick marks every 10 cents (major) and 5 cents (minor)
    for (var c = -50; c <= 50; c += 5) {
      final frac = (c + 50) / 100.0;
      final angle = startAngle + sweepAngle * frac;
      final isMajor = c % 10 == 0;
      final isCenter = c == 0;

      final innerR = radius - (isCenter ? 24 : (isMajor ? 18 : 11));
      final outerR = radius + (isCenter ? 10 : (isMajor ? 6 : 2));

      final tickPaint = Paint()
        ..color = isCenter
            ? FretPulseColors.emerald
            : (isMajor ? FretPulseColors.textSecondary : FretPulseColors.textMuted)
        ..strokeWidth = isCenter ? 3.2 : (isMajor ? 2.0 : 1.2)
        ..strokeCap = StrokeCap.round;

      final p1 = Offset(center.dx + math.cos(angle) * innerR, center.dy + math.sin(angle) * innerR);
      final p2 = Offset(center.dx + math.cos(angle) * outerR, center.dy + math.sin(angle) * outerR);
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Flat / Sharp labels
    _drawLabel(canvas, '♭  -50', Offset(center.dx - radius + 4, center.dy - 6), FretPulseColors.textSecondary);
    _drawLabel(canvas, '+50  ♯', Offset(center.dx + radius - 42, center.dy - 6), FretPulseColors.textSecondary);

    // Needle
    final needleFrac = (cents + 50) / 100.0;
    final needleAngle = startAngle + sweepAngle * needleFrac;
    final needleLen = radius - 6;
    final tip = Offset(
      center.dx + math.cos(needleAngle) * needleLen,
      center.dy + math.sin(needleAngle) * needleLen,
    );

    if (isInTune) {
      final glowPaint = Paint()
        ..color = FretPulseColors.emerald.withValues(alpha: 0.45)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawLine(center, tip, glowPaint);
    }

    final needlePaint = Paint()
      ..color = accentColor
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, tip, needlePaint);

    // Center pivot
    canvas.drawCircle(center, 9, Paint()..color = FretPulseColors.surfaceElevated);
    canvas.drawCircle(center, 6, Paint()..color = accentColor);
  }

  void _drawLabel(Canvas canvas, String text, Offset offset, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _CentsGaugePainter oldDelegate) =>
      oldDelegate.cents != cents ||
      oldDelegate.hasSignal != hasSignal ||
      oldDelegate.isInTune != isInTune ||
      oldDelegate.accentColor != accentColor;
}
