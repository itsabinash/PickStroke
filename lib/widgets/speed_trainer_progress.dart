import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/metronome_models.dart';
import '../theme/fretpulse_theme.dart';

class SpeedTrainerProgressCard extends StatelessWidget {
  final SpeedTrainerConfig config;
  final int currentBpm;
  final int nextBpm;
  final int secondsUntilNextStep;
  final double stepProgress;
  final double overallProgress;
  final bool isPlaying;
  final bool isPaused;
  final bool inCountIn;
  final bool isWaitingForBarEnd;
  final bool reachedTarget;
  final bool completedAndStopped;

  const SpeedTrainerProgressCard({
    super.key,
    required this.config,
    required this.currentBpm,
    required this.nextBpm,
    required this.secondsUntilNextStep,
    required this.stepProgress,
    required this.overallProgress,
    required this.isPlaying,
    this.isPaused = false,
    this.inCountIn = false,
    this.isWaitingForBarEnd = false,
    required this.reachedTarget,
    required this.completedAndStopped,
  });

  String _formatSeconds(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final String statusText;
    final Color ringColor;

    final endLabel = config.endBehavior == EndBehavior.holdAtMax ? 'Hold' : 'Stop';
    if (completedAndStopped) {
      statusText = 'Complete — reached ${config.targetBpm} BPM!';
      ringColor = FretPulseColors.emerald;
    } else if (inCountIn) {
      statusText = 'Count-in bar → $currentBpm BPM';
      ringColor = FretPulseColors.emerald;
    } else if (isWaitingForBarEnd) {
      statusText = 'Finishing bar → $nextBpm BPM';
      ringColor = FretPulseColors.amberGlow;
    } else if (reachedTarget) {
      statusText = isPaused
          ? 'Paused at max: ${config.targetBpm} BPM'
          : 'Holding max: ${config.targetBpm} BPM';
      ringColor = isPaused ? FretPulseColors.amber : FretPulseColors.emerald;
    } else if (isPaused) {
      statusText = 'Paused — ${_formatSeconds(secondsUntilNextStep)} left → $nextBpm BPM';
      ringColor = FretPulseColors.amber;
    } else if (!isPlaying) {
      statusText =
          '${config.startBpm} → ${config.targetBpm} BPM (+${config.stepIncrement} / ${config.stepIntervalSeconds}s · $endLabel)';
      ringColor = FretPulseColors.amber;
    } else {
      statusText = 'Next in ${_formatSeconds(secondsUntilNextStep)} → $nextBpm BPM · $endLabel';
      ringColor = FretPulseColors.amber;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FretPulseColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPaused ? FretPulseColors.amber.withValues(alpha: 0.55) : FretPulseColors.border,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: CustomPaint(
                  painter: _RingPainter(
                    progress: isPlaying || isPaused || reachedTarget ? stepProgress : 0.0,
                    color: ringColor,
                  ),
                  child: Center(
                    child: Text(
                      inCountIn
                          ? 'GO'
                          : (isWaitingForBarEnd
                              ? 'BAR'
                              : (reachedTarget
                                  ? 'MAX'
                                  : _formatSeconds(secondsUntilNextStep))),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: ringColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusText,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: FretPulseColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Overall progress',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: FretPulseColors.textSecondary.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${(overallProgress * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: FretPulseColors.emerald,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: overallProgress,
                        minHeight: 7,
                        backgroundColor: FretPulseColors.background,
                        valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;

    final trackPaint = Paint()
      ..color = FretPulseColors.background
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
