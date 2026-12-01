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

/// Professional responsive feedback table (Desktop/Tablet) and card list
/// (Mobile) with sortable columns, clean spacing, hover states, and pagination.
class FeedbackTableCard extends StatelessWidget {
  const FeedbackTableCard({
    super.key,
    required this.pageData,
    required this.sortBy,
    required this.sortDescending,
    required this.onSortChanged,
    required this.onRecordTap,
    required this.onPageChanged,
    required this.onPageSizeChanged,
    this.selectedRecordId,
  });

  final FeedbackPageData pageData;
  final FeedbackSortField sortBy;
  final bool sortDescending;
  final ValueChanged<FeedbackSortField> onSortChanged;
  final ValueChanged<FeedbackItem> onRecordTap;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onPageSizeChanged;
  final String? selectedRecordId;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final items = pageData.items;

    final startIndex = pageData.totalItems == 0
        ? 0
        : ((pageData.currentPage - 1) * pageData.pageSize) + 1;
    final endIndex = (startIndex + items.length - 1).clamp(0, pageData.totalItems);
    final rowSizeOptions = {8, 12, 20, 50, pageData.pageSize}.toList()..sort();

    return SaasCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 820) {
                return Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        _MobileFeedbackCardItem(
                          item: items[i],
                          isSelected: items[i].id == selectedRecordId,
                          onTap: () => onRecordTap(items[i]),
                        ),
                        if (i < items.length - 1)
                          Divider(height: 20, color: semantic.border),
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
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: semantic.surfaceMuted,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppSpacing.radiusLg),
                      ),
                      border: Border(
                        bottom: BorderSide(color: semantic.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: _HeaderCell('FEEDBACK'),
                        ),
                        SizedBox(
                          width: 112,
                          child: _SortableHeaderCell(
                            label: 'SENTIMENT',
                            active: sortBy == FeedbackSortField.sentiment,
                            descending: sortDescending,
                            onTap: () =>
                                onSortChanged(FeedbackSortField.sentiment),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: _SortableHeaderCell(
                            label: 'CATEGORY / ASPECT',
                            active: sortBy == FeedbackSortField.category,
                            descending: sortDescending,
                            onTap: () =>
                                onSortChanged(FeedbackSortField.category),
                          ),
                        ),
                        SizedBox(
                          width: 102,
                          child: _SortableHeaderCell(
                            label: 'PRIORITY',
                            active: sortBy == FeedbackSortField.priority,
                            descending: sortDescending,
                            onTap: () =>
                                onSortChanged(FeedbackSortField.priority),
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: _SortableHeaderCell(
                            label: 'SOURCE',
                            active: sortBy == FeedbackSortField.source,
                            descending: sortDescending,
                            onTap: () => onSortChanged(FeedbackSortField.source),
                          ),
                        ),
                        SizedBox(
                          width: 100,
                          child: _SortableHeaderCell(
                            label: 'DATE',
                            align: TextAlign.right,
                            active: sortBy == FeedbackSortField.date,
                            descending: sortDescending,
                            onTap: () => onSortChanged(FeedbackSortField.date),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < items.length; i++) ...[
                    _FeedbackTableRow(
                      item: items[i],
                      isSelected: items[i].id == selectedRecordId,
                      onTap: () => onRecordTap(items[i]),
                    ),
                    if (i < items.length - 1)
                      Divider(height: 1, color: semantic.border),
                  ],
                ],
              );
            },
          ),
          Divider(height: 1, color: semantic.border),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 12,
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  pageData.totalItems == 0
                      ? 'Showing 0 records'
                      : 'Showing $startIndex-$endIndex of ${AppFormatters.count(pageData.totalItems)} results',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Rows:', style: theme.textTheme.bodySmall),
                        const SizedBox(width: 6),
                        DropdownButton<int>(
                          value: pageData.pageSize,
                          underline: const SizedBox.shrink(),
                          isDense: true,
                          items: rowSizeOptions
                              .map(
                                (n) => DropdownMenuItem<int>(
                                  value: n,
                                  child: Text('$n'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) onPageSizeChanged(v);
                          },
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Page ${pageData.currentPage} of ${pageData.totalPages}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: semantic.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Previous page',
                          visualDensity: VisualDensity.compact,
                          onPressed: pageData.currentPage > 1
                              ? () => onPageChanged(pageData.currentPage - 1)
                              : null,
                          icon: const Icon(LucideIcons.chevronLeft, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Next page',
                          visualDensity: VisualDensity.compact,
                          onPressed: pageData.currentPage < pageData.totalPages
                              ? () => onPageChanged(pageData.currentPage + 1)
                              : null,
                          icon: const Icon(LucideIcons.chevronRight, size: 17),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading placeholder rows while feedback records load initially.
class FeedbackTableSkeleton extends StatelessWidget {
  const FeedbackTableSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    return SaasCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Loading customer feedback...',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: semantic.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < 5; i++) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 13,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: semantic.surfaceMuted,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 10,
                          width: 140,
                          decoration: BoxDecoration(
                            color: semantic.surfaceMuted,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    height: 22,
                    width: 82,
                    decoration: BoxDecoration(
                      color: semantic.surfaceMuted,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    height: 14,
                    width: 100,
                    decoration: BoxDecoration(
                      color: semantic.surfaceMuted,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
            if (i < 4) Divider(height: 1, color: semantic.border),
          ],
        ],
      ),
    );
  }
}

class _FeedbackTableRow extends StatefulWidget {
  const _FeedbackTableRow({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  final FeedbackItem item;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_FeedbackTableRow> createState() => _FeedbackTableRowState();
}

class _FeedbackTableRowState extends State<_FeedbackTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final item = widget.item;

    final rowBg = widget.isSelected
        ? semantic.primarySoft.withValues(alpha: 0.45)
        : (_hovered ? semantic.surfaceMuted.withValues(alpha: 0.55) : Colors.transparent);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: rowBg,
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 14,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: semantic.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.id} · ${item.customerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantic.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 112,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SentimentBadge(
                      sentiment: item.sentiment,
                      compact: true,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.category,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantic.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (item.aspectSentiments.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              for (final asp in item.aspectSentiments.take(2))
                                _TinyAspectTag(aspect: asp),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 102,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PriorityBadge(priority: item.priority),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SourceBadge(source: item.source),
                  ),
                ),
                SizedBox(
                  width: 100,
                  child: Text(
                    AppFormatters.shortDate(item.submittedAt),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TinyAspectTag extends StatelessWidget {
  const _TinyAspectTag({required this.aspect});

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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        '${aspect.aspect}: ${aspect.sentiment.label}',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: semantic.textMuted,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
    );
  }
}

class _SortableHeaderCell extends StatelessWidget {
  const _SortableHeaderCell({
    required this.label,
    required this.active,
    required this.descending,
    required this.onTap,
    this.align = TextAlign.left,
  });

  final String label;
  final bool active;
  final bool descending;
  final VoidCallback onTap;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final color = active ? AppColors.primary : semantic.textMuted;

    return Tooltip(
      message: 'Sort by ${label.toLowerCase()}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisAlignment: align == TextAlign.right
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.55,
                      ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                active
                    ? (descending
                        ? LucideIcons.arrowDown
                        : LucideIcons.arrowUp)
                    : LucideIcons.arrowUpDown,
                size: 12,
                color: color,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileFeedbackCardItem extends StatelessWidget {
  const _MobileFeedbackCardItem({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  final FeedbackItem item;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? semantic.primarySoft.withValues(alpha: 0.35)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.id} · ${item.customerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppFormatters.shortDate(item.submittedAt),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: semantic.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                SentimentBadge(sentiment: item.sentiment, compact: true),
                PriorityBadge(priority: item.priority),
                SourceBadge(source: item.source),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: semantic.primarySoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.category,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            if (item.aspectSentiments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final asp in item.aspectSentiments.take(3))
                    _TinyAspectTag(aspect: asp),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
