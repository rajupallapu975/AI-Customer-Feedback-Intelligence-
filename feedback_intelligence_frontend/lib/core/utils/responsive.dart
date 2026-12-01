import 'package:flutter/material.dart';

import '../constants/app_spacing.dart';

enum ScreenType { mobile, tablet, desktop }

class Responsive {
  const Responsive._();

  static ScreenType of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return fromWidth(width);
  }

  static ScreenType fromWidth(double width) {
    if (width < AppSpacing.mobileBreakpoint) return ScreenType.mobile;
    if (width < AppSpacing.desktopBreakpoint) return ScreenType.tablet;
    return ScreenType.desktop;
  }

  static bool isMobile(BuildContext context) =>
      of(context) == ScreenType.mobile;

  static bool isTablet(BuildContext context) =>
      of(context) == ScreenType.tablet;

  static bool isDesktop(BuildContext context) =>
      of(context) == ScreenType.desktop;

  static EdgeInsets pagePadding(BuildContext context) {
    return switch (of(context)) {
      ScreenType.mobile => const EdgeInsets.all(AppSpacing.md),
      ScreenType.tablet => const EdgeInsets.all(AppSpacing.lg),
      ScreenType.desktop => const EdgeInsets.all(AppSpacing.xl),
    };
  }
}
