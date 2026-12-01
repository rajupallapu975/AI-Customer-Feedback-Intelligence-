import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/feedback_item.dart';
import '../../../providers/feedback_providers.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/csv_upload_dialog.dart';
import '../widgets/feedback_filter_bar.dart';
import '../widgets/feedback_investigation_drawer.dart';
import '../widgets/feedback_stats_row.dart';
import '../widgets/feedback_table.dart';

/// Dedicated customer feedback investigation workspace featuring interactive
/// sentiment statistics, full-text search & filtering, sortable table/cards,
/// and a slide-over investigation drawer (or full-screen mobile view).
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  String? _selectedRecordId;

  Future<void> _openInvestigation(FeedbackItem item) async {
    setState(() => _selectedRecordId = item.id);
    await showFeedbackInvestigationPanel(context, item);
    if (mounted) {
      setState(() => _selectedRecordId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final explorerAsync = ref.watch(feedbackExplorerProvider);
    final filter = ref.watch(feedbackFilterProvider);
    final padding = Responsive.pagePadding(context);

    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Customer Feedback',
                subtitle: 'Explore, search, and investigate customer feedback.',
                trailing: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        ref.read(feedbackExplorerProvider.notifier).refresh();
                      },
                      icon: const Icon(LucideIcons.refreshCw, size: 15),
                      label: const Text('Refresh'),
                    ),
                    FilledButton.icon(
                      onPressed: () => showCsvUploadDialog(context),
                      icon: const Icon(LucideIcons.upload, size: 15),
                      label: const Text('Import Feedback'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildBody(explorerAsync, filter),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    AsyncValue<FeedbackPageData> explorerAsync,
    FeedbackFilterState filter,
  ) {
    final pageData = explorerAsync.value;
    if (pageData == null && explorerAsync.isLoading) {
      return const FeedbackTableSkeleton();
    }
    if (pageData == null && explorerAsync.hasError) {
      return ErrorStateView(
        title: 'Unable to load feedback. Please try again.',
        message: explorerAsync.error.toString(),
        onRetry: () => ref.read(feedbackExplorerProvider.notifier).refresh(),
      );
    }

    final resolved = pageData ?? const FeedbackPageData.empty();
    if (!resolved.hasData) {
      return EmptyStateView(
        icon: LucideIcons.uploadCloud,
        title: 'No feedback uploaded yet',
        message:
            'Upload customer feedback to start exploring customer opinions.',
        actionLabel: 'Upload Dataset',
        onAction: () => context.go(AppRoutes.upload),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FeedbackStatsRow(
          pageData: resolved,
          selectedSentiment: filter.sentiment,
          onSelectSentiment: (sentiment) {
            ref.read(feedbackFilterProvider.notifier).setSentiment(sentiment);
          },
        ),
        const SizedBox(height: AppSpacing.md),
        FeedbackFilterBar(
          pageData: resolved,
          isRefreshing: explorerAsync.isLoading,
        ),
        const SizedBox(height: AppSpacing.md),
        if (resolved.totalItems == 0)
          EmptyStateView(
            icon: LucideIcons.filter,
            title: 'No feedback matches these filters',
            message:
                'No feedback matches your filters. Try changing or clearing your filters.',
            actionLabel: 'Clear Filters',
            onAction: () =>
                ref.read(feedbackFilterProvider.notifier).clearAll(),
          )
        else
          FeedbackTableCard(
            pageData: resolved,
            sortBy: filter.sortBy,
            sortDescending: filter.sortDescending,
            selectedRecordId: _selectedRecordId,
            onSortChanged: (field) =>
                ref.read(feedbackFilterProvider.notifier).setSort(field),
            onRecordTap: _openInvestigation,
            onPageChanged: (page) =>
                ref.read(feedbackFilterProvider.notifier).setPage(page),
            onPageSizeChanged: (size) =>
                ref.read(feedbackFilterProvider.notifier).setPageSize(size),
          ),
      ],
    );
  }
}
