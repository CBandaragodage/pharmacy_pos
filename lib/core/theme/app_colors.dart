import 'package:flutter/material.dart';

/// Semantic color palette for the Pharmacy POS & Inventory Management System.
abstract final class AppColors {
  // Brand colors
  static const Color primary = Color.fromARGB(255, 88, 54, 238);
  static const Color primaryDark = Color.fromARGB(255, 14, 11, 110);
  static const Color primaryLight = Color(0xFFE6F6F3);

  // Light surface & text tokens
  static const Color background = Color(0xFFF6F9F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color text = Color(0xFF1B2B2A);
  static const Color muted = Color(0xFF6B7C7A);
  static const Color border = Color(0xFFE2ECEA);

  // Dark surface & text tokens
  static const Color darkBackground = Color(0xFF0E1716);
  static const Color darkSurface = Color(0xFF162422);
  static const Color darkSurfaceElevated = Color(0xFF1D2F2D);
  static const Color darkText = Color(0xFFE9F2F1);
  static const Color darkMuted = Color(0xFF96AAA7);
  static const Color darkBorder = Color(0xFF273D3A);

  // Status colors
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerLight = Color(0xFFFEE2E2);
  static const Color success = Color(0xFF2E9E5B);
  static const Color successLight = Color(0xFFE6F7ED);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color info = Color(0xFF0284C7);
  static const Color infoLight = Color(0xFFE0F2FE);
}
