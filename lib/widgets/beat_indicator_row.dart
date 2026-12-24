import 'package:material_ui/material_ui.dart';

import '../models/metronome_models.dart';
import '../theme/fretpulse_theme.dart';

class BeatIndicatorRow extends StatelessWidget {
  final List<BeatAccent> accents;
  final int currentBeat;
  final bool isPlaying;
  final ValueChanged<int> onToggleBeat;

  const BeatIndicatorRow({
    super.key,
    required this.accents,
    required this.currentBeat,
    required this.isPlaying,
    required this.onToggleBeat,
  });

  @override
  Widget build(BuildContext context) {
    final double size = accents.length >= 8
        ? 38
        : (accents.length >= 6 ? 42 : (accents.length == 5 ? 48 : 54));

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: accents.length >= 8 ? 6 : 8,
      runSpacing: 8,
      children: List.generate(accents.length, (index) {
        final accent = accents[index];
        final isActive = isPlaying && index == currentBeat;
        final isFirst = index == 0;

        Color borderColor;
        Color fillColor;
        Color textColor;

        if (accent == BeatAccent.mute) {
          borderColor = isActive ? FretPulseColors.textSecondary : FretPulseColors.border;
          fillColor = isActive ? FretPulseColors.surfaceElevated : FretPulseColors.background;
          textColor = FretPulseColors.textMuted;
        } else if (accent == BeatAccent.accent) {
          borderColor = isActive ? FretPulseColors.amberGlow : FretPulseColors.amber;
          fillColor = isActive ? FretPulseColors.amber : FretPulseColors.amberDim;
          textColor = isActive ? const Color(0xFF1A1100) : FretPulseColors.amberGlow;
        } else {
          borderColor = isActive ? FretPulseColors.emeraldGlow : FretPulseColors.emerald.withValues(alpha: 0.65);
          fillColor = isActive ? FretPulseColors.emerald : FretPulseColors.emeraldDim.withValues(alpha: 0.6);
          textColor = isActive ? const Color(0xFF002411) : FretPulseColors.emeraldGlow;
        }

        return GestureDetector(
          onTap: () => onToggleBeat(index),
          // Fixed outer box guarantees zero layout shift / screen shake on every beat.
          child: SizedBox(
            width: size,
            height: size,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 65),
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                shape: isFirst ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: isFirst ? BorderRadius.circular(12) : null,
                color: fillColor,
                border: Border.all(
                  color: borderColor,
                  width: isActive ? 3 : 1.8,
                ),
                boxShadow: isActive && accent != BeatAccent.mute
                    ? [
                        BoxShadow(
                          color: (accent == BeatAccent.accent
                                  ? FretPulseColors.amber
                                  : FretPulseColors.emerald)
                              .withValues(alpha: 0.65),
                          blurRadius: 16,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: accents.length >= 8 ? 14 : 18,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Icon(
                    accent == BeatAccent.mute
                        ? Icons.volume_off_rounded
                        : (accent == BeatAccent.accent
                            ? Icons.star_rounded
                            : Icons.circle),
                    size: accent == BeatAccent.normal ? 5 : 9,
                    color: textColor.withValues(alpha: accent == BeatAccent.mute ? 0.7 : 0.9),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}
