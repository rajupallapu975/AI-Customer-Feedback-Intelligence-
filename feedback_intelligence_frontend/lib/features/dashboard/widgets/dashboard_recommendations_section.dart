import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/sentiment_badge.dart';

/// Evidence-grounded AI Business Recommendations combining structured negative
/// feedback analytics with Qwen3.5-9B synthesis and honest hypothesis separation.
class DashboardRecommendationsSection extends StatelessWidget {
  const DashboardRecommendationsSection({
    super.key,
    required this.data,
    required this.onInvestigateIssue,
    required this.onRefresh,
    this.isLoading = false,
  });

  final BusinessRecommendationsData data;
  final ValueChanged<String> onInvestigateIssue;
  final VoidCallback onRefresh;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return SaasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final titleBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'AI Business Recommendations',
                        style: theme.textTheme.titleLarge,
                      ),
                      _GenerationModePill(
                        isLiveLlm: data.isLiveLlm,
                        model: data.model,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Actionable priorities grounded strictly in detected customer complaints and issue trends.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              );

              final refreshButton = OutlinedButton.icon(
                onPressed: isLoading ? null : onRefresh,
                icon: Icon(
                  LucideIcons.refreshCw,
                  size: 14,
                  color: semantic.textSecondary,
                ),
                label: Text(isLoading ? 'Refreshing...' : 'Refresh Insights'),
              );

              if (constraints.maxWidth < 720) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 10),
                    refreshButton,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 12),
                  refreshButton,
                ],
              );
            },
          ),
          if (data.notice != null && data.notice!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: semantic.surfaceMuted,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(color: semantic.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    LucideIcons.info,
                    size: 15,
                    color: semantic.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      data.notice!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantic.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (isLoading && data.recommendations.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: LinearProgressIndicator()),
            )
          else if (data.recommendations.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: semantic.surfaceMuted,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Text(
                'No critical problem recommendations required for the current filter window.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 980 ? 2 : 1;
                const spacing = AppSpacing.md;
                final itemWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final rec in data.recommendations)
                      SizedBox(
                        width: itemWidth,
                        child: _RecommendationCard(
                          rec: rec,
                          onInvestigate: () => onInvestigateIssue(rec.problem),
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

class _GenerationModePill extends StatelessWidget {
  const _GenerationModePill({required this.isLiveLlm, required this.model});

  final bool isLiveLlm;
  final String model;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final bg = isLiveLlm ? semantic.primarySoft : semantic.surfaceMuted;
    final fg = isLiveLlm ? AppColors.primary : semantic.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: isLiveLlm ? AppColors.primaryBorder : semantic.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isLiveLlm ? LucideIcons.sparkles : LucideIcons.shieldCheck,
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              isLiveLlm ? model : 'Evidence Summary ($model fallback)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.rec,
    required this.onInvestigate,
  });

  final BusinessRecommendationItem rec;
  final VoidCallback onInvestigate;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final priority = FeedbackPriority.fromString(rec.priority);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: semantic.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: semantic.border),
      ),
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
                      rec.problem,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${AppFormatters.count(rec.negativeCount)} complaints · ${rec.negativeRate.toStringAsFixed(1)}% negative',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantic.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              PriorityBadge(priority: priority),
            ],
          ),
          const SizedBox(height: 12),
          _SectionLabel(
            icon: LucideIcons.fileSearch,
            label: 'Observed Evidence',
            color: AppColors.primary,
          ),
          const SizedBox(height: 4),
          Text(rec.evidence, style: theme.textTheme.bodySmall),
          if (rec.observedComplaints.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              rec.observedComplaints,
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.textSecondary,
              ),
            ),
          ],
          if (rec.whyItMatters != null && rec.whyItMatters!.isNotEmpty) ...[
            const SizedBox(height: 10),
            _SectionLabel(
              icon: LucideIcons.target,
              label: 'Why It Matters',
              color: AppColors.info,
            ),
            const SizedBox(height: 4),
            Text(rec.whyItMatters!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 10),
          _SectionLabel(
            icon: LucideIcons.lightbulb,
            label: 'AI Hypothesis (Requires Verification)',
            color: AppColors.warningText,
          ),
          const SizedBox(height: 4),
          Text(rec.aiHypothesisImpact, style: theme.textTheme.bodySmall),
          if (rec.constraintNotes != null &&
              rec.constraintNotes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: semantic.surfaceMuted,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: semantic.border),
              ),
              child: Text(
                'Playbook Check: ${rec.constraintNotes!}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: semantic.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          _SectionLabel(
            icon: LucideIcons.wrench,
            label: 'Recommended Investigation & Actions',
            color: AppColors.positive,
          ),
          const SizedBox(height: 4),
          Text(
            rec.recommendedInvestigation,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: semantic.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          for (final action in rec.suggestedActions)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(
                      LucideIcons.check,
                      size: 12,
                      color: AppColors.positive,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(action, style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Monitor: ${rec.metricToMonitor}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.textMuted,
                    fontSize: 11.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onInvestigate,
                icon: const Icon(LucideIcons.arrowUpRight, size: 14),
                label: const Text('Investigate'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
