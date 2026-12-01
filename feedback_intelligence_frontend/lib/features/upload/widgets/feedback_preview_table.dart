import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/feedback_item.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/sentiment_badge.dart';

/// Minimal Feedback Preview section displaying ID, truncated review text,
/// overall sentiment, category, priority, and a View Details action.
class FeedbackPreviewTable extends StatelessWidget {
  const FeedbackPreviewTable({
    super.key,
    required this.records,
    required this.totalRecords,
    required this.isLoading,
    required this.onViewDetails,
  });

  final List<FeedbackItem> records;
  final int totalRecords;
  final bool isLoading;
  final ValueChanged<FeedbackItem> onViewDetails;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final previewItems = records.take(8).toList();

    return SaasCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Feedback Preview',
                  style: theme.textTheme.titleLarge,
                ),
                if (previewItems.isNotEmpty)
                  Text(
                    'Showing ${previewItems.length} of ${AppFormatters.count(totalRecords)} records',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: semantic.border),
          if (isLoading && previewItems.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (previewItems.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                'No feedback records available to preview.',
                style: theme.textTheme.bodyMedium,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 760) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      children: [
                        for (var i = 0; i < previewItems.length; i++) ...[
                          _MobilePreviewRow(
                            item: previewItems[i],
                            onViewDetails: () => onViewDetails(previewItems[i]),
                          ),
                          if (i < previewItems.length - 1)
                            Divider(height: 18, color: semantic.border),
                        ],
                      ],
                    ),
                  );
                }

                return Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: 10,
                      ),
                      color: semantic.surfaceMuted,
                      child: const Row(
                        children: [
                          SizedBox(width: 96, child: _HeaderText('ID')),
                          Expanded(flex: 4, child: _HeaderText('REVIEW')),
                          SizedBox(
                            width: 112,
                            child: _HeaderText('SENTIMENT'),
                          ),
                          Expanded(flex: 2, child: _HeaderText('CATEGORY')),
                          SizedBox(
                            width: 104,
                            child: _HeaderText('PRIORITY'),
                          ),
                          SizedBox(
                            width: 112,
                            child: _HeaderText(
                              'ACTION',
                              align: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: semantic.border),
                    for (var i = 0; i < previewItems.length; i++) ...[
                      InkWell(
                        onTap: () => onViewDetails(previewItems[i]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 96,
                                child: Text(
                                  previewItems[i].id,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantic.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 4,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 16),
                                  child: Text(
                                    previewItems[i].text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: semantic.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 112,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SentimentBadge(
                                    sentiment: previewItems[i].sentiment,
                                    compact: true,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Text(
                                    previewItems[i].category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantic.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 104,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: PriorityBadge(
                                    priority: previewItems[i].priority,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 112,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () =>
                                        onViewDetails(previewItems[i]),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                    ),
                                    child: const Text('View Details'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (i < previewItems.length - 1)
                        Divider(height: 1, color: semantic.border),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.label, {this.align = TextAlign.left});

  final String label;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      textAlign: align,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
        color: context.semanticColors.textMuted,
      ),
    );
  }
}

class _MobilePreviewRow extends StatelessWidget {
  const _MobilePreviewRow({
    required this.item,
    required this.onViewDetails,
  });

  final FeedbackItem item;
  final VoidCallback onViewDetails;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              item.id,
              style: theme.textTheme.bodySmall?.copyWith(
                color: semantic.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            SentimentBadge(sentiment: item.sentiment, compact: true),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          item.text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: semantic.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                item.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantic.textSecondary,
                ),
              ),
            ),
            PriorityBadge(priority: item.priority),
            TextButton.icon(
              onPressed: onViewDetails,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              ),
              icon: const Icon(LucideIcons.eye, size: 14),
              label: const Text('View Details'),
            ),
          ],
        ),
      ],
    );
  }
}
