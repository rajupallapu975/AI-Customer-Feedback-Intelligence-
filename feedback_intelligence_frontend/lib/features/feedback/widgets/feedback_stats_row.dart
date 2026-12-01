import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../data/models/feedback_item.dart';

/// Four compact, interactive sentiment statistics cards displayed above search.
/// Clicking Total clears the sentiment filter; clicking Positive/Negative/Neutral
/// filters the table to that sentiment.
class FeedbackStatsRow extends StatelessWidget {
  const FeedbackStatsRow({
    super.key,
    required this.pageData,
    required this.selectedSentiment,
    required this.onSelectSentiment,
  });

  final FeedbackPageData pageData;
  final SentimentType? selectedSentiment;
  final ValueChanged<SentimentType?> onSelectSentiment;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;

    final cards = [
      (
        label: 'Total Feedback',
        count: pageData.statsTotalCount,
        percent: pageData.statsTotalCount == 0 ? 0.0 : 100.0,
        icon: LucideIcons.messageSquareText,
        accent: AppColors.primary,
        bgTint: semantic.primarySoft,
        selected: selectedSentiment == null,
        targetSentiment: null as SentimentType?,
        tooltip: 'Show all sentiments',
      ),
      (
        label: 'Positive',
        count: pageData.positiveCount,
        percent: pageData.positivePercent,
        icon: LucideIcons.smile,
        accent: AppColors.positive,
        bgTint: semantic.positiveBg,
        selected: selectedSentiment == SentimentType.positive,
        targetSentiment: SentimentType.positive,
        tooltip: 'Filter to Positive feedback',
      ),
      (
        label: 'Negative',
        count: pageData.negativeCount,
        percent: pageData.negativePercent,
        icon: LucideIcons.frown,
        accent: AppColors.negative,
        bgTint: semantic.negativeBg,
        selected: selectedSentiment == SentimentType.negative,
        targetSentiment: SentimentType.negative,
        tooltip: 'Filter to Negative feedback',
      ),
      (
        label: 'Neutral',
        count: pageData.neutralCount,
        percent: pageData.neutralPercent,
        icon: LucideIcons.meh,
        accent: AppColors.neutral,
        bgTint: semantic.neutralBg,
        selected: selectedSentiment == SentimentType.neutral,
        targetSentiment: SentimentType.neutral,
        tooltip: 'Filter to Neutral feedback',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 880
            ? 4
            : width >= 520
                ? 2
                : 1;
        const spacing = AppSpacing.md;
        final itemWidth = (width - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final c in cards)
              SizedBox(
                width: itemWidth,
                child: _FeedbackStatCard(
                  label: c.label,
                  count: c.count,
                  percent: c.percent,
                  icon: c.icon,
                  accent: c.accent,
                  bgTint: c.bgTint,
                  selected: c.selected,
                  tooltip: c.tooltip,
                  onTap: () {
                    if (c.targetSentiment == null) {
                      onSelectSentiment(null);
                    } else if (selectedSentiment == c.targetSentiment) {
                      onSelectSentiment(null);
                    } else {
                      onSelectSentiment(c.targetSentiment);
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FeedbackStatCard extends StatefulWidget {
  const _FeedbackStatCard({
    required this.label,
    required this.count,
    required this.percent,
    required this.icon,
    required this.accent,
    required this.bgTint,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  final String label;
  final int count;
  final double percent;
  final IconData icon;
  final Color accent;
  final Color bgTint;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_FeedbackStatCard> createState() => _FeedbackStatCardState();
}

class _FeedbackStatCardState extends State<_FeedbackStatCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final borderColor = widget.selected
        ? widget.accent
        : (_hovered ? widget.accent.withValues(alpha: 0.45) : semantic.border);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: widget.selected
              ? widget.bgTint.withValues(alpha: 0.55)
              : semantic.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            child: AnimatedContainer(
              duration: disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(
                  color: borderColor,
                  width: widget.selected ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: widget.bgTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 18,
                      color: widget.accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: semantic.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: Text(
                                AppFormatters.count(widget.count),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: semantic.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppFormatters.percentage(widget.percent),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: widget.accent,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
