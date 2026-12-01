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

/// Displays the top 5 negative customer problem categories ranked by composite
/// complaint volume, negative rate, severity, and historical complaint growth.
class TopIssuesCard extends StatelessWidget {
  const TopIssuesCard({
    super.key,
    required this.issues,
    required this.onIssueTap,
  });

  final List<TopIssueItem> issues;
  final ValueChanged<TopIssueItem> onIssueTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return SaasCard(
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
                      'Top Customer Problems',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Discover the most frequently reported negative customer experiences.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.alertTriangle,
                size: 18,
                color: AppColors.negative,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (issues.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: semantic.surfaceMuted,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Text(
                'No negative customer problem categories detected in the selected window.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          for (var i = 0; i < issues.length; i++) ...[
            _ProblemProgressRow(
              rank: i + 1,
              issue: issues[i],
              disableAnimations: disableAnimations,
              onTap: () => onIssueTap(issues[i]),
            ),
            if (i < issues.length - 1) const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }
}

class _ProblemProgressRow extends StatelessWidget {
  const _ProblemProgressRow({
    required this.rank,
    required this.issue,
    required this.disableAnimations,
    required this.onTap,
  });

  final int rank;
  final TopIssueItem issue;
  final bool disableAnimations;
  final VoidCallback onTap;

  Color _barColor(FeedbackPriority priority) {
    return switch (priority) {
      FeedbackPriority.critical => AppColors.negative,
      FeedbackPriority.high => AppColors.warning,
      FeedbackPriority.medium => AppColors.primary,
      FeedbackPriority.low => AppColors.neutral,
    };
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final priority = FeedbackPriority.fromString(issue.priority);
    final barColor = _barColor(priority);
    final negCount = issue.effectiveNegativeCount;
    final negRate = issue.effectiveNegativeRate;
    final targetProgress = (negRate / 100).clamp(0.05, 1.0);

    return Material(
      color: semantic.surfaceMuted.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: semantic.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: barColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      issue.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  PriorityBadge(priority: priority),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${AppFormatters.count(negCount)} complaints',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: semantic.textPrimary,
                    ),
                  ),
                  Text(
                    '${AppFormatters.percentage(negRate)} negative',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: barColor,
                    ),
                  ),
                  if (issue.trendDirection == 'increasing' &&
                      issue.trendDelta != null)
                    Text(
                      '+${issue.trendDelta!.toStringAsFixed(1)}% vs prior',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.negative,
                      ),
                    )
                  else if (issue.trendDirection == 'decreasing' &&
                      issue.trendDelta != null)
                    Text(
                      '${issue.trendDelta!.toStringAsFixed(1)}% vs prior',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.positive,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: targetProgress),
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 7,
                      backgroundColor: semantic.surface,
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  );
                },
              ),
              if (issue.commonPhrases.isNotEmpty) ...[
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Key signals: ${issue.commonPhrases.take(3).join(' · ')}',
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Investigate',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          LucideIcons.arrowUpRight,
                          size: 13,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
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
