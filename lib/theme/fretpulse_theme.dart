import 'package:material_ui/material_ui.dart';

class FretPulseColors {
  static const Color background = Color(0xFF0A0C0F);
  static const Color surface = Color(0xFF13171D);
  static const Color surfaceElevated = Color(0xFF1C222B);
  static const Color border = Color(0xFF2A323F);

  // Stage-friendly high-contrast accents
  static const Color amber = Color(0xFFFFB020);
  static const Color amberGlow = Color(0xFFFFC95C);
  static const Color amberDim = Color(0xFF4D3408);

  static const Color emerald = Color(0xFF00E676);
  static const Color emeraldGlow = Color(0xFF69F0AE);
  static const Color emeraldDim = Color(0xFF0A3822);

  static const Color sharpRed = Color(0xFFFF5252);
  static const Color flatBlue = Color(0xFF40C4FF);

  static const Color textPrimary = Color(0xFFF5F7FA);
  static const Color textSecondary = Color(0xFF9AA4B2);
  static const Color textMuted = Color(0xFF5A6577);
}

ThemeData buildFretPulseTheme() {
  const colorScheme = ColorScheme.dark(
    primary: FretPulseColors.amber,
    onPrimary: Color(0xFF1A1100),
    secondary: FretPulseColors.emerald,
    onSecondary: Color(0xFF002411),
    surface: FretPulseColors.surface,
    onSurface: FretPulseColors.textPrimary,
    error: FretPulseColors.sharpRed,
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: FretPulseColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: FretPulseColors.background,
      foregroundColor: FretPulseColors.textPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: FretPulseColors.textPrimary,
      ),
    ),
    cardTheme: CardThemeData(
      color: FretPulseColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: FretPulseColors.border, width: 1),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: FretPulseColors.amber,
      inactiveTrackColor: FretPulseColors.surfaceElevated,
      thumbColor: FretPulseColors.amberGlow,
      overlayColor: FretPulseColors.amber.withValues(alpha: 0.18),
      trackHeight: 6,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: FretPulseColors.surface,
      indicatorColor: FretPulseColors.amber.withValues(alpha: 0.18),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: FretPulseColors.amber,
          );
        }
        return const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: FretPulseColors.textSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const IconThemeData(color: FretPulseColors.amber, size: 26);
        }
        return const IconThemeData(color: FretPulseColors.textSecondary, size: 24);
      }),
    ),
  );
}
