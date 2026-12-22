import 'package:flutter/widgets.dart';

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

  // Semantic Finance
  static const Color positive = Color(0xFF1F6F4A);
  static const Color positiveBg = Color(0xFFEBF5F0);
  static const Color negative = Color(0xFFA23B32);
  static const Color negativeBg = Color(0xFFFBECEB);
  static const Color warning = Color(0xFF9A6316);
  static const Color warningBg = Color(0xFFFDF4E6);

  // Dark Mode Executive Slate
  static const Color paperDark = Color(0xFF0A111C);
  static const Color surfaceDark = Color(0xFF111D2E);
  static const Color surfaceAltDark = Color(0xFF18273D);
  static const Color borderDark = Color(0xFF24364F);
  static const Color textPrimaryDark = Color(0xFFF3F2EE);
  static const Color textSecondaryDark = Color(0xFFB4BECA);
  static const Color positiveDark = Color(0xFF3EA876);
  static const Color negativeDark = Color(0xFFE06C62);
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
