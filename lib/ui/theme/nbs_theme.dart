import 'package:flutter/material.dart';

class NbsTheme {
  static const Color bgDark = Color(0xFF181B22);
  static const Color surface = Color(0xFF212631);
  static const Color surfaceAlt = Color(0xFF282E3C);
  static const Color border = Color(0xFF353D4F);
  static const Color accent = Color(0xFF42A5F5);
  static const Color accentGreen = Color(0xFF26A69A);
  static const Color playhead = Color(0xFFFFCA28);
  static const Color outOfRangeRed = Color(0xFFFF5252);
  static const Color selectionFill = Color(0x5542A5F5);
  static const Color selectionStroke = Color(0xFF90CAF9);

  static ThemeData darkTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      primaryColor: accent,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        secondary: accentGreen,
        surface: surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        elevation: 0,
        toolbarHeight: 46,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerColor: border,
      sliderTheme: const SliderThemeData(
        activeTrackColor: accent,
        thumbColor: accent,
        inactiveTrackColor: border,
      ),
      useMaterial3: true,
    );
  }
}
