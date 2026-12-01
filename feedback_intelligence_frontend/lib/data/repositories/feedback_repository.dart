import '../../core/constants/api_config.dart';
import '../models/dataset_models.dart';
import '../models/feedback_enums.dart';
import '../models/feedback_item.dart';
import 'api_client.dart';

/// Contract for backend-processed feedback retrieval, triage updates, and CSV ingestion.
abstract interface class FeedbackRepository {
  Future<List<FeedbackItem>> fetchAllFeedback({String? aspect});

  Future<FeedbackPageData> fetchFeedbackPage({
    int page = 1,
    int pageSize = 8,
    String? search,
    SentimentType? sentiment,
    String? category,
    FeedbackPriority? priority,
    String? aspect,
    String? source,
    DateRangePreset? dateRange,
    FeedbackSortField sortBy = FeedbackSortField.date,
    bool sortDescending = true,
  });

  Future<FeedbackItem> fetchFeedbackDetail(String feedbackId);

  Future<int> importFromCsv(
    String csvContent, {
    String filename = 'uploaded_feedback.csv',
    String mode = 'append',
  });

  Future<FeedbackItem> updateFeedback(FeedbackItem updated);
}

class ApiFeedbackRepository implements FeedbackRepository {
  const ApiFeedbackRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<FeedbackItem>> fetchAllFeedback({String? aspect}) async {
    final queryParams = <String, String>{};
    if (aspect != null && aspect.trim().isNotEmpty && aspect != 'All') {
      queryParams['aspect'] = aspect.trim();
    }
    final json = await _client.getJson(
      ApiConfig.feedbackEndpoint,
      queryParams: queryParams.isEmpty ? null : queryParams,
    );
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return rawItems
        .map((e) => FeedbackItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<FeedbackPageData> fetchFeedbackPage({
    int page = 1,
    int pageSize = 8,
    String? search,
    SentimentType? sentiment,
    String? category,
    FeedbackPriority? priority,
    String? aspect,
    String? source,
    DateRangePreset? dateRange,
    FeedbackSortField sortBy = FeedbackSortField.date,
    bool sortDescending = true,
  }) async {
    final queryParams = <String, String>{
      'page': '$page',
      'page_size': '$pageSize',
      'sort_by': sortBy.apiValue,
      'sort_order': sortDescending ? 'desc' : 'asc',
    };
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    if (sentiment != null) {
      queryParams['sentiment'] = sentiment.label;
    }
    if (category != null && category.trim().isNotEmpty && category != 'All') {
      queryParams['category'] = category.trim();
    }
    if (priority != null) {
      queryParams['priority'] = priority.label;
    }
    if (aspect != null && aspect.trim().isNotEmpty && aspect != 'All') {
      queryParams['aspect'] = aspect.trim();
    }
    if (source != null && source.trim().isNotEmpty && source != 'All') {
      queryParams['source'] = source.trim();
    }
    if (dateRange != null && dateRange != DateRangePreset.allTime) {
      queryParams['date_range'] = dateRange.apiValue;
    }

    final json = await _client.getJson(
      ApiConfig.feedbackEndpoint,
      queryParams: queryParams,
    );
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final parsedItems = rawItems
        .map((e) => FeedbackItem.fromJson(e as Map<String, dynamic>))
        .toList();

    final sentimentCounts = json['sentiment_counts'] as Map<String, dynamic>?;
    if (sentimentCounts != null) {
      final totalItems = (json['total'] as num?)?.toInt() ?? parsedItems.length;
      final effectivePageSize =
          ((json['page_size'] as num?)?.toInt() ?? pageSize).clamp(1, 200);
      final totalPages = totalItems == 0
          ? 1
          : ((totalItems - 1) ~/ effectivePageSize) + 1;
      final safePage =
          ((json['page'] as num?)?.toInt() ?? page).clamp(1, totalPages);

      return FeedbackPageData(
        hasData: json['has_data'] as bool? ??
            (((json['dataset_total'] as num?)?.toInt() ?? totalItems) > 0),
        datasetTotal: (json['dataset_total'] as num?)?.toInt() ?? totalItems,
        totalItems: totalItems,
        currentPage: safePage,
        totalPages: totalPages,
        pageSize: effectivePageSize,
        statsTotalCount: (sentimentCounts['total'] as num?)?.toInt() ?? 0,
        positiveCount: (sentimentCounts['Positive'] as num?)?.toInt() ?? 0,
        negativeCount: (sentimentCounts['Negative'] as num?)?.toInt() ?? 0,
        neutralCount: (sentimentCounts['Neutral'] as num?)?.toInt() ?? 0,
        categories: (json['categories'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        priorities: (json['priorities'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        sources: (json['sources'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        searchSuggestions:
            (json['search_suggestions'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toList(),
        items: parsedItems,
      );
    }

    // Fallback when talking to simplified unpaginated stubs/endpoints.
    return _buildClientFallbackPage(
      allRecords: parsedItems,
      reportedTotal: (json['total'] as num?)?.toInt() ?? parsedItems.length,
      page: page,
      pageSize: pageSize,
      search: search,
      sentiment: sentiment,
      category: category,
      priority: priority,
      aspect: aspect,
      source: source,
      dateRange: dateRange,
      sortBy: sortBy,
      sortDescending: sortDescending,
    );
  }

  FeedbackPageData _buildClientFallbackPage({
    required List<FeedbackItem> allRecords,
    required int reportedTotal,
    required int page,
    required int pageSize,
    String? search,
    SentimentType? sentiment,
    String? category,
    FeedbackPriority? priority,
    String? aspect,
    String? source,
    DateRangePreset? dateRange,
    required FeedbackSortField sortBy,
    required bool sortDescending,
  }) {
    final query = (search ?? '').trim().toLowerCase();
    DateTime? latestDate;
    if (allRecords.isNotEmpty) {
      latestDate = allRecords
          .map((r) => r.submittedAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    final baseFiltered = allRecords.where((item) {
      if (category != null && category != 'All' && item.category != category) {
        return false;
      }
      if (priority != null && item.priority != priority) {
        return false;
      }
      if (aspect != null && aspect != 'All') {
        final target = aspect.toLowerCase();
        if (!item.aspectSentiments
            .any((a) => a.aspect.toLowerCase() == target)) {
          return false;
        }
      }
      if (source != null && source != 'All' && item.source != source) {
        return false;
      }
      if (dateRange != null &&
          dateRange != DateRangePreset.allTime &&
          latestDate != null) {
        final cutoff = latestDate.subtract(Duration(days: dateRange.days));
        if (item.submittedAt.isBefore(cutoff)) return false;
      }
      if (query.isNotEmpty) {
        final matches = item.text.toLowerCase().contains(query) ||
            (item.cleanedText?.toLowerCase().contains(query) ?? false) ||
            item.customerName.toLowerCase().contains(query) ||
            item.customerCompany.toLowerCase().contains(query) ||
            item.customerEmail.toLowerCase().contains(query) ||
            item.category.toLowerCase().contains(query) ||
            item.keyPhrases.any((k) => k.toLowerCase().contains(query)) ||
            item.aspectSentiments
                .any((a) => a.aspect.toLowerCase().contains(query)) ||
            item.id.toLowerCase().contains(query);
        if (!matches) return false;
      }
      return true;
    }).toList();

    final posCount =
        baseFiltered.where((r) => r.sentiment == SentimentType.positive).length;
    final negCount =
        baseFiltered.where((r) => r.sentiment == SentimentType.negative).length;
    final neuCount =
        baseFiltered.where((r) => r.sentiment == SentimentType.neutral).length;

    final filtered = sentiment == null
        ? baseFiltered
        : baseFiltered.where((r) => r.sentiment == sentiment).toList();

    int priWeight(FeedbackPriority p) => switch (p) {
          FeedbackPriority.critical => 4,
          FeedbackPriority.high => 3,
          FeedbackPriority.medium => 2,
          FeedbackPriority.low => 1,
        };

    filtered.sort((a, b) {
      final cmp = switch (sortBy) {
        FeedbackSortField.date => a.submittedAt.compareTo(b.submittedAt),
        FeedbackSortField.sentiment =>
          a.sentiment.label.compareTo(b.sentiment.label),
        FeedbackSortField.priority =>
          priWeight(a.priority).compareTo(priWeight(b.priority)),
        FeedbackSortField.category => a.category.compareTo(b.category),
        FeedbackSortField.source => a.source.compareTo(b.source),
      };
      return sortDescending ? -cmp : cmp;
    });

    final totalItems = filtered.length;
    final totalPages =
        totalItems == 0 ? 1 : ((totalItems - 1) ~/ pageSize) + 1;
    final safePage = page.clamp(1, totalPages);
    final start = (safePage - 1) * pageSize;
    final end = (start + pageSize).clamp(0, totalItems);
    final pageSlice =
        start >= totalItems ? const <FeedbackItem>[] : filtered.sublist(start, end);

    final cats = {for (final r in allRecords) r.category}.toList()..sort();
    final srcs = {for (final r in allRecords) r.source}.toList()..sort();
    final pris = {for (final r in allRecords) r.priority}.toList()
      ..sort((a, b) => priWeight(b).compareTo(priWeight(a)));

    return FeedbackPageData(
      hasData: allRecords.isNotEmpty || reportedTotal > 0,
      datasetTotal: allRecords.isNotEmpty ? allRecords.length : reportedTotal,
      totalItems: totalItems,
      currentPage: safePage,
      totalPages: totalPages,
      pageSize: pageSize,
      statsTotalCount: baseFiltered.length,
      positiveCount: posCount,
      negativeCount: negCount,
      neutralCount: neuCount,
      categories: cats,
      priorities: [for (final p in pris) p.label],
      sources: srcs,
      searchSuggestions: cats.take(6).toList(),
      items: pageSlice,
    );
  }

  @override
  Future<FeedbackItem> fetchFeedbackDetail(String feedbackId) async {
    final json = await _client.getJson(
      '${ApiConfig.feedbackEndpoint}/${Uri.encodeComponent(feedbackId)}',
    );
    return FeedbackItem.fromJson(json);
  }

  @override
  Future<int> importFromCsv(
    String csvContent, {
    String filename = 'uploaded_feedback.csv',
    String mode = 'append',
  }) async {
    final json = await _client.postJson(
      ApiConfig.datasetUploadTextEndpoint,
      body: {
        'filename': filename,
        'content': csvContent,
        'mode': mode,
      },
    );

    if (json.containsKey('job_id')) {
      var job = IngestionJobStatus.fromJson(json);
      while (!job.isCompleted && !job.isFailed) {
        await Future<void>.delayed(const Duration(milliseconds: 220));
        final poll = await _client.getJson(
          '${ApiConfig.datasetJobsEndpoint}/${job.jobId}',
        );
        job = IngestionJobStatus.fromJson(poll);
      }
      if (job.isFailed) {
        throw ApiException(job.error ?? 'Import failed.');
      }
      final ds = job.result?.dataset;
      return ds?.newlyProcessedCount ?? ds?.rowCount ?? 0;
    }

    final ds = json['dataset'] as Map<String, dynamic>? ?? const {};
    return (ds['newly_processed_count'] as num?)?.toInt() ??
        (ds['row_count'] as num?)?.toInt() ??
        0;
  }

  @override
  Future<FeedbackItem> updateFeedback(FeedbackItem updated) async {
    final json = await _client.patchJson(
      '${ApiConfig.feedbackEndpoint}/${updated.id}',
      body: {
        'sentiment': updated.sentiment.label,
        'category': updated.category,
        'priority': updated.priority.label,
        'status': updated.status,
        'internal_note': updated.internalNote,
        'verify_human': updated.verifyHuman,
        'split_role': ?updated.splitRole,
      },
    );
    return FeedbackItem.fromJson(json);
  }
}
