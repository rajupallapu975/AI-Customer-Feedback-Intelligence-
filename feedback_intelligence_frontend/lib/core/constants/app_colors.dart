import 'package:flutter/material.dart';

/// Core color palette inspired by Linear, Mixpanel, and Enterpret.
class AppColors {
  const AppColors._();

  // Brand accents (Purple & Blue)
  static const Color primary = Color(0xFF5B4CE6);
  static const Color primaryHover = Color(0xFF4C3DD4);
  static const Color primarySoft = Color(0xFFEEECFD);
  static const Color primaryBorder = Color(0xFFC7C0FA);

  static const Color secondary = Color(0xFF2563EB);
  static const Color secondarySoft = Color(0xFFEFF6FF);

  // Light surfaces
  static const Color lightBackground = Color(0xFFF7F8FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceMuted = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightBorderStrong = Color(0xFFCBD5E1);

  // Dark surfaces (optional appearance toggle)
  static const Color darkBackground = Color(0xFF0B1020);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurfaceMuted = Color(0xFF1E293B);
  static const Color darkBorder = Color(0xFF243045);
  static const Color darkBorderStrong = Color(0xFF334155);

  // Typography (Dark Navy hierarchy)
  static const Color navy900 = Color(0xFF0F172A);
  static const Color navy800 = Color(0xFF1E293B);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate400 = Color(0xFF94A3B8);

  // Dark mode text
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFFCBD5E1);
  static const Color darkTextMuted = Color(0xFF94A3B8);

  // Semantic colors
  static const Color positive = Color(0xFF10B981);
  static const Color positiveText = Color(0xFF047857);
  static const Color positiveSoft = Color(0xFFECFDF5);
  static const Color positiveSoftDark = Color(0xFF064E3B);

  static const Color negative = Color(0xFFEF4444);
  static const Color negativeText = Color(0xFFB91C1C);
  static const Color negativeSoft = Color(0xFFFEF2F2);
  static const Color negativeSoftDark = Color(0xFF7F1D1D);

  static const Color neutral = Color(0xFF64748B);
  static const Color neutralText = Color(0xFF334155);
  static const Color neutralSoft = Color(0xFFF1F5F9);
  static const Color neutralSoftDark = Color(0xFF1E293B);

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningText = Color(0xFFB45309);
  static const Color warningSoft = Color(0xFFFFFBEB);
  static const Color warningSoftDark = Color(0xFF78350F);

  static const Color info = Color(0xFF0EA5E9);
  static const Color infoSoft = Color(0xFFF0F9FF);
}
