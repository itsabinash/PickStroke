import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/tuner_models.dart';
import '../providers/tuner_provider.dart';
import '../theme/fretpulse_theme.dart';
import '../widgets/cents_gauge.dart';

class TunerScreen extends StatelessWidget {
  const TunerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tuner = context.watch<TunerProvider>();
    final pitch = tuner.currentPitch;
    final hasSignal = pitch != null;
    final cents = tuner.smoothedCents;
    final isInTune = hasSignal && cents.abs() <= 3.0;
    final closest = tuner.closestString;

    final Color noteColor = !hasSignal
        ? FretPulseColors.textMuted
        : (isInTune
            ? FretPulseColors.emerald
            : (cents > 0 ? FretPulseColors.sharpRed : FretPulseColors.amber));

    final String statusLabel;
    if (!hasSignal) {
      statusLabel = tuner.isListening ? 'Pluck a string...' : 'Microphone paused';
    } else if (isInTune) {
      statusLabel = 'IN TUNE';
    } else if (cents > 0) {
      statusLabel = 'SHARP (+${cents.toStringAsFixed(0)}¢) — Tune down';
    } else {
      statusLabel = 'FLAT (${cents.toStringAsFixed(0)}¢) — Tune up';
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          children: [
            // Header
            Row(
              children: [
                const Text(
                  'Chromatic Tuner',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                    color: FretPulseColors.textPrimary,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    if (tuner.isListening) {
                      tuner.stopListening();
                    } else {
                      tuner.startListening();
                    }
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: tuner.isListening
                          ? FretPulseColors.emeraldDim
                          : FretPulseColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: tuner.isListening
                            ? FretPulseColors.emerald
                            : FretPulseColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          tuner.isListening ? Icons.mic_rounded : Icons.mic_off_rounded,
                          size: 16,
                          color: tuner.isListening
                              ? FretPulseColors.emerald
                              : FretPulseColors.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tuner.isListening ? 'LIVE' : 'PAUSED',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: tuner.isListening
                                ? FretPulseColors.emerald
                                : FretPulseColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Permission / Error Banner if needed
            if (tuner.status == TunerStatus.permissionDenied ||
                tuner.status == TunerStatus.permissionPermanentlyDenied ||
                tuner.status == TunerStatus.error)
              Expanded(
                child: _PermissionErrorView(tuner: tuner),
              )
            else ...[
              // Main note & gauge display
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  decoration: BoxDecoration(
                    color: FretPulseColors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isInTune
                          ? FretPulseColors.emerald
                          : FretPulseColors.border,
                      width: isInTune ? 2.2 : 1,
                    ),
                    boxShadow: isInTune
                        ? [
                            BoxShadow(
                              color: FretPulseColors.emerald.withValues(alpha: 0.22),
                              blurRadius: 28,
                              spreadRadius: 2,
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Detected note name
                      Text(
                        hasSignal ? pitch.noteName : '--',
                        style: TextStyle(
                          fontSize: 88,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                          letterSpacing: -2,
                          color: noteColor,
                        ),
                      ),

                      // Frequency readout
                      Text(
                        hasSignal
                            ? '${tuner.smoothedFreq.toStringAsFixed(1)} Hz'
                            : 'A4 = 440.0 Hz',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: FretPulseColors.textSecondary,
                          letterSpacing: 0.6,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),

                      // Smooth cents needle/arc gauge
                      CentsGauge(
                        cents: cents,
                        hasSignal: hasSignal,
                      ),

                      // Tuning status pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                        decoration: BoxDecoration(
                          color: hasSignal
                              ? noteColor.withValues(alpha: 0.16)
                              : FretPulseColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: hasSignal
                                ? noteColor.withValues(alpha: 0.6)
                                : FretPulseColors.border,
                          ),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: hasSignal ? noteColor : FretPulseColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Tuning preset selector (Standard / Drop D)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: FretPulseColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: FretPulseColors.border),
              ),
              child: Row(
                children: [
                  _tuningTab(
                    'Standard (E A D G B E)',
                    tuner.tuningPreset == GuitarTuningPreset.standard,
                    () => tuner.setTuningPreset(GuitarTuningPreset.standard),
                  ),
                  _tuningTab(
                    'Drop D (D A D G B E)',
                    tuner.tuningPreset == GuitarTuningPreset.dropD,
                    () => tuner.setTuningPreset(GuitarTuningPreset.dropD),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Reference string buttons
            Row(
              children: tuner.activeTuning.strings.map((s) {
                final isClosest = closest?.stringNumber == s.stringNumber;
                final isPlayingTone = tuner.playingStringNumber == s.stringNumber;
                final activeColor = isClosest && isInTune
                    ? FretPulseColors.emerald
                    : (isPlayingTone ? FretPulseColors.amberGlow : FretPulseColors.amber);

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => tuner.playReferenceString(s),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        constraints: const BoxConstraints(minHeight: 54),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: isClosest || isPlayingTone
                              ? activeColor.withValues(alpha: 0.18)
                              : FretPulseColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isClosest || isPlayingTone
                                ? activeColor
                                : FretPulseColors.border,
                            width: isClosest || isPlayingTone ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              s.noteName,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: isClosest || isPlayingTone
                                    ? activeColor
                                    : FretPulseColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Icon(
                              isPlayingTone
                                  ? Icons.volume_up_rounded
                                  : Icons.graphic_eq_rounded,
                              size: 14,
                              color: isClosest || isPlayingTone
                                  ? activeColor
                                  : FretPulseColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tap any string button to hear its reference pitch',
              style: TextStyle(
                fontSize: 11,
                color: FretPulseColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tuningTab(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? FretPulseColors.amber : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: selected ? const Color(0xFF1A1100) : FretPulseColors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _PermissionErrorView extends StatelessWidget {
  final TunerProvider tuner;

  const _PermissionErrorView({required this.tuner});

  @override
  Widget build(BuildContext context) {
    final isPermanent = tuner.status == TunerStatus.permissionPermanentlyDenied;
    final isError = tuner.status == TunerStatus.error;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: FretPulseColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: FretPulseColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.mic_off_rounded,
            size: 56,
            color: FretPulseColors.amber,
          ),
          const SizedBox(height: 16),
          Text(
            isError
                ? 'Microphone Error'
                : 'Microphone Permission Needed',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: FretPulseColors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            isError
                ? (tuner.errorMessage ?? 'Unable to read audio from the microphone.')
                : (isPermanent
                    ? 'Please enable microphone access in Android Settings to tune your guitar.'
                    : 'Pickstroke needs microphone access to detect your guitar pitch in real time.'),
            style: const TextStyle(
              fontSize: 14,
              color: FretPulseColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: isPermanent ? tuner.openSettings : tuner.startListening,
            icon: Icon(isPermanent ? Icons.settings_rounded : Icons.mic_rounded),
            label: Text(isPermanent ? 'Open Settings' : 'Grant Permission'),
            style: FilledButton.styleFrom(
              backgroundColor: FretPulseColors.amber,
              foregroundColor: const Color(0xFF1A1100),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }
}
