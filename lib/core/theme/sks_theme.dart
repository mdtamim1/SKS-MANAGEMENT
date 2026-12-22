import 'package:material_ui/material_ui.dart';
import 'sks_tokens.dart';

abstract final class SksTheme {
  static const List<String> _fontFallback = ['NotoSansBengali', 'sans-serif'];

  static ThemeData light() {
    final baseScheme = const ColorScheme.light(
      primary: SksColors.inkNavy,
      onPrimary: Color(0xFFFFFFFF),
      secondary: SksColors.brass,
      onSecondary: Color(0xFFFFFFFF),
      surface: SksColors.surface,
      onSurface: SksColors.textPrimary,
      error: SksColors.negative,
      onError: Color(0xFFFFFFFF),
      outline: SksColors.border,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: SksColors.paper,
      fontFamily: 'Inter',
      fontFamilyFallback: _fontFallback,
      dividerColor: SksColors.border,
      cardTheme: CardThemeData(
        color: SksColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          side: const BorderSide(color: SksColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SksColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.inkNavy, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.negative, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SksColors.inkNavy,
          foregroundColor: const Color(0xFFFFFFFF),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: SksColors.surface,
          foregroundColor: SksColors.textPrimary,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: const BorderSide(color: SksColors.border, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      textTheme: _textTheme(SksColors.textPrimary, SksColors.textSecondary),
    );
  }

  static ThemeData dark() {
    final baseScheme = const ColorScheme.dark(
      primary: SksColors.brassDark,
      onPrimary: SksColors.charcoalInk,
      secondary: SksColors.brassDark,
      onSecondary: SksColors.charcoalInk,
      surface: SksColors.surfaceDark,
      onSurface: SksColors.textPrimaryDark,
      error: SksColors.negativeDark,
      onError: SksColors.charcoalInk,
      outline: SksColors.borderDark,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: SksColors.paperDark,
      fontFamily: 'Inter',
      fontFamilyFallback: _fontFallback,
      dividerColor: SksColors.borderDark,
      cardTheme: CardThemeData(
        color: SksColors.surfaceDark,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          side: const BorderSide(color: SksColors.borderDark, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SksColors.surfaceAltDark,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.borderDark, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.borderDark, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.brassDark, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SksColors.brassDark,
          foregroundColor: SksColors.charcoalInk,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: SksColors.surfaceDark,
          foregroundColor: SksColors.textPrimaryDark,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: const BorderSide(color: SksColors.borderDark, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          ),
        ),
      ),
      textTheme: _textTheme(SksColors.textPrimaryDark, SksColors.textSecondaryDark),
    );
  }

  static TextTheme _textTheme(Color primary, Color secondary) {
    const tabular = [FontFeature.tabularFigures(), FontFeature.liningFigures()];
    return TextTheme(
      headlineMedium: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: primary,
        letterSpacing: -0.3,
        fontFeatures: tabular,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: primary,
        fontFeatures: tabular,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: primary,
        fontFeatures: tabular,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: primary,
        fontFeatures: tabular,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: secondary,
        fontFeatures: tabular,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: secondary,
        letterSpacing: 0.3,
        fontFeatures: tabular,
      ),
    );
  }
}
