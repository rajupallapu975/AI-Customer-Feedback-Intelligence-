import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/dataset_models.dart';

/// Compact dataset processing summary with filename, record totals, duration,
/// completion percentage, and 3 sentiment metric cards.
class ProcessingSummarySection extends StatelessWidget {
  const ProcessingSummarySection({
    super.key,
    required this.dataset,
    required this.positiveCount,
    required this.negativeCount,
    required this.neutralCount,
    this.elapsedSeconds,
    this.completionPercent = 100,
  });

  final DatasetInfo dataset;
  final int positiveCount;
  final int negativeCount;
  final int neutralCount;
  final double? elapsedSeconds;
  final int completionPercent;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final processedCount = dataset.newlyProcessedCount ?? dataset.rowCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 1, color: semantic.border),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: semantic.positiveBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    LucideIcons.checkCircle2,
                    size: 16,
                    color: semantic.positiveFg,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    dataset.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _SummaryStatChip(
                  label: 'Total records',
                  value: AppFormatters.count(dataset.rowCount),
                ),
                _SummaryStatChip(
                  label: 'Processed',
                  value: AppFormatters.count(processedCount),
                ),
                if (elapsedSeconds != null && elapsedSeconds! > 0)
                  _SummaryStatChip(
                    label: 'Duration',
                    value: '${elapsedSeconds!.toStringAsFixed(1)}s',
                  ),
                _SummaryStatChip(
                  label: 'Completion',
                  value: '$completionPercent%',
                  highlightPositive: completionPercent == 100,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 560 ? 3 : 1;
            const spacing = AppSpacing.sm;
            final cardWidth =
                (constraints.maxWidth - (spacing * (cols - 1))) / cols;

            final cards = [
              _SentimentMetricCard(
                label: 'Positive',
                count: positiveCount,
                accentColor: AppColors.positive,
                surfaceColor: semantic.positiveBg,
                textColor: semantic.positiveFg,
                icon: LucideIcons.smile,
              ),
              _SentimentMetricCard(
                label: 'Negative',
                count: negativeCount,
                accentColor: AppColors.negative,
                surfaceColor: semantic.negativeBg,
                textColor: semantic.negativeFg,
                icon: LucideIcons.frown,
              ),
              _SentimentMetricCard(
                label: 'Neutral',
                count: neutralCount,
                accentColor: AppColors.neutral,
                surfaceColor: semantic.neutralBg,
                textColor: semantic.neutralFg,
                icon: LucideIcons.meh,
              ),
            ];

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final card in cards)
                  SizedBox(width: cardWidth, child: card),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SummaryStatChip extends StatelessWidget {
  const _SummaryStatChip({
    required this.label,
    required this.value,
    this.highlightPositive = false,
  });

  final String label;
  final String value;
  final bool highlightPositive;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: highlightPositive ? semantic.positiveBg : semantic.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlightPositive
              ? AppColors.positive.withValues(alpha: 0.3)
              : semantic.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: highlightPositive
                      ? semantic.positiveFg
                      : semantic.textMuted,
                ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: highlightPositive
                      ? semantic.positiveFg
                      : semantic.textPrimary,
                ),
          ),
        ],
      ),
    );
  }
}

class _SentimentMetricCard extends StatelessWidget {
  const _SentimentMetricCard({
    required this.label,
    required this.count,
    required this.accentColor,
    required this.surfaceColor,
    required this.textColor,
    required this.icon,
  });

  final String label;
  final int count;
  final Color accentColor;
  final Color surfaceColor;
  final Color textColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: semantic.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: semantic.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: accentColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppFormatters.count(count),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
