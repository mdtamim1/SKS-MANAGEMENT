import 'package:material_ui/material_ui.dart';
import 'sks_tokens.dart';

abstract final class SksTheme {
  static const List<String> _fontFallback = ['NotoSansBengali', 'sans-serif'];

  static ThemeData light() {
    const baseScheme = ColorScheme.light(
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
      brightness: Brightness.light,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: SksColors.paper,
      fontFamily: 'Inter',
      fontFamilyFallback: _fontFallback,
      dividerColor: SksColors.border,
      dividerTheme: const DividerThemeData(color: SksColors.border, space: 1),
      cardTheme: CardThemeData(
        color: SksColors.surface,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          side: const BorderSide(color: SksColors.border, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: SksColors.surface,
        surfaceTintColor: const Color(0x00000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusLg),
          side: const BorderSide(color: SksColors.border, width: 1),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: SksColors.surface,
        surfaceTintColor: Color(0x00000000),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: SksColors.surface,
          foregroundColor: SksColors.textPrimary,
          selectedBackgroundColor: SksColors.inkNavy,
          selectedForegroundColor: const Color(0xFFFFFFFF),
          side: const BorderSide(color: SksColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SksColors.surface,
        labelStyle: const TextStyle(color: SksColors.textSecondary),
        hintStyle: const TextStyle(color: SksColors.textMuted),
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
    const baseScheme = ColorScheme.dark(
      primary: SksColors.brassDark,
      onPrimary: SksColors.charcoalInk,
      secondary: SksColors.brassDark,
      onSecondary: SksColors.charcoalInk,
      surface: SksColors.surfaceDark,
      onSurface: SksColors.textPrimaryDark,
      surfaceContainerHighest: SksColors.surfaceAltDark,
      error: SksColors.negativeDark,
      onError: SksColors.charcoalInk,
      outline: SksColors.borderDark,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: SksColors.paperDark,
      canvasColor: SksColors.surfaceDark,
      fontFamily: 'Inter',
      fontFamilyFallback: _fontFallback,
      dividerColor: SksColors.borderDark,
      dividerTheme: const DividerThemeData(color: SksColors.borderDark, space: 1),
      cardTheme: CardThemeData(
        color: SksColors.surfaceDark,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          side: const BorderSide(color: SksColors.borderDark, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: SksColors.surfaceDark,
        surfaceTintColor: const Color(0x00000000),
        titleTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: SksColors.textPrimaryDark,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: SksColors.textPrimaryDark,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusLg),
          side: const BorderSide(color: SksColors.borderDark, width: 1),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: SksColors.surfaceDark,
        surfaceTintColor: Color(0x00000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: SksColors.surfaceDark,
        surfaceTintColor: const Color(0x00000000),
        headerBackgroundColor: SksColors.sidebarDark,
        headerForegroundColor: SksColors.textPrimaryDark,
        dividerColor: SksColors.borderDark,
      ),
      listTileTheme: const ListTileThemeData(
        textColor: SksColors.textPrimaryDark,
        subtitleTextStyle: TextStyle(
          color: SksColors.textSecondaryDark,
          fontSize: 12.5,
        ),
        iconColor: SksColors.textSecondaryDark,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: SksColors.surfaceAltDark,
          foregroundColor: SksColors.textPrimaryDark,
          selectedBackgroundColor: SksColors.brassDark,
          selectedForegroundColor: SksColors.charcoalInk,
          side: const BorderSide(color: SksColors.borderDark),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: SksColors.surfaceAltDark,
        contentTextStyle: TextStyle(color: SksColors.textPrimaryDark),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(SksColors.surfaceAltDark),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SksColors.surfaceAltDark,
        labelStyle: const TextStyle(color: SksColors.textSecondaryDark),
        hintStyle: const TextStyle(color: SksColors.textMutedDark),
        prefixIconColor: SksColors.textSecondaryDark,
        suffixIconColor: SksColors.textSecondaryDark,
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          borderSide: const BorderSide(color: SksColors.negativeDark, width: 1.2),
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
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: SksColors.surfaceAltDark,
          foregroundColor: SksColors.textPrimaryDark,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: const BorderSide(color: SksColors.borderDark, width: 1),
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
      titleSmall: TextStyle(
        fontSize: 13.5,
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
