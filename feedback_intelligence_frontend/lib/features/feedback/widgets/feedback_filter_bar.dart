import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../data/models/feedback_item.dart';
import '../../../providers/feedback_providers.dart';
import '../../../shared/widgets/saas_card.dart';

/// Prominent search and intuitive filter suite for investigating customer feedback.
class FeedbackFilterBar extends ConsumerStatefulWidget {
  const FeedbackFilterBar({
    super.key,
    required this.pageData,
    this.isRefreshing = false,
  });

  final FeedbackPageData pageData;
  final bool isRefreshing;

  @override
  ConsumerState<FeedbackFilterBar> createState() => _FeedbackFilterBarState();
}

class _FeedbackFilterBarState extends ConsumerState<FeedbackFilterBar> {
  late final TextEditingController _searchController;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(feedbackFilterProvider).searchQuery,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) {
        ref.read(feedbackFilterProvider.notifier).setSearchQuery(value);
      }
    });
    setState(() {});
  }

  void _applySuggestion(String query) {
    _debounce?.cancel();
    _searchController.text = query;
    _searchController.selection = TextSelection.collapsed(offset: query.length);
    ref.read(feedbackFilterProvider.notifier).setSearchQuery(query);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(feedbackFilterProvider);
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final pageData = widget.pageData;

    if (_searchController.text != filter.searchQuery &&
        filter.searchQuery.isEmpty) {
      _searchController.text = '';
    }

    final categories = {
      ...pageData.categories,
      if (filter.category != null) filter.category!,
    }.toList()
      ..sort();

    final sources = {
      ...pageData.sources,
      if (filter.source != null) filter.source!,
    }.toList()
      ..sort();

    final safeCategory =
        (filter.category != null && categories.contains(filter.category))
            ? filter.category!
            : 'All';
    final safeSource = (filter.source != null && sources.contains(filter.source))
        ? filter.source!
        : 'All';

    final suggestions = pageData.searchSuggestions
        .where((s) => s.trim().isNotEmpty && s != 'General Feedback')
        .take(5)
        .toList();

    final activeChips = <(String, VoidCallback)>[
      if (filter.searchQuery.trim().isNotEmpty)
        (
          'Search: "${filter.searchQuery.trim()}"',
          () {
            _debounce?.cancel();
            _searchController.clear();
            ref.read(feedbackFilterProvider.notifier).setSearchQuery('');
          },
        ),
      if (filter.sentiment != null)
        (
          'Sentiment: ${filter.sentiment!.label}',
          () => ref.read(feedbackFilterProvider.notifier).setSentiment(null),
        ),
      if (filter.category != null)
        (
          'Category: ${filter.category!}',
          () => ref.read(feedbackFilterProvider.notifier).setCategory(null),
        ),
      if (filter.priority != null)
        (
          'Priority: ${filter.priority!.label}',
          () => ref.read(feedbackFilterProvider.notifier).setPriority(null),
        ),
      if (filter.aspect != null)
        (
          'Aspect: ${filter.aspect!}',
          () => ref.read(feedbackFilterProvider.notifier).setAspect(null),
        ),
      if (filter.source != null)
        (
          'Source: ${filter.source!}',
          () => ref.read(feedbackFilterProvider.notifier).setSource(null),
        ),
      if (filter.dateRange != null)
        (
          'Date: ${filter.dateRange!.label}',
          () => ref.read(feedbackFilterProvider.notifier).setDateRange(null),
        ),
    ];

    return SaasCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            onSubmitted: (value) {
              _debounce?.cancel();
              ref.read(feedbackFilterProvider.notifier).setSearchQuery(value);
            },
            decoration: InputDecoration(
              hintText:
                  'Search feedback, customer ID, keywords, or feedback ID...',
              prefixIcon: Icon(
                LucideIcons.search,
                size: 17,
                color: semantic.textMuted,
              ),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        ref
                            .read(feedbackFilterProvider.notifier)
                            .setSearchQuery('');
                        setState(() {});
                      },
                      icon: const Icon(LucideIcons.x, size: 15),
                    )
                  : null,
            ),
          ),
          if (widget.isRefreshing) ...[
            const SizedBox(height: 6),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(99)),
              child: LinearProgressIndicator(minHeight: 2.5),
            ),
          ],
          if (_searchController.text.isEmpty && suggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Quick search:',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                for (final term in suggestions)
                  ActionChip(
                    label: Text(
                      term,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: semantic.textSecondary,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _applySuggestion(term),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final compactWidth = constraints.maxWidth < 520
                  ? (constraints.maxWidth - 10) / 2
                  : null;

              Widget filterBox(double desktopW, Widget child) {
                return SizedBox(
                  width: compactWidth ?? desktopW,
                  child: child,
                );
              }

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  filterBox(
                    165,
                    DropdownButtonFormField<SentimentType?>(
                      initialValue: filter.sentiment,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Sentiment',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<SentimentType?>(
                          value: null,
                          child: Text(
                            'All sentiments',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final s in SentimentType.values)
                          DropdownMenuItem<SentimentType?>(
                            value: s,
                            child: Text(s.label, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) {
                        ref
                            .read(feedbackFilterProvider.notifier)
                            .setSentiment(value);
                      },
                    ),
                  ),
                  filterBox(
                    195,
                    DropdownButtonFormField<String>(
                      initialValue: safeCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: 'All',
                          child: Text(
                            'All categories',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final c in categories)
                          DropdownMenuItem<String>(
                            value: c,
                            child: Text(c, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) {
                        ref
                            .read(feedbackFilterProvider.notifier)
                            .setCategory(value);
                      },
                    ),
                  ),
                  filterBox(
                    155,
                    DropdownButtonFormField<FeedbackPriority?>(
                      initialValue: filter.priority,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<FeedbackPriority?>(
                          value: null,
                          child: Text(
                            'All priorities',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final p in FeedbackPriority.values)
                          DropdownMenuItem<FeedbackPriority?>(
                            value: p,
                            child: Text(p.label, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) {
                        ref
                            .read(feedbackFilterProvider.notifier)
                            .setPriority(value);
                      },
                    ),
                  ),
                  filterBox(
                    175,
                    DropdownButtonFormField<String>(
                      initialValue: safeSource,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Source',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: 'All',
                          child: Text(
                            'All sources',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final src in sources)
                          DropdownMenuItem<String>(
                            value: src,
                            child: Text(src, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) {
                        ref
                            .read(feedbackFilterProvider.notifier)
                            .setSource(value);
                      },
                    ),
                  ),
                  filterBox(
                    170,
                    DropdownButtonFormField<DateRangePreset?>(
                      initialValue: filter.dateRange,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Date Range',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<DateRangePreset?>(
                          value: null,
                          child: Text(
                            'All dates',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final preset in DateRangePreset.values)
                          DropdownMenuItem<DateRangePreset?>(
                            value: preset,
                            child: Text(
                              preset.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        ref
                            .read(feedbackFilterProvider.notifier)
                            .setDateRange(value);
                      },
                    ),
                  ),
                  if (filter.hasActiveFilters)
                    TextButton.icon(
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        ref.read(feedbackFilterProvider.notifier).clearAll();
                      },
                      icon: const Icon(LucideIcons.rotateCcw, size: 14),
                      label: const Text('Clear Filters'),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: semantic.border),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                pageData.totalItems == pageData.datasetTotal
                    ? '${AppFormatters.count(pageData.totalItems)} matching results'
                    : '${AppFormatters.count(pageData.totalItems)} of ${AppFormatters.count(pageData.datasetTotal)} feedback records',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: semantic.textPrimary,
                ),
              ),
              for (final (label, onRemove) in activeChips)
                InputChip(
                  label: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                  backgroundColor: semantic.primarySoft,
                  side: const BorderSide(color: AppColors.primaryBorder),
                  deleteIcon: const Icon(
                    LucideIcons.x,
                    size: 13,
                    color: AppColors.primary,
                  ),
                  onDeleted: onRemove,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
