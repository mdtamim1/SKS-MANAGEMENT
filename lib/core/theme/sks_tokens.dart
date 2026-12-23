import 'package:material_ui/material_ui.dart';

/// Design tokens mirrored from Stitch DESIGN.md (Swiss-grid Executive Fintech ERP).
abstract final class SksColors {
  // Brand Authority
  static const Color inkNavy = Color(0xFF0F1B2D);
  static const Color charcoalInk = Color(0xFF0B1320);
  static const Color managerSlate = Color(0xFF1B314B);
  static const Color managerSteel = Color(0xFF4C6B8A);
  static const Color brass = Color(0xFF9A7B3F);
  static const Color brassDark = Color(0xFFC29F59);

  // Light Mode Surfaces & Borders
  static const Color paper = Color(0xFFF7F6F2);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF0EEE8);
  static const Color border = Color(0xFFD9D6CE);

  // Light Mode Text (WCAG AA+)
  static const Color textPrimary = Color(0xFF0F1B2D);
  static const Color textSecondary = Color(0xFF4A5568);
  static const Color textMuted = Color(0xFF5A6577);

  // Semantic Finance (Light)
  static const Color positive = Color(0xFF1F6F4A);
  static const Color positiveBg = Color(0xFFEBF5F0);
  static const Color negative = Color(0xFFA23B32);
  static const Color negativeBg = Color(0xFFFBECEB);
  static const Color warning = Color(0xFF9A6316);
  static const Color warningBg = Color(0xFFFDF4E6);

  // Dark Mode Executive Slate
  static const Color paperDark = Color(0xFF0A111C);
  static const Color sidebarDark = Color(0xFF0D1624);
  static const Color surfaceDark = Color(0xFF111D2E);
  static const Color surfaceAltDark = Color(0xFF17253A);
  static const Color borderDark = Color(0xFF24364F);
  static const Color textPrimaryDark = Color(0xFFF3F2EE);
  static const Color textSecondaryDark = Color(0xFFB8C3D1);
  static const Color textMutedDark = Color(0xFF8C9AB0);

  // Semantic Finance (Dark)
  static const Color positiveDark = Color(0xFF45C18A);
  static const Color positiveBgDark = Color(0xFF102B20);
  static const Color negativeDark = Color(0xFFF07B70);
  static const Color negativeBgDark = Color(0xFF31171A);
  static const Color warningDark = Color(0xFFF0B347);
  static const Color warningBgDark = Color(0xFF2D2212);
}

/// Adaptive theme-aware surface, border, text & semantic finance color accessor.
class SksPalette {
  const SksPalette._({
    required this.isDark,
    required this.paper,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentInk,
    required this.brass,
    required this.positive,
    required this.positiveBg,
    required this.negative,
    required this.negativeBg,
    required this.warning,
    required this.warningBg,
    required this.sidebarBg,
    required this.heroBg,
  });

  final bool isDark;
  final Color paper;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentInk;
  final Color brass;
  final Color positive;
  final Color positiveBg;
  final Color negative;
  final Color negativeBg;
  final Color warning;
  final Color warningBg;
  final Color sidebarBg;
  final Color heroBg;

  static SksPalette of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const SksPalette._(
        isDark: true,
        paper: SksColors.paperDark,
        surface: SksColors.surfaceDark,
        surfaceAlt: SksColors.surfaceAltDark,
        border: SksColors.borderDark,
        textPrimary: SksColors.textPrimaryDark,
        textSecondary: SksColors.textSecondaryDark,
        textMuted: SksColors.textMutedDark,
        accentInk: Color(0xFFE8EEF5),
        brass: SksColors.brassDark,
        positive: SksColors.positiveDark,
        positiveBg: SksColors.positiveBgDark,
        negative: SksColors.negativeDark,
        negativeBg: SksColors.negativeBgDark,
        warning: SksColors.warningDark,
        warningBg: SksColors.warningBgDark,
        sidebarBg: SksColors.sidebarDark,
        heroBg: Color(0xFF0E1B2E),
      );
    }
    return const SksPalette._(
      isDark: false,
      paper: SksColors.paper,
      surface: SksColors.surface,
      surfaceAlt: SksColors.surfaceAlt,
      border: SksColors.border,
      textPrimary: SksColors.textPrimary,
      textSecondary: SksColors.textSecondary,
      textMuted: SksColors.textMuted,
      accentInk: SksColors.inkNavy,
      brass: SksColors.brass,
      positive: SksColors.positive,
      positiveBg: SksColors.positiveBg,
      negative: SksColors.negative,
      negativeBg: SksColors.negativeBg,
      warning: SksColors.warning,
      warningBg: SksColors.warningBg,
      sidebarBg: SksColors.inkNavy,
      heroBg: SksColors.inkNavy,
    );
  }
}

abstract final class SksSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  static const double radiusSm = 4;
  static const double radiusMd = 6;
  static const double radiusLg = 8;
}
