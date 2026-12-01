import 'feedback_enums.dart';

/// Represents a single aspect-level sentiment prediction from the ML ABSA model.
class AspectSentimentItem {
  const AspectSentimentItem({
    required this.aspect,
    required this.sentiment,
    required this.confidence,
    required this.score,
    required this.evidence,
  });

  final String aspect;
  final SentimentType sentiment;
  final double confidence;
  final double score;
  final String evidence;

  factory AspectSentimentItem.fromJson(Map<String, dynamic> json) {
    return AspectSentimentItem(
      aspect: json['aspect'] as String? ?? 'Overall Experience',
      sentiment: SentimentType.fromString(json['sentiment'] as String? ?? ''),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.5,
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      evidence: json['evidence'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'aspect': aspect,
      'sentiment': sentiment.label,
      'confidence': confidence,
      'score': score,
      'evidence': evidence,
    };
  }
}

/// Represents an ingested customer feedback record enriched by the backend NLP/ML pipeline.
class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.text,
    required this.customerName,
    required this.customerCompany,
    required this.customerEmail,
    required this.source,
    required this.sentiment,
    required this.sentimentScore,
    required this.category,
    required this.priority,
    required this.submittedAt,
    this.cleanedText,
    this.mlTokens = const [],
    this.keyPhrases = const [],
    this.aspectSentiments = const [],
    this.vaderCompound,
    this.tags = const [],
    this.status = 'Open',
    this.internalNote,
    this.hasValidDate = true,
    this.ratingRaw,
    this.ratingScale,
    this.metadata = const {},
    this.clusterId,
    this.clusterLabel,
    this.predictionMeta = const {},
    this.verifyHuman = false,
    this.splitRole,
  });

  final String id;
  final String text;
  final String? cleanedText;
  final List<String> mlTokens;
  final List<String> keyPhrases;
  final List<AspectSentimentItem> aspectSentiments;
  final double? vaderCompound;
  final String customerName;
  final String customerCompany;
  final String customerEmail;
  final String source;
  final SentimentType sentiment;
  final double sentimentScore;
  final String category;
  final FeedbackPriority priority;
  final DateTime submittedAt;
  final List<String> tags;
  final String status;
  final String? internalNote;
  final bool hasValidDate;
  final double? ratingRaw;
  final String? ratingScale;
  final Map<String, dynamic> metadata;
  final int? clusterId;
  final String? clusterLabel;
  final Map<String, dynamic> predictionMeta;
  final bool verifyHuman;
  final String? splitRole;

  FeedbackItem copyWith({
    String? id,
    String? text,
    String? cleanedText,
    List<String>? mlTokens,
    List<String>? keyPhrases,
    List<AspectSentimentItem>? aspectSentiments,
    double? vaderCompound,
    String? customerName,
    String? customerCompany,
    String? customerEmail,
    String? source,
    SentimentType? sentiment,
    double? sentimentScore,
    String? category,
    FeedbackPriority? priority,
    DateTime? submittedAt,
    List<String>? tags,
    String? status,
    String? internalNote,
    bool clearInternalNote = false,
    bool? hasValidDate,
    double? ratingRaw,
    String? ratingScale,
    Map<String, dynamic>? metadata,
    int? clusterId,
    String? clusterLabel,
    Map<String, dynamic>? predictionMeta,
    bool? verifyHuman,
    String? splitRole,
  }) {
    return FeedbackItem(
      id: id ?? this.id,
      text: text ?? this.text,
      cleanedText: cleanedText ?? this.cleanedText,
      mlTokens: mlTokens ?? this.mlTokens,
      keyPhrases: keyPhrases ?? this.keyPhrases,
      aspectSentiments: aspectSentiments ?? this.aspectSentiments,
      vaderCompound: vaderCompound ?? this.vaderCompound,
      customerName: customerName ?? this.customerName,
      customerCompany: customerCompany ?? this.customerCompany,
      customerEmail: customerEmail ?? this.customerEmail,
      source: source ?? this.source,
      sentiment: sentiment ?? this.sentiment,
      sentimentScore: sentimentScore ?? this.sentimentScore,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      submittedAt: submittedAt ?? this.submittedAt,
      tags: tags ?? this.tags,
      status: status ?? this.status,
      internalNote:
          clearInternalNote ? null : (internalNote ?? this.internalNote),
      hasValidDate: hasValidDate ?? this.hasValidDate,
      ratingRaw: ratingRaw ?? this.ratingRaw,
      ratingScale: ratingScale ?? this.ratingScale,
      metadata: metadata ?? this.metadata,
      clusterId: clusterId ?? this.clusterId,
      clusterLabel: clusterLabel ?? this.clusterLabel,
      predictionMeta: predictionMeta ?? this.predictionMeta,
      verifyHuman: verifyHuman ?? this.verifyHuman,
      splitRole: splitRole ?? this.splitRole,
    );
  }

  factory FeedbackItem.fromJson(Map<String, dynamic> json) {
    final rawDate = json['submitted_at'] as String? ?? '';
    final parsedDate = DateTime.tryParse(rawDate);
    return FeedbackItem(
      id: json['id'] as String? ?? '',
      text: json['text'] as String? ?? json['raw_text'] as String? ?? '',
      cleanedText: json['cleaned_text'] as String?,
      mlTokens: (json['ml_tokens'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      keyPhrases: (json['key_phrases'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      aspectSentiments: (json['aspect_sentiments'] as List<dynamic>?)
              ?.map(
                (e) => AspectSentimentItem.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      vaderCompound: (json['vader_compound'] as num?)?.toDouble(),
      customerName: json['customer_name'] as String? ?? 'Customer',
      customerCompany: json['customer_company'] as String? ?? 'Uploaded Dataset',
      customerEmail: json['customer_email'] as String? ?? '',
      source: json['source'] as String? ?? 'Uploaded CSV',
      sentiment: SentimentType.fromString(json['sentiment'] as String? ?? ''),
      sentimentScore: (json['sentiment_score'] as num?)?.toDouble() ?? 0.5,
      category: json['category'] as String? ?? 'General Feedback',
      priority: FeedbackPriority.fromString(json['priority'] as String? ?? ''),
      submittedAt: parsedDate ?? DateTime.now(),
      hasValidDate: parsedDate != null && rawDate.trim().isNotEmpty,
      tags: (json['tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      status: json['status'] as String? ?? 'Open',
      internalNote: json['internal_note'] as String?,
      ratingRaw: (json['rating_raw'] as num?)?.toDouble(),
      ratingScale: json['rating_scale'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>? ?? const {},
      clusterId: (json['cluster_id'] as num?)?.toInt(),
      clusterLabel: json['cluster_label'] as String?,
      predictionMeta:
          json['prediction_meta'] as Map<String, dynamic>? ?? const {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'cleaned_text': cleanedText,
      'ml_tokens': mlTokens,
      'key_phrases': keyPhrases,
      'aspect_sentiments': aspectSentiments.map((e) => e.toJson()).toList(),
      'vader_compound': vaderCompound,
      'customer_name': customerName,
      'customer_company': customerCompany,
      'customer_email': customerEmail,
      'source': source,
      'sentiment': sentiment.label,
      'sentiment_score': sentimentScore,
      'category': category,
      'priority': priority.label,
      'submitted_at': submittedAt.toIso8601String(),
      'tags': tags,
      'status': status,
      'internal_note': internalNote,
    };
  }
}

enum FeedbackSortField {
  date('date', 'Date'),
  sentiment('sentiment', 'Sentiment'),
  priority('priority', 'Priority'),
  category('category', 'Category'),
  source('source', 'Source');

  const FeedbackSortField(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Paginated, filtered, sorted feedback payload paired with server-computed
/// sentiment statistics and distinct filter options.
class FeedbackPageData {
  const FeedbackPageData({
    required this.hasData,
    required this.datasetTotal,
    required this.totalItems,
    required this.currentPage,
    required this.totalPages,
    required this.pageSize,
    required this.statsTotalCount,
    required this.positiveCount,
    required this.negativeCount,
    required this.neutralCount,
    required this.categories,
    required this.priorities,
    required this.sources,
    required this.searchSuggestions,
    required this.items,
  });

  const FeedbackPageData.empty()
      : hasData = false,
        datasetTotal = 0,
        totalItems = 0,
        currentPage = 1,
        totalPages = 1,
        pageSize = 8,
        statsTotalCount = 0,
        positiveCount = 0,
        negativeCount = 0,
        neutralCount = 0,
        categories = const [],
        priorities = const [],
        sources = const [],
        searchSuggestions = const [],
        items = const [];

  final bool hasData;
  final int datasetTotal;
  final int totalItems;
  final int currentPage;
  final int totalPages;
  final int pageSize;
  final int statsTotalCount;
  final int positiveCount;
  final int negativeCount;
  final int neutralCount;
  final List<String> categories;
  final List<String> priorities;
  final List<String> sources;
  final List<String> searchSuggestions;
  final List<FeedbackItem> items;

  double get positivePercent =>
      statsTotalCount == 0 ? 0 : (positiveCount / statsTotalCount) * 100;
  double get negativePercent =>
      statsTotalCount == 0 ? 0 : (negativeCount / statsTotalCount) * 100;
  double get neutralPercent =>
      statsTotalCount == 0 ? 0 : (neutralCount / statsTotalCount) * 100;

  FeedbackPageData copyWithItem(FeedbackItem updated) {
    return FeedbackPageData(
      hasData: hasData,
      datasetTotal: datasetTotal,
      totalItems: totalItems,
      currentPage: currentPage,
      totalPages: totalPages,
      pageSize: pageSize,
      statsTotalCount: statsTotalCount,
      positiveCount: positiveCount,
      negativeCount: negativeCount,
      neutralCount: neutralCount,
      categories: categories,
      priorities: priorities,
      sources: sources,
      searchSuggestions: searchSuggestions,
      items: [
        for (final item in items)
          if (item.id == updated.id) updated else item,
      ],
    );
  }
}
