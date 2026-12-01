import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../data/models/feedback_item.dart';
import '../../../providers/dashboard_providers.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/filter_providers.dart';
import '../../../shared/widgets/feedback_detail_dialog.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/sentiment_badge.dart';
import '../../../shared/widgets/sentiment_charts.dart';
import '../../../shared/widgets/state_views.dart';

/// Deep-dive diagnostic view for investigating a specific customer problem
/// category or product aspect: overview metrics, representative complaints,
/// common phrases, aspect sentiments, and honest complaint trend over time.
class IssueInvestigationScreen extends ConsumerWidget {
  const IssueInvestigationScreen({
    super.key,
    required this.issueName,
    this.kind = 'category',
  });

  final String issueName;
  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = context.semanticColors;
    final selectedRange = ref.watch(dateRangeProvider);
    final query = IssueInvestigationQuery(name: issueName, kind: kind);
    final dataAsync = ref.watch(issueInvestigationProvider(query));
    final padding = Responsive.pagePadding(context);

    void openExplorer({SentimentType? sentiment, String? aspectOverride}) {
      final notifier = ref.read(feedbackFilterProvider.notifier);
      notifier.clearAll();
      if (aspectOverride != null) {
        notifier.setAspect(aspectOverride);
      } else if (kind == 'aspect') {
        notifier.setAspect(issueName);
      } else {
        notifier.setCategory(issueName);
      }
      if (sentiment != null) {
        notifier.setSentiment(sentiment);
      }
      context.go(AppRoutes.feedback);
    }

    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () => context.go(AppRoutes.dashboard),
                icon: const Icon(LucideIcons.arrowLeft, size: 15),
                label: const Text('Back to Dashboard'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  foregroundColor: semantic.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              PageHeader(
                title: issueName.isEmpty ? 'Issue Investigation' : issueName,
                subtitle:
                    'Root-cause evidence, aspect breakdown, complaint trends (${selectedRange.label}), and real customer voices.',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => openExplorer(sentiment: SentimentType.negative),
                      icon: const Icon(LucideIcons.filter, size: 15),
                      label: const Text('Inspect Negative Reviews'),
                    ),
                    FilledButton.icon(
                      onPressed: () => openExplorer(),
                      icon: const Icon(LucideIcons.externalLink, size: 15),
                      label: const Text('Open in Explorer'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              dataAsync.when(
                loading: () => const LoadingStateView(
                  label: 'Gathering issue evidence from feedback records...',
                ),
                error: (err, _) => ErrorStateView(
                  message: err.toString(),
                  onRetry: () => ref.invalidate(issueInvestigationProvider(query)),
                ),
                data: (investigation) {
                  if (!investigation.hasData) {
                    return NoDatasetStateView(
                      sectionName: 'Issue Investigation',
                      onUploadPressed: () => context.go(AppRoutes.upload),
                    );
                  }
                  if (!investigation.found) {
                    return EmptyStateView(
                      title: 'No matching reviews found',
                      message: investigation.trendNote,
                      actionLabel: 'Back to Dashboard',
                      onAction: () => context.go(AppRoutes.dashboard),
                    );
                  }

                  final overview = investigation.overview;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _OverviewSummaryBanner(
                        overview: overview,
                        trendDirection: investigation.trendDirection,
                        trendDelta: investigation.trendDelta,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 960;
                          final trendCard = _ComplaintTrendCard(
                            investigation: investigation,
                            rangeLabel: selectedRange.label,
                          );
                          final phrasesCard = _SignalsAndAspectsCard(
                            investigation: investigation,
                            onAspectTap: (aspect) =>
                                openExplorer(aspectOverride: aspect),
                          );

                          if (!isWide) {
                            return Column(
                              children: [
                                trendCard,
                                const SizedBox(height: AppSpacing.md),
                                phrasesCard,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 6, child: trendCard),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(flex: 5, child: phrasesCard),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      SaasCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Representative Customer Complaints',
                                        style: Theme.of(context).textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Prioritized actual feedback quotes linked to $issueName. Click any review for full NLP & aspect analysis.',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${investigation.evidenceReviews.length} shown',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            for (var i = 0;
                                i < investigation.evidenceReviews.length;
                                i++) ...[
                              _EvidenceReviewCard(
                                item: investigation.evidenceReviews[i],
                                onTap: () => showFeedbackDetailDialog(
                                  context,
                                  investigation.evidenceReviews[i],
                                ),
                              ),
                              if (i < investigation.evidenceReviews.length - 1)
                                const SizedBox(height: AppSpacing.sm),
                            ],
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
    );
  }
}

class _OverviewSummaryBanner extends StatelessWidget {
  const _OverviewSummaryBanner({
    required this.overview,
    required this.trendDirection,
    this.trendDelta,
  });

  final IssueOverviewStats overview;
  final String trendDirection;
  final double? trendDelta;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final priority = FeedbackPriority.fromString(overview.priority);

    final stats = [
      ('Total Reviews', AppFormatters.count(overview.totalReviews), semantic.textPrimary),
      (
        'Negative',
        '${AppFormatters.count(overview.negativeReviews)} (${overview.negativePercent.toStringAsFixed(1)}%)',
        AppColors.negative,
      ),
      (
        'Positive',
        '${AppFormatters.count(overview.positiveReviews)} (${overview.positivePercent.toStringAsFixed(1)}%)',
        AppColors.positive,
      ),
      (
        'Neutral',
        '${AppFormatters.count(overview.neutralReviews)} (${overview.neutralPercent.toStringAsFixed(1)}%)',
        AppColors.neutral,
      ),
    ];

    return SaasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PriorityBadge(priority: priority),
              _TrendDirectionChip(
                direction: trendDirection,
                delta: trendDelta,
              ),
              if (overview.distinctDates >= 1 && overview.dateSpanStart != null)
                Text(
                  overview.distinctDates > 1 && overview.dateSpanEnd != null
                      ? '${overview.distinctDates} dates recorded'
                      : 'Single date snapshot',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 760
                  ? 4
                  : constraints.maxWidth >= 460
                      ? 2
                      : 1;
              const gap = 12.0;
              final itemW = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (label, val, color) in stats)
                    SizedBox(
                      width: itemW,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: semantic.surfaceMuted,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: semantic.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: 4),
                            Text(
                              val,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: color,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TrendDirectionChip extends StatelessWidget {
  const _TrendDirectionChip({required this.direction, this.delta});

  final String direction;
  final double? delta;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final (bg, fg, icon, text) = switch (direction) {
      'increasing' => (
          semantic.negativeBg,
          semantic.negativeFg,
          LucideIcons.trendingUp,
          'Increasing (${delta != null ? '+${delta!.toStringAsFixed(1)}%' : 'up'})',
        ),
      'decreasing' => (
          semantic.positiveBg,
          semantic.positiveFg,
          LucideIcons.trendingDown,
          'Decreasing (${delta != null ? '${delta!.toStringAsFixed(1)}%' : 'down'})',
        ),
      'stable' => (
          semantic.neutralBg,
          semantic.neutralFg,
          LucideIcons.minus,
          'Stable',
        ),
      _ => (
          semantic.neutralBg,
          semantic.neutralFg,
          LucideIcons.calendarClock,
          'Limited date history',
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _ComplaintTrendCard extends StatelessWidget {
  const _ComplaintTrendCard({
    required this.investigation,
    required this.rangeLabel,
  });

  final IssueInvestigationData investigation;
  final String rangeLabel;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return SaasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Complaint Frequency Over Time',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 2),
          Text(
            'Volume breakdown across dates ($rangeLabel)',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: semantic.surfaceMuted,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: semantic.border),
            ),
            child: Text(
              investigation.trendNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (investigation.trendSeries.length <= 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'Only ${investigation.trendSeries.length} date bucket available in this slice.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            )
          else
            SentimentTrendsLineChart(
              points: investigation.trendSeries,
              height: 230,
            ),
        ],
      ),
    );
  }
}

class _SignalsAndAspectsCard extends StatelessWidget {
  const _SignalsAndAspectsCard({
    required this.investigation,
    required this.onAspectTap,
  });

  final IssueInvestigationData investigation;
  final ValueChanged<String> onAspectTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final aspects = investigation.aspectBreakdown.aspects.take(5).toList();

    return SaasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Common Complaint Signals & Aspects',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 2),
          Text(
            'Recurring phrases and aspect-level sentiment inside matching reviews.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Common Phrases',
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (investigation.commonPhrases.isEmpty)
            Text('No recurring complaint phrases extracted.', style: theme.textTheme.bodySmall)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in investigation.commonPhrases)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: semantic.surfaceMuted,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: semantic.border),
                    ),
                    child: Text(
                      '${item.phrase} (${AppFormatters.count(item.count)})',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: semantic.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Aspect Breakdown',
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (aspects.isEmpty)
            Text('No aspect tags found inside these reviews.', style: theme.textTheme.bodySmall)
          else
            for (var i = 0; i < aspects.length; i++) ...[
              InkWell(
                onTap: () => onAspectTap(aspects[i].aspect),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          aspects[i].aspect,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${aspects[i].positive} pos · ${aspects[i].negative} neg',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.arrowUpRight,
                        size: 13,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              ),
              if (i < aspects.length - 1) const Divider(height: 1),
            ],
        ],
      ),
    );
  }
}

class _EvidenceReviewCard extends StatelessWidget {
  const _EvidenceReviewCard({required this.item, required this.onTap});

  final FeedbackItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return Material(
      color: semantic.surfaceMuted.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: semantic.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    item.id,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SentimentBadge(sentiment: item.sentiment),
                  const SizedBox(width: 8),
                  PriorityBadge(priority: item.priority),
                  const Spacer(),
                  Text(
                    AppFormatters.shortDate(item.submittedAt),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.text,
                style: theme.textTheme.bodyMedium,
              ),
              if (item.aspectSentiments.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final a in item.aspectSentiments.take(4))
                      _InlineAspectChip(aspect: a),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineAspectChip extends StatelessWidget {
  const _InlineAspectChip({required this.aspect});

  final AspectSentimentItem aspect;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final (bg, fg) = switch (aspect.sentiment) {
      SentimentType.positive => (semantic.positiveBg, semantic.positiveFg),
      SentimentType.negative => (semantic.negativeBg, semantic.negativeFg),
      SentimentType.neutral => (semantic.neutralBg, semantic.neutralFg),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${aspect.aspect}: ${aspect.sentiment.label}',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
