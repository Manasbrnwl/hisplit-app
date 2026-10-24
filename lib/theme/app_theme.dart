import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light, HisplitColors.light);
  static ThemeData dark() => _build(Brightness.dark, HisplitColors.dark);

  static ThemeData _build(Brightness brightness, HisplitColors c) {
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final text = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: c.text,
      displayColor: c.text,
    );

    return base.copyWith(
      scaffoldBackgroundColor: c.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: c.brand,
        brightness: brightness,
        primary: c.brand,
        surface: c.surface,
        error: c.bad,
      ),
      textTheme: text.copyWith(
        // Two-tone headline ("Hello Riya, / ₹202 left for today.")
        headlineMedium: text.headlineMedium?.copyWith(
          fontSize: 31,
          height: 1.12,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.9,
        ),
        // Hero amounts
        displaySmall: text.displaySmall?.copyWith(
          fontSize: 42,
          height: 1.1,
          fontWeight: FontWeight.w600,
          letterSpacing: -1.5,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyLarge: text.bodyLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.15),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 15, height: 1.4, letterSpacing: 0),
        bodySmall: text.bodySmall?.copyWith(fontSize: 13, color: c.textSecondary, letterSpacing: 0),
        labelLarge: text.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0),
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      extensions: [c],
    );
  }
}
