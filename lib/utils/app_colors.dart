import 'package:flutter/material.dart';

/// Official UI color system for New Yummy.
/// Do NOT hardcode colors in widgets. Always reference AppColors.
class AppColors {
  // Brand
  static const Color primary = Color(0xFFF97316);
  static const Color secondary = Color(0xFFF59E0B);
  static const Color primaryDark = Color(0xFFEA580C);
  static const Color primaryLight = Color(0xFFFFEDD5);

  // Background & Surfaces
  static const Color background = Color(0xFFFFF7ED);
  static const Color white = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color card = Color(0xFFFFFFFF);
  static const Color lightBackground = Color(0xFFF8FAFC);

  // Text
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF374151);
  static const Color textMuted = Color(0xFF6B7280);

  // Border
  static const Color border = Color(0xFFE5E7EB);
  static const Color inputBorder = Color(0xFFD1D5DB);

  // Status
  static const Color success = Color(0xFF16A34A);
  static const Color successLight = Color(0xFFE8F5E9);
  static const Color error = Color(0xFFDC2626);
  static const Color errorLight = Color(0xFFFFEBEE);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFFF3E0);
  static const Color info = Color(0xFF2563EB);
  static const Color infoLight = Color(0xFFEBF5FF);

  // Disabled
  static const Color disabledBackground = Color(0xFFE5E7EB);
  static const Color disabledText = Color(0xFF9CA3AF);
}
