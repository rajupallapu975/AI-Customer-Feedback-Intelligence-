import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Route paths for all application pages.
class AppRoutes {
  const AppRoutes._();

  static const String upload = '/upload';
  static const String dashboard = '/dashboard';
  static const String issueInvestigation = '/issue';
  static const String feedback = '/feedback';
  static const String assistant = '/assistant';
  static const String intelligence = '/intelligence';
  static const String reports = '/reports';
  static const String settings = '/settings';
}

/// Metadata describing a primary navigation destination.
class NavDestination {
  const NavDestination({
    required this.path,
    required this.label,
    required this.pageTitle,
    required this.icon,
    this.badgeText,
  });

  final String path;
  final String label;
  final String pageTitle;
  final IconData icon;
  final String? badgeText;
}

/// Primary sidebar and drawer navigation items in display order.
/// Upload Dataset appears first as the entry point for processing customer feedback.
const List<NavDestination> appNavDestinations = [
  NavDestination(
    path: AppRoutes.upload,
    label: 'Upload Dataset',
    pageTitle: 'Upload Dataset',
    icon: LucideIcons.upload,
  ),
  NavDestination(
    path: AppRoutes.dashboard,
    label: 'Dashboard',
    pageTitle: 'Dashboard',
    icon: LucideIcons.layoutDashboard,
  ),
  NavDestination(
    path: AppRoutes.feedback,
    label: 'Feedback',
    pageTitle: 'Feedback Management',
    icon: LucideIcons.messageSquareText,
  ),
  NavDestination(
    path: AppRoutes.assistant,
    label: 'AI Assistant',
    pageTitle: 'AI Assistant',
    icon: LucideIcons.bot,
  ),
  NavDestination(
    path: AppRoutes.intelligence,
    label: 'Playbook & ML',
    pageTitle: 'Business Playbook & ML Lab',
    icon: LucideIcons.slidersHorizontal,
  ),
  NavDestination(
    path: AppRoutes.reports,
    label: 'Reports',
    pageTitle: 'Reports',
    icon: LucideIcons.fileText,
  ),
  NavDestination(
    path: AppRoutes.settings,
    label: 'Settings',
    pageTitle: 'Settings',
    icon: LucideIcons.settings,
  ),
];

NavDestination destinationForLocation(String location) {
  if (location == AppRoutes.issueInvestigation ||
      location.startsWith('${AppRoutes.issueInvestigation}?')) {
    return appNavDestinations.firstWhere(
      (d) => d.path == AppRoutes.dashboard,
    );
  }
  for (final dest in appNavDestinations) {
    if (location == dest.path || location.startsWith('${dest.path}?')) {
      return dest;
    }
  }
  return appNavDestinations.first;
}
