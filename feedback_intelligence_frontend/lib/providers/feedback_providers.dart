import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/feedback_enums.dart';
import '../data/models/feedback_item.dart';
import 'dataset_providers.dart';
import 'repository_providers.dart';

class FeedbackFilterState {
  const FeedbackFilterState({
    this.searchQuery = '',
    this.sentiment,
    this.category,
    this.priority,
    this.aspect,
    this.source,
    this.dateRange,
    this.sortBy = FeedbackSortField.date,
    this.sortDescending = true,
    this.page = 1,
    this.pageSize = 8,
  });

  final String searchQuery;
  final SentimentType? sentiment;
  final String? category;
  final FeedbackPriority? priority;
  final String? aspect;
  final String? source;
  final DateRangePreset? dateRange;
  final FeedbackSortField sortBy;
  final bool sortDescending;
  final int page;
  final int pageSize;

  bool get hasActiveFilters =>
      searchQuery.trim().isNotEmpty ||
      sentiment != null ||
      (category != null && category != 'All') ||
      priority != null ||
      (aspect != null && aspect != 'All') ||
      (source != null && source != 'All') ||
      dateRange != null;

  FeedbackFilterState copyWith({
    String? searchQuery,
    SentimentType? sentiment,
    bool clearSentiment = false,
    String? category,
    bool clearCategory = false,
    FeedbackPriority? priority,
    bool clearPriority = false,
    String? aspect,
    bool clearAspect = false,
    String? source,
    bool clearSource = false,
    DateRangePreset? dateRange,
    bool clearDateRange = false,
    FeedbackSortField? sortBy,
    bool? sortDescending,
    int? page,
    int? pageSize,
  }) {
    return FeedbackFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      sentiment: clearSentiment ? null : (sentiment ?? this.sentiment),
      category: clearCategory ? null : (category ?? this.category),
      priority: clearPriority ? null : (priority ?? this.priority),
      aspect: clearAspect ? null : (aspect ?? this.aspect),
      source: clearSource ? null : (source ?? this.source),
      dateRange: clearDateRange ? null : (dateRange ?? this.dateRange),
      sortBy: sortBy ?? this.sortBy,
      sortDescending: sortDescending ?? this.sortDescending,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }
}

class FeedbackFilterNotifier extends Notifier<FeedbackFilterState> {
  @override
  FeedbackFilterState build() => const FeedbackFilterState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query, page: 1);
  }

  void setSentiment(SentimentType? sentiment) {
    state = state.copyWith(
      sentiment: sentiment,
      clearSentiment: sentiment == null,
      page: 1,
    );
  }

  void setCategory(String? category) {
    final normalized = category == 'All' ? null : category;
    state = state.copyWith(
      category: normalized,
      clearCategory: normalized == null,
      page: 1,
    );
  }

  void setPriority(FeedbackPriority? priority) {
    state = state.copyWith(
      priority: priority,
      clearPriority: priority == null,
      page: 1,
    );
  }

  void setAspect(String? aspect) {
    final normalized = aspect == 'All' ? null : aspect;
    state = state.copyWith(
      aspect: normalized,
      clearAspect: normalized == null,
      page: 1,
    );
  }

  void setSort(FeedbackSortField field) {
    if (state.sortBy == field) {
      state = state.copyWith(sortDescending: !state.sortDescending, page: 1);
    } else {
      state = state.copyWith(sortBy: field, sortDescending: true, page: 1);
    }
  }

  void setSortDescending(bool descending) {
    state = state.copyWith(sortDescending: descending, page: 1);
  }

  void setSource(String? source) {
    final normalized = source == 'All' ? null : source;
    state = state.copyWith(
      source: normalized,
      clearSource: normalized == null,
      page: 1,
    );
  }

  void setDateRange(DateRangePreset? range) {
    state = state.copyWith(
      dateRange: range,
      clearDateRange: range == null,
      page: 1,
    );
  }

  void setPage(int page) {
    state = state.copyWith(page: page);
  }

  void setPageSize(int size) {
    state = state.copyWith(pageSize: size, page: 1);
  }

  void clearAll() {
    state = const FeedbackFilterState();
  }
}

final feedbackFilterProvider =
    NotifierProvider<FeedbackFilterNotifier, FeedbackFilterState>(
  FeedbackFilterNotifier.new,
);

class FeedbackListNotifier extends AsyncNotifier<List<FeedbackItem>> {
  @override
  Future<List<FeedbackItem>> build() async {
    final aspect = ref.watch(feedbackFilterProvider.select((f) => f.aspect));
    return ref.read(feedbackRepositoryProvider).fetchAllFeedback(
          aspect: aspect,
        );
  }

  Future<void> refresh() async {
    final aspect = ref.read(feedbackFilterProvider).aspect;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(feedbackRepositoryProvider).fetchAllFeedback(
            aspect: aspect,
          ),
    );
  }

  Future<int> importCsv(String csvContent) async {
    final imported = await ref
        .read(feedbackRepositoryProvider)
        .importFromCsv(csvContent, mode: 'append');
    await ref.read(datasetProvider.notifier).refreshStatus();
    await refresh();
    return imported;
  }

  Future<void> updateRecord(FeedbackItem updated) async {
    final saved = await ref.read(feedbackRepositoryProvider).updateFeedback(updated);
    final current = state.value ?? const <FeedbackItem>[];
    state = AsyncValue.data([
      for (final item in current)
        if (item.id == saved.id) saved else item,
    ]);
    ref.read(feedbackExplorerProvider.notifier).replaceItemLocally(saved);
  }
}

final feedbackListProvider =
    AsyncNotifierProvider<FeedbackListNotifier, List<FeedbackItem>>(
  FeedbackListNotifier.new,
);

/// Server-paginated, filtered, and sorted provider dedicated to Feedback Management.
class FeedbackExplorerNotifier extends AsyncNotifier<FeedbackPageData> {
  @override
  Future<FeedbackPageData> build() async {
    final filter = ref.watch(feedbackFilterProvider);
    ref.watch(
      datasetProvider.select(
        (d) => '${d.value?.status.dataset?.id}:${d.value?.status.totalRecords}',
      ),
    );
    return ref.read(feedbackRepositoryProvider).fetchFeedbackPage(
          page: filter.page,
          pageSize: filter.pageSize,
          search: filter.searchQuery,
          sentiment: filter.sentiment,
          category: filter.category,
          priority: filter.priority,
          aspect: filter.aspect,
          source: filter.source,
          dateRange: filter.dateRange,
          sortBy: filter.sortBy,
          sortDescending: filter.sortDescending,
        );
  }

  Future<void> refresh() async {
    final filter = ref.read(feedbackFilterProvider);
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(feedbackRepositoryProvider).fetchFeedbackPage(
            page: filter.page,
            pageSize: filter.pageSize,
            search: filter.searchQuery,
            sentiment: filter.sentiment,
            category: filter.category,
            priority: filter.priority,
            aspect: filter.aspect,
            source: filter.source,
            dateRange: filter.dateRange,
            sortBy: filter.sortBy,
            sortDescending: filter.sortDescending,
          ),
    );
  }

  void replaceItemLocally(FeedbackItem updated) {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(current.copyWithItem(updated));
  }

  Future<void> updateRecord(FeedbackItem updated) async {
    final saved =
        await ref.read(feedbackRepositoryProvider).updateFeedback(updated);
    replaceItemLocally(saved);
    ref.invalidate(feedbackListProvider);
  }

  Future<int> importCsv(String csvContent) async {
    final imported = await ref
        .read(feedbackRepositoryProvider)
        .importFromCsv(csvContent, mode: 'append');
    await ref.read(datasetProvider.notifier).refreshStatus();
    ref.invalidate(feedbackListProvider);
    await refresh();
    return imported;
  }
}

final feedbackExplorerProvider =
    AsyncNotifierProvider<FeedbackExplorerNotifier, FeedbackPageData>(
  FeedbackExplorerNotifier.new,
);

final feedbackCategoriesProvider = Provider<List<String>>((ref) {
  final records = ref.watch(feedbackListProvider).value ?? const [];
  return {for (final item in records) item.category}.toList()..sort();
});

final feedbackAspectsProvider = Provider<List<String>>((ref) {
  final records = ref.watch(feedbackListProvider).value ?? const [];
  final set = <String>{
    for (final item in records)
      for (final a in item.aspectSentiments) a.aspect,
  };
  final selected = ref.watch(feedbackFilterProvider.select((f) => f.aspect));
  if (selected != null && selected.isNotEmpty) {
    set.add(selected);
  }
  return set.toList()..sort();
});

final feedbackSourcesProvider = Provider<List<String>>((ref) {
  final records = ref.watch(feedbackListProvider).value ?? const [];
  return {for (final item in records) item.source}.toList()..sort();
});

final filteredFeedbackProvider = Provider<List<FeedbackItem>>((ref) {
  final records = ref.watch(feedbackListProvider).value ?? const [];
  final filter = ref.watch(feedbackFilterProvider);
  final query = filter.searchQuery.trim().toLowerCase();

  DateTime? latestDate;
  if (records.isNotEmpty) {
    latestDate = records
        .map((r) => r.submittedAt)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  final filtered = records.where((item) {
    if (filter.sentiment != null && item.sentiment != filter.sentiment) {
      return false;
    }
    if (filter.category != null && item.category != filter.category) {
      return false;
    }
    if (filter.priority != null && item.priority != filter.priority) {
      return false;
    }
    if (filter.aspect != null) {
      final targetAspect = filter.aspect!.toLowerCase();
      final matchesAspect = item.aspectSentiments.any(
        (a) => a.aspect.toLowerCase() == targetAspect,
      );
      if (!matchesAspect) return false;
    }
    if (filter.source != null && item.source != filter.source) {
      return false;
    }
    if (filter.dateRange != null &&
        filter.dateRange != DateRangePreset.allTime &&
        latestDate != null) {
      final cutoff = latestDate.subtract(
        Duration(days: filter.dateRange!.days),
      );
      if (item.submittedAt.isBefore(cutoff)) {
        return false;
      }
    }
    if (query.isNotEmpty) {
      final matches = item.text.toLowerCase().contains(query) ||
          (item.cleanedText?.toLowerCase().contains(query) ?? false) ||
          item.customerName.toLowerCase().contains(query) ||
          item.customerCompany.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query) ||
          item.aspectSentiments
              .any((a) => a.aspect.toLowerCase().contains(query)) ||
          item.id.toLowerCase().contains(query);
      if (!matches) return false;
    }
    return true;
  }).toList();

  filtered.sort((a, b) {
    final cmp = a.submittedAt.compareTo(b.submittedAt);
    return filter.sortDescending ? -cmp : cmp;
  });
  return filtered;
});

class PaginatedFeedbackResult {
  const PaginatedFeedbackResult({
    required this.items,
    required this.totalItems,
    required this.currentPage,
    required this.totalPages,
    required this.pageSize,
  });

  final List<FeedbackItem> items;
  final int totalItems;
  final int currentPage;
  final int totalPages;
  final int pageSize;
}

final paginatedFeedbackProvider = Provider<PaginatedFeedbackResult>((ref) {
  final filtered = ref.watch(filteredFeedbackProvider);
  final filter = ref.watch(feedbackFilterProvider);
  final totalItems = filtered.length;
  final totalPages =
      totalItems == 0 ? 1 : ((totalItems - 1) ~/ filter.pageSize) + 1;
  final safePage = filter.page.clamp(1, totalPages);
  final start = (safePage - 1) * filter.pageSize;
  final end = (start + filter.pageSize).clamp(0, totalItems);

  return PaginatedFeedbackResult(
    items: start >= totalItems ? const [] : filtered.sublist(start, end),
    totalItems: totalItems,
    currentPage: safePage,
    totalPages: totalPages,
    pageSize: filter.pageSize,
  );
});
