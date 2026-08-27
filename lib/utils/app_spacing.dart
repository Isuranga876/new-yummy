import 'package:flutter/material.dart';

/// Centralized spacing system for consistent layout and padding.
class AppSpacing {
  /// 4.0
  static const double xs = 4.0;

  /// 8.0
  static const double sm = 8.0;

  /// 12.0
  static const double mdSm = 12.0;

  /// 16.0
  static const double md = 16.0;

  /// 20.0
  static const double mdLg = 20.0;

  /// 24.0
  static const double lg = 24.0;

  /// 32.0
  static const double xl = 32.0;

  /// 48.0
  static const double xxl = 48.0;
}

/// Centralized border radius values for cards, buttons, fields, and dialogs.
class AppRadius {
  /// 4.0
  static const double xs = 4.0;

  /// 8.0
  static const double sm = 8.0;

  /// 12.0
  static const double md = 12.0;

  /// 16.0
  static const double lg = 16.0;

  /// 24.0
  static const double xl = 24.0;

  /// 999.0 (Pill / Circular)
  static const double full = 999.0;

  // BorderRadius shortcuts
  static final BorderRadius radiusSm = BorderRadius.circular(sm);
  static final BorderRadius radiusMd = BorderRadius.circular(md);
  static final BorderRadius radiusLg = BorderRadius.circular(lg);
  static final BorderRadius radiusXl = BorderRadius.circular(xl);
  static final BorderRadius radiusFull = BorderRadius.circular(full);
}
