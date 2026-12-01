import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_routes.dart';
import '../../core/utils/responsive.dart';
import 'app_sidebar.dart';
import 'app_top_bar.dart';

/// Responsive application shell wrapping all routed pages.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.currentLocation,
    required this.child,
  });

  final String currentLocation;
  final Widget child;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final screenType = Responsive.of(context);
    final isMobile = screenType == ScreenType.mobile;
    final destination = destinationForLocation(widget.currentLocation);
    final hideGlobalTopBar = destination.path == AppRoutes.upload ||
        destination.path == AppRoutes.feedback;

    return Scaffold(
      key: _scaffoldKey,
      drawer: isMobile
          ? Drawer(
              child: AppSidebar(
                currentLocation: widget.currentLocation,
                isDrawer: true,
              ),
            )
          : null,
      body: Row(
        children: [
          if (!isMobile)
            AppSidebar(currentLocation: widget.currentLocation),
          Expanded(
            child: Column(
              children: [
                if (!hideGlobalTopBar)
                  AppTopBar(
                    pageTitle: destination.pageTitle,
                    showMenuButton: isMobile,
                    onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
                  )
                else if (isMobile)
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Open navigation',
                          onPressed: () =>
                              _scaffoldKey.currentState?.openDrawer(),
                          icon: const Icon(LucideIcons.menu, size: 20),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: widget.child,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
