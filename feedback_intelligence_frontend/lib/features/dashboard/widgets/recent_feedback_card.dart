import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../data/models/feedback_item.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/sentiment_badge.dart';

/// Displays up to 5 latest customer reviews with inline Sentiment and Category
/// filtering plus direct click inspection and View All explorer navigation.
class RecentFeedbackCard extends StatefulWidget {
  const RecentFeedbackCard({
    super.key,
    required this.records,
    required this.onViewAll,
    required this.onRecordTap,
  });

  final List<FeedbackItem> records;
  final VoidCallback onViewAll;
  final ValueChanged<FeedbackItem> onRecordTap;

  @override
  State<RecentFeedbackCard> createState() => _RecentFeedbackCardState();
}

class _RecentFeedbackCardState extends State<RecentFeedbackCard> {
  SentimentType? _sentimentFilter;
  String? _categoryFilter;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    final categories = {
      for (final item in widget.records) item.category,
    }.toList()
      ..sort();
    final safeCategory =
        _categoryFilter != null && categories.contains(_categoryFilter)
            ? _categoryFilter
            : null;

    final filtered = widget.records
        .where((item) {
          if (_sentimentFilter != null && item.sentiment != _sentimentFilter) {
            return false;
          }
          if (safeCategory != null && item.category != safeCategory) {
            return false;
          }
          return true;
        })
        .take(5)
        .toList();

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
                      'Recent Customer Feedback',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Latest 5 customer voices with quick sentiment & category filtering',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: widget.onViewAll,
                icon: const Icon(LucideIcons.arrowUpRight, size: 15),
                label: const Text('View All'),
              ),
            ],
          ),
          if (widget.records.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _FilterPill(
                  label: 'All',
                  selected: _sentimentFilter == null,
                  onTap: () => setState(() => _sentimentFilter = null),
                ),
                for (final s in SentimentType.values)
                  _FilterPill(
                    label: s.label,
                    selected: _sentimentFilter == s,
                    onTap: () => setState(
                      () => _sentimentFilter = _sentimentFilter == s ? null : s,
                    ),
                  ),
                if (categories.length > 1)
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String?>(
                      initialValue: safeCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'All categories',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final cat in categories)
                          DropdownMenuItem<String?>(
                            value: cat,
                            child: Text(cat, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => _categoryFilter = value);
                      },
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No feedback entries match the selected filter.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 710) {
                  return Column(
                    children: [
                      for (var i = 0; i < filtered.length; i++) ...[
                        _MobileFeedbackRow(
                          item: filtered[i],
                          onTap: () => widget.onRecordTap(filtered[i]),
                        ),
                        if (i < filtered.length - 1)
                          Divider(color: semantic.border, height: 16),
                      ],
                    ],
                  );
                }

                return Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: Text(
                              'FEEDBACK',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: semantic.textMuted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: Text(
                              'SOURCE',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: semantic.textMuted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 104,
                            child: Text(
                              'SENTIMENT',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: semantic.textMuted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'CATEGORY',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: semantic.textMuted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 68,
                            child: Text(
                              'DATE',
                              textAlign: TextAlign.right,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: semantic.textMuted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < filtered.length; i++) ...[
                      InkWell(
                        onTap: () => widget.onRecordTap(filtered[i]),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Text(
                                    filtered[i].text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: semantic.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 120,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SourceBadge(source: filtered[i].source),
                                ),
                              ),
                              SizedBox(
                                width: 104,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SentimentBadge(
                                    sentiment: filtered[i].sentiment,
                                    compact: true,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  filtered[i].category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantic.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 68,
                                child: Text(
                                  AppFormatters.monthDay(
                                    filtered[i].submittedAt,
                                  ),
                                  textAlign: TextAlign.right,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (i < filtered.length - 1)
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

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? semantic.primarySoft : semantic.surfaceMuted,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? AppColors.primaryBorder : semantic.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : semantic.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MobileFeedbackRow extends StatelessWidget {
  const _MobileFeedbackRow({
    required this.item,
    required this.onTap,
  });

  final FeedbackItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SentimentBadge(sentiment: item.sentiment, compact: true),
                SourceBadge(source: item.source),
                Text(
                  AppFormatters.monthDay(item.submittedAt),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: semantic.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.category,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
