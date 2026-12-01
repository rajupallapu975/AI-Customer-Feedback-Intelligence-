import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/ai_assistant/screens/ai_assistant_screen.dart';
import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/dashboard/screens/issue_investigation_screen.dart';
import '../../features/feedback/screens/feedback_screen.dart';
import '../../features/intelligence_hub/screens/intelligence_hub_screen.dart';
import '../../features/reports/screens/reports_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/upload/screens/upload_dataset_screen.dart';
import '../../shared/components/app_shell.dart';
import '../../shared/widgets/state_views.dart';
import '../constants/app_routes.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.upload,
    routes: [
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) {
          return AppShell(
            currentLocation: state.uri.toString(),
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: AppRoutes.upload,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const UploadDatasetScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const DashboardScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.issueInvestigation,
            pageBuilder: (context, state) {
              final name = state.uri.queryParameters['name'] ?? '';
              final kind = state.uri.queryParameters['kind'] ?? 'category';
              return _fadePage(
                state: state,
                child: IssueInvestigationScreen(
                  issueName: name,
                  kind: kind,
                ),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.feedback,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const FeedbackScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.assistant,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const AiAssistantScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.intelligence,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const IntelligenceHubScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.reports,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const ReportsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _fadePage(
              state: state,
              child: const SettingsScreen(),
            ),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: EmptyStateView(
            title: 'Page not found',
            message: 'The route "${state.uri}" does not exist in this workspace.',
            actionLabel: 'Back to Upload Dataset',
            onAction: () => context.go(AppRoutes.upload),
          ),
        ),
      ),
    ),
  );
});

CustomTransitionPage<void> _fadePage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 140),
    reverseTransitionDuration: const Duration(milliseconds: 100),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    },
  );
}
