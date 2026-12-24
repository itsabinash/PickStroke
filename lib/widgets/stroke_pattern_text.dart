import 'package:material_ui/material_ui.dart';

import '../models/strum_pattern.dart';
import '../theme/fretpulse_theme.dart';

/// Shared, theme-harmonized token colors for stroke notation and legends.
class StrokePalette {
  const StrokePalette._();

  static const Color accent = FretPulseColors.amber;
  static const Color down = FretPulseColors.textPrimary;
  static const Color up = Color(0xFFC5D2E3); // Soft cool ice-white
  static const Color mute = FretPulseColors.flatBlue; // Soft muted cyan/teal
  static const Color rest = FretPulseColors.textMuted;
}

/// Shared monospace, color-coded stroke renderer used by BOTH built-in and
/// custom pattern cards. Derives every token directly from [pattern.strokes]
/// and [pattern.accentIndices] so display never drifts from playback.
class PatternStrokeRow extends StatelessWidget {
  final StrumPattern pattern;
  final double fontSize;

  const PatternStrokeRow({
    super.key,
    required this.pattern,
    this.fontSize = 14.5,
  });

  /// Computes visual group sizes matching the pattern's beat or Taal grouping.
  static List<int> deriveGroupSizes(StrumPattern pattern) {
    final total = pattern.totalSlots;
    if (total <= 0) return const [];

    // 16th-note grids group cleanly into 4-slot beats (e.g., 4+4+4+4 in 4/4).
    if (pattern.grid == StrumGrid.sixteenth && total % 4 == 0) {
      return List<int>.filled(total ~/ 4, 4);
    }

    // 8th-note grids group cleanly into 2-slot beats (e.g., 2+2+2+2 in 4/4).
    if (pattern.grid == StrumGrid.eighth && total % 2 == 0) {
      return List<int>.filled(total ~/ 2, 2);
    }

    // Compound / odd-meter single-slot grids use explicit grouping metadata
    // when its sum matches totalSlots (e.g., 2+2+3 in 7/8, 2+3+2+3 in 10/8).
    final rawGrouping = pattern.grouping;
    if (rawGrouping != null && rawGrouping.trim().isNotEmpty) {
      final parsed = rawGrouping
          .split('+')
          .map((s) => int.tryParse(s.trim()))
          .whereType<int>()
          .where((n) => n > 0)
          .toList();
      final sum = parsed.fold<int>(0, (a, b) => a + b);
      if (sum == total && parsed.length > 1) {
        return parsed;
      }
    }

    // Fallback groupings for custom odd/compound patterns without metadata.
    if (pattern.beatsPerMeasure == 6 && pattern.beatUnit == 8 && total == 6) {
      return const [3, 3];
    }
    if (pattern.beatsPerMeasure == 7 && pattern.beatUnit == 8 && total == 7) {
      return const [3, 2, 2];
    }
    if (pattern.beatsPerMeasure == 10 && pattern.beatUnit == 8 && total == 10) {
      return const [2, 3, 2, 3];
    }

    return [total];
  }

  @override
  Widget build(BuildContext context) {
    final strokes = pattern.strokes;
    if (strokes.isEmpty) return const SizedBox.shrink();

    final accents = pattern.accentIndices.toSet();
    final groupSizes = deriveGroupSizes(pattern);
    final isDense = strokes.length >= 16;
    final tokenGap = isDense ? 3.5 : 5.0;
    final groupGap = isDense ? 8.5 : 12.0;

    final groupWidgets = <Widget>[];
    var cursor = 0;

    for (var g = 0; g < groupSizes.length; g++) {
      final size = groupSizes[g];
      final end = (cursor + size).clamp(0, strokes.length);
      if (cursor >= end) break;

      final tokens = <Widget>[];
      for (var i = cursor; i < end; i++) {
        final code = strokes[i];
        final stroke = StrumStroke.fromCode(code);
        final isRest = stroke == StrumStroke.rest;
        final isAccented = !isRest && accents.contains(i);

        final Color color;
        final FontWeight weight;
        final String label;

        if (stroke == StrumStroke.chuck) {
          label = 'X';
          color = isAccented ? StrokePalette.accent : StrokePalette.mute;
          weight = isAccented ? FontWeight.w900 : FontWeight.w700;
        } else if (isRest) {
          label = '-';
          color = StrokePalette.rest;
          weight = FontWeight.w500;
        } else if (stroke == StrumStroke.up) {
          label = 'U';
          color = isAccented ? StrokePalette.accent : StrokePalette.up;
          weight = isAccented ? FontWeight.w900 : FontWeight.w600;
        } else {
          label = 'D';
          color = isAccented ? StrokePalette.accent : StrokePalette.down;
          weight = isAccented ? FontWeight.w900 : FontWeight.w700;
        }

        if (i > cursor) {
          tokens.add(SizedBox(width: tokenGap));
        }

        tokens.add(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: fontSize,
                  fontWeight: weight,
                  color: color,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 2),
              // Non-color accent indicator dot (fixed height -> zero shift)
              Container(
                width: 3.5,
                height: 3.5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isAccented ? StrokePalette.accent : Colors.transparent,
                ),
              ),
            ],
          ),
        );
      }

      if (g > 0) {
        groupWidgets.add(SizedBox(width: groupGap));
      }
      groupWidgets.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: tokens,
        ),
      );
      cursor = end;
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: groupWidgets,
      ),
    );
  }
}

/// Sleek single-line micro legend matching [StrokePalette] colors.
class StrokeLegendStrip extends StatelessWidget {
  const StrokeLegendStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _dotItem(StrokePalette.accent, 'Accent'),
          _sep(),
          _tokenItem('D', StrokePalette.down, 'Down', FontWeight.w800),
          _sep(),
          _tokenItem('U', StrokePalette.up, 'Up', FontWeight.w700),
          _sep(),
          _tokenItem('X', StrokePalette.mute, 'Mute', FontWeight.w800),
          _sep(),
          _tokenItem('-', StrokePalette.rest, 'Rest', FontWeight.w600),
        ],
      ),
    );
  }

  Widget _dotItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: FretPulseColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _tokenItem(
    String token,
    Color color,
    String label,
    FontWeight weight,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          token,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            fontWeight: weight,
            color: color,
          ),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: FretPulseColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _sep() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 7),
      child: Text(
        '·',
        style: TextStyle(
          fontSize: 11,
          color: FretPulseColors.textMuted,
        ),
      ),
    );
  }
}
