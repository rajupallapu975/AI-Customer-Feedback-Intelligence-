import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/feedback_enums.dart';
import '../../providers/filter_providers.dart';
import '../../providers/theme_and_shell_providers.dart';

/// Persistent top navigation bar displaying page title,
/// date range selector, notifications popover, and profile avatar menu.
class AppTopBar extends ConsumerStatefulWidget {
  const AppTopBar({
    super.key,
    required this.pageTitle,
    required this.showMenuButton,
    required this.onMenuTap,
  });

  final String pageTitle;
  final bool showMenuButton;
  final VoidCallback onMenuTap;

  @override
  ConsumerState<AppTopBar> createState() => _AppTopBarState();
}

class _AppTopBarState extends ConsumerState<AppTopBar> {
  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final dateRange = ref.watch(dateRangeProvider);
    final notificationsAsync = ref.watch(notificationsProvider);
    final notifications = notificationsAsync.value ?? const [];
    final unreadCount = notifications.where((n) => n.isUnread).length;
    final settings = ref.watch(settingsProvider);
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final initials = settings.profileName
        .split(' ')
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();
    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth;
        final isCompact = barWidth < 740;
        final isVeryNarrow = barWidth < 480;

        return Container(
          height: AppSpacing.topBarHeight,
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? AppSpacing.md : AppSpacing.xl,
          ),
          decoration: BoxDecoration(
            color: semantic.surface,
            border: Border(
              bottom: BorderSide(color: semantic.border),
            ),
          ),
          child: Row(
            children: [
              if (widget.showMenuButton) ...[
                IconButton(
                  tooltip: 'Open navigation',
                  onPressed: widget.onMenuTap,
                  icon: const Icon(LucideIcons.menu, size: 20),
                ),
                const SizedBox(width: 6),
              ] else if (collapsed) ...[
                IconButton(
                  tooltip: 'Expand sidebar',
                  onPressed: () {
                    ref.read(sidebarCollapsedProvider.notifier).toggle();
                  },
                  icon: Icon(
                    LucideIcons.panelLeftOpen,
                    size: 18,
                    color: semantic.textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                flex: isCompact ? 1 : 0,
                child: Text(
                  widget.pageTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const Spacer(),
              _DateRangeDropdown(
                selected: dateRange,
                compact: isVeryNarrow,
                onSelected: (preset) {
                  ref.read(dateRangeProvider.notifier).select(preset);
                },
              ),
              const SizedBox(width: 6),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () => _showNotificationsDialog(context),
                    icon: const Icon(LucideIcons.bell, size: 19),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              PopupMenuButton<String>(
                tooltip: 'Account menu',
                offset: const Offset(0, 44),
                onSelected: (value) {
                  if (value == 'settings') {
                    context.go(AppRoutes.settings);
                  } else if (value == 'theme') {
                    ref
                        .read(settingsProvider.notifier)
                        .toggleDarkMode(!settings.isDarkMode);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    enabled: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings.profileName,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          settings.profileEmail,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'theme',
                    child: Row(
                      children: [
                        Icon(
                          settings.isDarkMode
                              ? LucideIcons.sun
                              : LucideIcons.moon,
                          size: 16,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          settings.isDarkMode
                              ? 'Switch to Light'
                              : 'Switch to Dark',
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'settings',
                    child: Row(
                      children: [
                        Icon(LucideIcons.settings, size: 16),
                        SizedBox(width: 10),
                        Text('Workspace Settings'),
                      ],
                    ),
                  ),
                ],
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: semantic.primarySoft,
                  child: Text(
                    initials.isEmpty ? 'JM' : initials,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showNotificationsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Consumer(
          builder: (context, ref, _) {
            final items = ref.watch(notificationsProvider).value ?? const [];
            final semantic = context.semanticColors;
            return Dialog(
              insetPadding: const EdgeInsets.all(AppSpacing.md),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Notifications',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          if (items.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                ref
                                    .read(notificationsProvider.notifier)
                                    .markAllRead();
                              },
                              child: const Text('Mark all read'),
                            ),
                          IconButton(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(LucideIcons.x, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Text(
                            'No dataset alerts yet. Upload a feedback dataset to generate live NLP alerts.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      for (final item in items) ...[
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            ref
                                .read(notificationsProvider.notifier)
                                .markRead(item.id);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: item.isUnread
                                  ? semantic.primarySoft.withValues(alpha: 0.45)
                                  : semantic.surfaceMuted,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: semantic.border),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  item.severity == 'critical'
                                      ? LucideIcons.alertTriangle
                                      : LucideIcons.sparkles,
                                  size: 16,
                                  color: item.severity == 'critical'
                                      ? AppColors.negative
                                      : AppColors.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.title,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                          ),
                                          Text(
                                            item.timeLabel,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        item.description,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _DateRangeDropdown extends StatelessWidget {
  const _DateRangeDropdown({
    required this.selected,
    required this.compact,
    required this.onSelected,
  });

  final DateRangePreset selected;
  final bool compact;
  final ValueChanged<DateRangePreset> onSelected;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;

    return PopupMenuButton<DateRangePreset>(
      tooltip: 'Filter date range',
      initialValue: selected,
      offset: const Offset(0, 42),
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final preset in DateRangePreset.values)
          PopupMenuItem<DateRangePreset>(
            value: preset,
            child: Row(
              children: [
                Icon(
                  LucideIcons.check,
                  size: 15,
                  color: preset == selected
                      ? AppColors.primary
                      : Colors.transparent,
                ),
                const SizedBox(width: 8),
                Text(preset.label),
              ],
            ),
          ),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 11,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: semantic.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: semantic.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.calendar,
              size: 14,
              color: semantic.textSecondary,
            ),
            if (!compact) ...[
              const SizedBox(width: 7),
              Text(
                selected.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: semantic.textPrimary,
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(
              LucideIcons.chevronDown,
              size: 14,
              color: semantic.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
