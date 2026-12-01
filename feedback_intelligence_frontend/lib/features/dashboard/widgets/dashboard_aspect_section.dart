import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/analytics_models.dart';
import '../../../shared/widgets/saas_card.dart';

/// Displays aspect-level sentiment distributions (positive / negative / neutral)
/// extracted via machine learning ABSA and supports drilling down into matching reviews.
class DashboardAspectSection extends StatelessWidget {
  const DashboardAspectSection({
    super.key,
    required this.analytics,
    required this.onAspectTap,
    this.isLoading = false,
  });

  final AspectSentimentAnalytics analytics;
  final ValueChanged<String> onAspectTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final topAspects = analytics.aspects.take(6).toList();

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
                      'Aspect-Based Sentiment Analysis',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      analytics.hasData
                          ? '${AppFormatters.count(analytics.totalAspectMentions)} product attribute mentions across ${AppFormatters.count(analytics.recordsWithAspects)} reviews. Click an aspect to inspect feedback.'
                          : 'Attribute-level sentiment breakdown across product and service aspects.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.layers,
                size: 18,
                color: AppColors.primary,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (isLoading && !analytics.hasData)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: LinearProgressIndicator()),
            )
          else if (topAspects.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: semantic.surfaceMuted,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Text(
                'No aspect-level sentiment mentions detected in the selected window.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900
                    ? 2
                    : 1;
                final spacing = AppSpacing.md;
                final itemWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final aspect in topAspects)
                      SizedBox(
                        width: itemWidth,
                        child: _AspectSentimentTile(
                          aspect: aspect,
                          onTap: () => onAspectTap(aspect.aspect),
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

class _AspectSentimentTile extends StatelessWidget {
  const _AspectSentimentTile({
    required this.aspect,
    required this.onTap,
  });

  final AspectSentimentSummary aspect;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final total = aspect.totalMentions > 0 ? aspect.totalMentions : 1;
    final posFlex = (aspect.positive / total * 1000).round().clamp(0, 1000);
    final negFlex = (aspect.negative / total * 1000).round().clamp(0, 1000);
    final neuFlex = (aspect.neutral / total * 1000).round().clamp(0, 1000);

    return Material(
      color: semantic.surfaceMuted.withValues(alpha: 0.4),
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
                  Expanded(
                    child: Text(
                      aspect.aspect,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${AppFormatters.count(aspect.totalMentions)} mentions',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.textMuted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    LucideIcons.arrowUpRight,
                    size: 13,
                    color: AppColors.primary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 8,
                  child: Row(
                    children: [
                      if (posFlex > 0)
                        Expanded(
                          flex: posFlex,
                          child: Container(color: AppColors.positive),
                        ),
                      if (negFlex > 0)
                        Expanded(
                          flex: negFlex,
                          child: Container(color: AppColors.negative),
                        ),
                      if (neuFlex > 0)
                        Expanded(
                          flex: neuFlex,
                          child: Container(color: AppColors.neutral),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _MiniStat(
                    color: AppColors.positive,
                    label:
                        '${AppFormatters.count(aspect.positive)} pos (${aspect.positivePercent.toStringAsFixed(0)}%)',
                  ),
                  _MiniStat(
                    color: AppColors.negative,
                    label:
                        '${AppFormatters.count(aspect.negative)} neg (${aspect.negativePercent.toStringAsFixed(0)}%)',
                  ),
                  _MiniStat(
                    color: AppColors.neutral,
                    label: '${AppFormatters.count(aspect.neutral)} neu',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
