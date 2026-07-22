import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum AppThemeMode { dark, light, amoled }

abstract final class AppColors {
  static const teal = Color(0xFF27C7A6);
  static const amber = Color(0xFFF2B84B);
  static const ink = Color(0xFF101513);
  static const charcoal = Color(0xFF171D1B);
  static const fog = Color(0xFFF3F6F5);
}

ThemeData buildAppTheme(AppThemeMode mode, Color accent) {
  final isLight = mode == AppThemeMode.light;
  final isAmoled = mode == AppThemeMode.amoled;
  final background = isLight ? AppColors.fog : (isAmoled ? Colors.black : AppColors.ink);
  final surface = isLight ? Colors.white : (isAmoled ? const Color(0xFF080A09) : AppColors.charcoal);
  final foreground = isLight ? const Color(0xFF18201D) : const Color(0xFFE9F0ED);
  final muted = isLight ? const Color(0xFF66706C) : const Color(0xFF93A19B);

  final scheme = ColorScheme(
    brightness: isLight ? Brightness.light : Brightness.dark,
    primary: accent,
    onPrimary: const Color(0xFF07120F),
    secondary: AppColors.amber,
    onSecondary: const Color(0xFF1E1504),
    error: const Color(0xFFE96363),
    onError: Colors.white,
    surface: surface,
    onSurface: foreground,
  );

  final textTheme = GoogleFonts.interTextTheme(isLight ? ThemeData.light().textTheme : ThemeData.dark().textTheme)
      .apply(bodyColor: foreground, displayColor: foreground);

  return ThemeData(
    useMaterial3: true,
    brightness: scheme.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    fontFamily: GoogleFonts.inter().fontFamily,
    textTheme: textTheme.copyWith(
      displaySmall: textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.2),
      headlineMedium: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.7),
      titleLarge: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: textTheme.bodyMedium?.copyWith(height: 1.5),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: foreground.withValues(alpha: .07)),
      ),
    ),
    dividerTheme: DividerThemeData(color: foreground.withValues(alpha: .08), thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: foreground.withValues(alpha: .05),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: accent)),
      hintStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: foreground, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(color: background, fontSize: 12),
      waitDuration: const Duration(milliseconds: 400),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      inactiveTrackColor: foreground.withValues(alpha: .15),
      thumbColor: accent,
      overlayColor: accent.withValues(alpha: .14),
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: accent.withValues(alpha: .14),
      selectedIconTheme: IconThemeData(color: accent),
      selectedLabelTextStyle: TextStyle(color: foreground, fontWeight: FontWeight.w600),
      unselectedIconTheme: IconThemeData(color: muted),
      unselectedLabelTextStyle: TextStyle(color: muted),
    ),
  );
}
