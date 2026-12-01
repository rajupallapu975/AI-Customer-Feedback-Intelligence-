import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/dataset_models.dart';
import '../../data/models/workspace_models.dart';
import '../../providers/theme_and_shell_providers.dart';
import '../../providers/workspace_providers.dart';

/// Persistent collapsible left sidebar for desktop/tablet and drawer content for mobile.
class AppSidebar extends ConsumerWidget {
  const AppSidebar({
    super.key,
    required this.currentLocation,
    this.isDrawer = false,
  });

  final String currentLocation;
  final bool isDrawer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed =
        isDrawer ? false : ref.watch(sidebarCollapsedProvider);
    final settings = ref.watch(settingsProvider);
    final semantic = context.semanticColors;

    final targetWidth = collapsed
        ? AppSpacing.sidebarCollapsedWidth
        : AppSpacing.sidebarExpandedWidth;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: isDrawer ? 268 : targetWidth,
      decoration: BoxDecoration(
        color: semantic.surface,
        border: Border(
          right: BorderSide(color: semantic.border),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Guard against transient overflow while AnimatedContainer animates width.
          final showExpanded = constraints.maxWidth >= 242;

          return SafeArea(
            child: Column(
              children: [
                _SidebarHeader(
                  showExpanded: showExpanded,
                  collapsed: collapsed,
                  isDrawer: isDrawer,
                  onToggleCollapse: () {
                    ref.read(sidebarCollapsedProvider.notifier).toggle();
                  },
                ),
                Divider(height: 1, color: semantic.border),
                const SizedBox(height: AppSpacing.xs),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.xxs,
                    ),
                    children: [
                      if (showExpanded)
                        _WorkspaceSwitcherCard(ref: ref),
                      if (showExpanded)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                          child: Text(
                            'INTELLIGENCE',
                            style:
                                Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: semantic.textMuted,
                                      letterSpacing: 0.8,
                                      fontWeight: FontWeight.w600,
                                    ),
                          ),
                        ),
                      for (final dest in appNavDestinations)
                        _SidebarNavTile(
                          destination: dest,
                          selected: currentLocation == dest.path ||
                              currentLocation.startsWith('${dest.path}?'),
                          showExpanded: showExpanded,
                          onTap: () {
                            if (isDrawer) {
                              Navigator.of(context).pop();
                            }
                            context.go(dest.path);
                          },
                        ),
                    ],
                  ),
                ),
                Divider(height: 1, color: semantic.border),
                _SidebarProfileFooter(
                  showExpanded: showExpanded,
                  name: settings.profileName,
                  workspace: settings.workspaceName,
                  onTap: () {
                    if (isDrawer) {
                      Navigator.of(context).pop();
                    }
                    context.go(AppRoutes.settings);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader({
    required this.showExpanded,
    required this.collapsed,
    required this.isDrawer,
    required this.onToggleCollapse,
  });

  final bool showExpanded;
  final bool collapsed;
  final bool isDrawer;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;

    return SizedBox(
      height: AppSpacing.topBarHeight,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: showExpanded ? 14 : 10,
        ),
        child: Row(
          mainAxisAlignment: showExpanded
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.center,
          children: [
            if (showExpanded) ...[
              Expanded(
                child: Row(
                  children: [
                    _BrandLogoMark(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Feedback',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                              color: semantic.textPrimary,
                            ),
                          ),
                          Text(
                            'Intelligence',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!isDrawer)
                IconButton(
                  tooltip: 'Collapse sidebar',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleCollapse,
                  icon: Icon(
                    LucideIcons.panelLeftClose,
                    size: 17,
                    color: semantic.textMuted,
                  ),
                ),
            ] else ...[
              IconButton(
                tooltip: 'Expand sidebar',
                onPressed: onToggleCollapse,
                icon: _BrandLogoMark(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrandLogoMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(
        LucideIcons.sparkles,
        color: Colors.white,
        size: 17,
      ),
    );
  }
}

class _SidebarNavTile extends StatelessWidget {
  const _SidebarNavTile({
    required this.destination,
    required this.selected,
    required this.showExpanded,
    required this.onTap,
  });

  final NavDestination destination;
  final bool selected;
  final bool showExpanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final fgColor = selected ? AppColors.primary : semantic.textSecondary;
    final bgColor = selected ? semantic.primarySoft : Colors.transparent;

    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(
              horizontal: showExpanded ? 11 : 0,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? AppColors.primary.withValues(alpha: 0.22)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: showExpanded
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Icon(destination.icon, size: 18, color: fgColor),
                if (showExpanded) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected
                            ? semantic.textPrimary
                            : semantic.textSecondary,
                      ),
                    ),
                  ),
                  if (destination.badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        destination.badgeText!,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (showExpanded) return tile;
    return Tooltip(
      message: destination.label,
      waitDuration: const Duration(milliseconds: 250),
      child: tile,
    );
  }
}

class _SidebarProfileFooter extends StatelessWidget {
  const _SidebarProfileFooter({
    required this.showExpanded,
    required this.name,
    required this.workspace,
    required this.onTap,
  });

  final bool showExpanded;
  final String name;
  final String workspace;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final initials = name
        .split(' ')
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: showExpanded ? 12 : 8,
          vertical: 12,
        ),
        child: Row(
          mainAxisAlignment:
              showExpanded ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: semantic.primarySoft,
              child: Text(
                initials.isEmpty ? 'JM' : initials,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
            if (showExpanded) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: semantic.textPrimary,
                      ),
                    ),
                    Text(
                      workspace,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: semantic.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 15,
                color: semantic.textMuted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WorkspaceSwitcherCard extends StatelessWidget {
  const _WorkspaceSwitcherCard({required this.ref});

  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final activeId = ref.watch(activeWorkspaceIdProvider);
    final workspaces =
        ref.watch(workspacesProvider).asData?.value ?? const <SellerWorkspace>[];
    final datasets =
        ref.watch(workspaceDatasetsProvider).asData?.value ?? const <DatasetInfo>[];

    SellerWorkspace? activeWs;
    for (final ws in workspaces) {
      if (ws.id == activeId) {
        activeWs = ws;
        break;
      }
    }
    activeWs ??= workspaces.isNotEmpty
        ? workspaces.first
        : const SellerWorkspace(
            id: 'ws-default',
            name: 'Default Workspace',
            slug: 'default-workspace',
            defaultDomain: 'General',
            defaultSubdomain: 'Customer Feedback',
          );

    DatasetInfo? activeDs;
    for (final ds in datasets) {
      if (ds.isActive) {
        activeDs = ds;
        break;
      }
    }
    activeDs ??= datasets.isNotEmpty ? datasets.first : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(4, 2, 4, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: semantic.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: semantic.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.briefcase, size: 13, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'WORKSPACE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        letterSpacing: 0.7,
                        fontWeight: FontWeight.w700,
                        color: semantic.textMuted,
                      ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Workspace actions',
                padding: EdgeInsets.zero,
                icon: Icon(
                  LucideIcons.ellipsis,
                  size: 15,
                  color: semantic.textSecondary,
                ),
                onSelected: (action) async {
                  if (action == 'create') {
                    await _showCreateWorkspaceDialog(context);
                  } else if (action == 'rename') {
                    await _showRenameWorkspaceDialog(context, activeWs!.name);
                  } else if (action == 'delete') {
                    await _showDeleteWorkspaceDialog(context, activeWs!);
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'create',
                    child: Text('New workspace'),
                  ),
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Rename workspace'),
                  ),
                  if (activeWs!.id != 'ws-default')
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete workspace'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (workspaces.length <= 1)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _showCreateWorkspaceDialog(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        activeWs.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: semantic.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      LucideIcons.plus,
                      size: 13,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            )
          else
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                isDense: true,
                value: workspaces.any((w) => w.id == activeWs!.id)
                    ? activeWs.id
                    : workspaces.first.id,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: semantic.textPrimary,
                ),
                items: [
                  for (final ws in workspaces)
                    DropdownMenuItem<String>(
                      value: ws.id,
                      child: Text(
                        ws.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    ref.read(workspacesProvider.notifier).switchWorkspace(value);
                  }
                },
              ),
            ),
          const SizedBox(height: 2),
          Text(
            '${activeWs.defaultDomain} • ${activeWs.totalRecords} reviews',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: semantic.textMuted),
          ),
          if (datasets.length > 1 && activeDs != null) ...[
            const SizedBox(height: 6),
            Divider(height: 1, color: semantic.border),
            const SizedBox(height: 6),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                isDense: true,
                value: activeDs.id,
                style: TextStyle(
                  fontSize: 11.5,
                  color: semantic.textSecondary,
                ),
                items: [
                  for (final ds in datasets)
                    DropdownMenuItem<String>(
                      value: ds.id,
                      child: Text(
                        '${ds.filename} (${ds.rowCount})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (dsId) {
                  if (dsId != null) {
                    ref
                        .read(workspacesProvider.notifier)
                        .activateDataset(dsId);
                  }
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showCreateWorkspaceDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final domainCtrl = TextEditingController(text: 'General');
    final subdomainCtrl = TextEditingController(text: 'Customer Feedback');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Seller Workspace'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Workspace Name',
                hintText: 'e.g. Bistro Italiano or NovaPhone',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: domainCtrl,
              decoration: const InputDecoration(
                labelText: 'Business Domain',
                hintText: 'e.g. Restaurant, E-Commerce, SaaS',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: subdomainCtrl,
              decoration: const InputDecoration(
                labelText: 'Subdomain',
                hintText: 'e.g. Fine Dining, Smartphones, B2B SaaS',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (confirmed == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(workspacesProvider.notifier).createWorkspace(
            name: nameCtrl.text.trim(),
            domain: domainCtrl.text.trim().isEmpty
                ? 'General'
                : domainCtrl.text.trim(),
            subdomain: subdomainCtrl.text.trim().isEmpty
                ? 'Customer Feedback'
                : subdomainCtrl.text.trim(),
          );
    }
    nameCtrl.dispose();
    domainCtrl.dispose();
    subdomainCtrl.dispose();
  }

  Future<void> _showRenameWorkspaceDialog(
    BuildContext context,
    String currentName,
  ) async {
    final ctrl = TextEditingController(text: currentName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Workspace'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Workspace Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (confirmed == true && ctrl.text.trim().isNotEmpty) {
      await ref
          .read(workspacesProvider.notifier)
          .renameActiveWorkspace(ctrl.text.trim());
    }
    ctrl.dispose();
  }

  Future<void> _showDeleteWorkspaceDialog(
    BuildContext context,
    SellerWorkspace workspace,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Workspace?'),
        content: Text(
          'Delete "${workspace.name}" and all its isolated datasets, ML models, chat threads, and playbook rules?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.negative),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(workspacesProvider.notifier)
          .deleteWorkspaceById(workspace.id);
    }
  }
}
