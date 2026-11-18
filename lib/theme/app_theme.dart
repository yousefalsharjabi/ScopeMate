import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Palette inspired by H&E staining: hematoxylin (blue-purple) + eosin (pink).
class AppColors {
  static const hematoxylin = Color(0xFF4A3F9F);
  static const hematoxylinDark = Color(0xFF2E2670);
  static const eosin = Color(0xFFD6577F);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.hematoxylin,
    brightness: brightness,
  ).copyWith(tertiary: AppColors.eosin);

  final base = ThemeData(
      useMaterial3: true, colorScheme: scheme, brightness: brightness);
  final text = GoogleFonts.cairoTextTheme(base.textTheme);

  final buttonShape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final buttonText = text.titleSmall?.copyWith(fontWeight: FontWeight.w700);

  return base.copyWith(
    scaffoldBackgroundColor:
        dark ? const Color(0xFF110F1B) : const Color(0xFFF5F4FA),
    textTheme: text,
    primaryTextTheme: GoogleFonts.cairoTextTheme(base.primaryTextTheme),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 70,
      backgroundColor: scheme.surfaceContainerLowest,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        textStyle: text.labelLarge,
      ),
    ),
  );
}
