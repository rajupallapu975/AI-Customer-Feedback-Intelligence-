import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../providers/dashboard_providers.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/filter_providers.dart';
import '../../../shared/widgets/feedback_detail_dialog.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/sentiment_charts.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/animated_sentiment_overview.dart';
import '../widgets/dashboard_aspect_section.dart';
import '../widgets/dashboard_chatbot_launcher.dart';
import '../widgets/dashboard_recommendations_section.dart';
import '../widgets/recent_feedback_card.dart';
import '../widgets/top_issues_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _detailsVisible = false;

  void _openSentimentFeedback(SentimentType sentiment) {
    final notifier = ref.read(feedbackFilterProvider.notifier);
    notifier.clearAll();
    notifier.setSentiment(sentiment);
    context.go(AppRoutes.feedback);
  }

  void _openAspectFeedback(String aspect) {
    final notifier = ref.read(feedbackFilterProvider.notifier);
    notifier.clearAll();
    notifier.setAspect(aspect);
    context.go(AppRoutes.feedback);
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(dashboardOverviewProvider);
    final aspectsAsync = ref.watch(aspectAnalyticsProvider);
    final recsAsync = ref.watch(recommendationsProvider);
    final selectedRange = ref.watch(dateRangeProvider);
    final padding = Responsive.pagePadding(context);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final showDetails = _detailsVisible || disableAnimations;

    return Stack(
      children: [
        Positioned.fill(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              padding.left,
              padding.top,
              padding.right,
              padding.bottom + 84,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PageHeader(
                title: 'Customer Feedback Intelligence',
                subtitle:
                    'Turn thousands of customer reviews into meaningful product insights and actionable business decisions.',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context.go(AppRoutes.upload),
                      icon: const Icon(LucideIcons.upload, size: 15),
                      label: const Text('Upload Dataset'),
                    ),
                    FilledButton.icon(
                      onPressed: () => context.go(AppRoutes.assistant),
                      icon: const Icon(LucideIcons.bot, size: 16),
                      label: const Text('Ask AI Assistant'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              overviewAsync.when(
                loading: () => const LoadingStateView(
                  label: 'Loading actual feedback analytics from backend...',
                ),
                error: (err, _) => ErrorStateView(
                  message: err.toString(),
                  onRetry: () => ref.invalidate(dashboardOverviewProvider),
                ),
                data: (overview) {
                  if (!overview.hasData) {
                    return NoDatasetStateView(
                      sectionName: 'Customer Feedback Intelligence',
                      onUploadPressed: () => context.go(AppRoutes.upload),
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedSentimentOverview(
                        overview: overview,
                        onSentimentTap: _openSentimentFeedback,
                        onSequenceComplete: () {
                          if (mounted && !_detailsVisible) {
                            setState(() => _detailsVisible = true);
                          }
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AnimatedOpacity(
                        opacity: showDetails ? 1 : 0,
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 360),
                        curve: Curves.easeOut,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TopIssuesCard(
                              issues: overview.topIssues,
                              onIssueTap: (issue) {
                                final encoded = Uri.encodeComponent(
                                  issue.category,
                                );
                                context.go(
                                  '${AppRoutes.issueInvestigation}?name=$encoded&kind=category',
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            DashboardAspectSection(
                              analytics: aspectsAsync.value ??
                                  const AspectSentimentAnalytics.empty(),
                              isLoading: aspectsAsync.isLoading,
                              onAspectTap: _openAspectFeedback,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            SaasCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Customer Sentiment Trends',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Actual sentiment volume (${selectedRange.label})',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                      _InlineRangeToggle(
                                        selected: selectedRange,
                                        onChanged: (preset) {
                                          ref
                                              .read(dateRangeProvider.notifier)
                                              .select(preset);
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  if (overview.negativeSpikeAlert != null) ...[
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.semanticColors.negativeBg,
                                        borderRadius: BorderRadius.circular(
                                          AppSpacing.radiusSm,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            LucideIcons.trendingUp,
                                            size: 14,
                                            color: AppColors.negative,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              overview.negativeSpikeAlert!,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: context
                                                    .semanticColors.negativeFg,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                  ],
                                  if (!overview.hasValidDates ||
                                      overview.trendSeries.isEmpty)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(18),
                                      decoration: BoxDecoration(
                                        color: context.semanticColors.surfaceMuted,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: context.semanticColors.border,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.calendarOff,
                                            size: 18,
                                            color: context.semanticColors.textMuted,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              'Time trends disabled: uploaded dataset does not include valid timestamps (at least 2 distinct valid dates required).',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                color: context
                                                    .semanticColors
                                                    .textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    SentimentTrendsLineChart(
                                      points: overview.trendSeries,
                                      height: 245,
                                    ),
                                  if (overview.ratingSummary['has_ratings'] ==
                                          true ||
                                      overview.clustersOverview.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (overview
                                                .ratingSummary['has_ratings'] ==
                                            true)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: context
                                                  .semanticColors
                                                  .surfaceMuted,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: context
                                                    .semanticColors
                                                    .border,
                                              ),
                                            ),
                                            child: Text(
                                              'Avg Rating: ${overview.ratingSummary['average']} (${overview.ratingSummary['scale'] ?? 'native scale'}, ${overview.ratingSummary['count']} rated)',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: context
                                                    .semanticColors
                                                    .textPrimary,
                                              ),
                                            ),
                                          ),
                                        for (final cluster in overview
                                            .clustersOverview
                                            .take(4))
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary
                                                  .withValues(alpha: 0.08),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: AppColors.primary
                                                    .withValues(alpha: 0.25),
                                              ),
                                            ),
                                            child: Text(
                                              'Cluster: ${cluster['label'] ?? 'Cluster'} • ${cluster['negative_rate'] ?? 0}% neg (${cluster['count'] ?? 0})',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                color: context
                                                    .semanticColors
                                                    .textPrimary,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            DashboardRecommendationsSection(
                              data: recsAsync.value ??
                                  const BusinessRecommendationsData.empty(),
                              isLoading: recsAsync.isLoading,
                              onRefresh: () =>
                                  ref.invalidate(recommendationsProvider),
                              onInvestigateIssue: (issueName) {
                                final encoded = Uri.encodeComponent(issueName);
                                context.go(
                                  '${AppRoutes.issueInvestigation}?name=$encoded&kind=category',
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            RecentFeedbackCard(
                              records: overview.recentFeedback,
                              onViewAll: () => context.go(AppRoutes.feedback),
                              onRecordTap: (item) =>
                                  showFeedbackDetailDialog(context, item),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
        ),
        Positioned(
          right: 20,
          bottom: 20,
          child: DashboardChatbotLauncher(
            onOpenFullAssistant: () => context.go(AppRoutes.assistant),
            onOpenUpload: () => context.go(AppRoutes.upload),
          ),
        ),
      ],
    );
  }
}

class _InlineRangeToggle extends StatelessWidget {
  const _InlineRangeToggle({
    required this.selected,
    required this.onChanged,
  });

  final DateRangePreset selected;
  final ValueChanged<DateRangePreset> onChanged;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final presets = [
      (DateRangePreset.allTime, 'All'),
      (DateRangePreset.last7Days, '7D'),
      (DateRangePreset.last30Days, '30D'),
      (DateRangePreset.last90Days, '90D'),
      (DateRangePreset.yearToDate, 'YTD'),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: semantic.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: semantic.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (preset, shortLabel) in presets)
            InkWell(
              onTap: () => onChanged(preset),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: preset == selected
                      ? semantic.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  shortLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight:
                        preset == selected ? FontWeight.w700 : FontWeight.w500,
                    color: preset == selected
                        ? AppColors.primary
                        : semantic.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
