import 'feedback_item.dart';

class SentimentTrendPoint {
  const SentimentTrendPoint({
    required this.label,
    required this.positive,
    required this.negative,
    required this.neutral,
  });

  final String label;
  final int positive;
  final int negative;
  final int neutral;

  factory SentimentTrendPoint.fromJson(Map<String, dynamic> json) {
    return SentimentTrendPoint(
      label: json['label'] as String? ?? '',
      positive: (json['positive'] as num?)?.toInt() ?? 0,
      negative: (json['negative'] as num?)?.toInt() ?? 0,
      neutral: (json['neutral'] as num?)?.toInt() ?? 0,
    );
  }
}

class TopIssueItem {
  const TopIssueItem({
    required this.title,
    required this.percentage,
    required this.count,
    required this.category,
    this.negativeCount = 0,
    this.positiveCount = 0,
    this.neutralCount = 0,
    this.totalCount = 0,
    this.negativeRate = 0,
    this.negativeShare = 0,
    this.severityScore = 0,
    this.priority = 'Medium',
    this.problemScore = 0,
    this.trendDelta,
    this.trendDirection = 'insufficient_data',
    this.commonPhrases = const [],
  });

  final String title;
  final double percentage;
  final int count;
  final String category;
  final int negativeCount;
  final int positiveCount;
  final int neutralCount;
  final int totalCount;
  final double negativeRate;
  final double negativeShare;
  final double severityScore;
  final String priority;
  final double problemScore;
  final double? trendDelta;
  final String trendDirection;
  final List<String> commonPhrases;

  int get effectiveNegativeCount => negativeCount > 0 ? negativeCount : count;
  double get effectiveNegativeRate =>
      negativeRate > 0 ? negativeRate : percentage;

  factory TopIssueItem.fromJson(Map<String, dynamic> json) {
    final count = (json['count'] as num?)?.toInt() ?? 0;
    final pct = (json['percentage'] as num?)?.toDouble() ?? 0;
    final negCount = (json['negative_count'] as num?)?.toInt() ?? count;
    final negRate = (json['negative_rate'] as num?)?.toDouble() ?? pct;
    return TopIssueItem(
      title: json['title'] as String? ?? '',
      percentage: pct,
      count: count,
      category: json['category'] as String? ?? '',
      negativeCount: negCount,
      positiveCount: (json['positive_count'] as num?)?.toInt() ?? 0,
      neutralCount: (json['neutral_count'] as num?)?.toInt() ?? 0,
      totalCount: (json['total_count'] as num?)?.toInt() ?? count,
      negativeRate: negRate,
      negativeShare: (json['negative_share'] as num?)?.toDouble() ?? pct,
      severityScore: (json['severity_score'] as num?)?.toDouble() ?? 0,
      priority: json['priority'] as String? ?? 'Medium',
      problemScore: (json['problem_score'] as num?)?.toDouble() ?? 0,
      trendDelta: (json['trend_delta'] as num?)?.toDouble(),
      trendDirection:
          json['trend_direction'] as String? ?? 'insufficient_data',
      commonPhrases: (json['common_phrases'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class SourceSentimentBreakdown {
  const SourceSentimentBreakdown({
    required this.source,
    required this.positive,
    required this.negative,
    required this.neutral,
  });

  final String source;
  final int positive;
  final int negative;
  final int neutral;

  int get total => positive + negative + neutral;

  factory SourceSentimentBreakdown.fromJson(Map<String, dynamic> json) {
    return SourceSentimentBreakdown(
      source: json['source'] as String? ?? 'Unknown',
      positive: (json['positive'] as num?)?.toInt() ?? 0,
      negative: (json['negative'] as num?)?.toInt() ?? 0,
      neutral: (json['neutral'] as num?)?.toInt() ?? 0,
    );
  }
}

class DashboardOverview {
  const DashboardOverview({
    required this.hasData,
    required this.totalFeedback,
    required this.positiveFeedback,
    required this.negativeFeedback,
    required this.neutralFeedback,
    required this.totalDeltaPercent,
    required this.positiveDeltaPercent,
    required this.negativeDeltaPercent,
    required this.neutralDeltaPercent,
    required this.previousTotal,
    required this.previousPositive,
    required this.previousNegative,
    required this.previousNeutral,
    required this.trendSeries,
    required this.topIssues,
    required this.recentFeedback,
    this.negativeSpikeAlert,
    this.hasValidDates = true,
    this.ratingSummary = const {},
    this.clustersOverview = const [],
  });

  const DashboardOverview.empty()
      : hasData = false,
        totalFeedback = 0,
        positiveFeedback = 0,
        negativeFeedback = 0,
        neutralFeedback = 0,
        totalDeltaPercent = 0,
        positiveDeltaPercent = 0,
        negativeDeltaPercent = 0,
        neutralDeltaPercent = 0,
        previousTotal = 0,
        previousPositive = 0,
        previousNegative = 0,
        previousNeutral = 0,
        trendSeries = const [],
        topIssues = const [],
        recentFeedback = const [],
        negativeSpikeAlert = null,
        hasValidDates = true,
        ratingSummary = const {},
        clustersOverview = const [];

  final bool hasData;
  final int totalFeedback;
  final int positiveFeedback;
  final int negativeFeedback;
  final int neutralFeedback;
  final double totalDeltaPercent;
  final double positiveDeltaPercent;
  final double negativeDeltaPercent;
  final double neutralDeltaPercent;
  final int previousTotal;
  final int previousPositive;
  final int previousNegative;
  final int previousNeutral;
  final List<SentimentTrendPoint> trendSeries;
  final List<TopIssueItem> topIssues;
  final List<FeedbackItem> recentFeedback;
  final String? negativeSpikeAlert;
  final bool hasValidDates;
  final Map<String, dynamic> ratingSummary;
  final List<Map<String, dynamic>> clustersOverview;

  double get positivePercent =>
      totalFeedback == 0 ? 0 : (positiveFeedback / totalFeedback) * 100;
  double get negativePercent =>
      totalFeedback == 0 ? 0 : (negativeFeedback / totalFeedback) * 100;
  double get neutralPercent =>
      totalFeedback == 0 ? 0 : (neutralFeedback / totalFeedback) * 100;

  factory DashboardOverview.fromJson(Map<String, dynamic> json) {
    final trends = json['trend_series'] as List<dynamic>? ?? const [];
    final issues = json['top_issues'] as List<dynamic>? ?? const [];
    final recent = json['recent_feedback'] as List<dynamic>? ?? const [];
    return DashboardOverview(
      hasData: json['has_data'] as bool? ?? false,
      totalFeedback: (json['total_feedback'] as num?)?.toInt() ?? 0,
      positiveFeedback: (json['positive_feedback'] as num?)?.toInt() ?? 0,
      negativeFeedback: (json['negative_feedback'] as num?)?.toInt() ?? 0,
      neutralFeedback: (json['neutral_feedback'] as num?)?.toInt() ?? 0,
      totalDeltaPercent: (json['total_delta_percent'] as num?)?.toDouble() ?? 0,
      positiveDeltaPercent:
          (json['positive_delta_percent'] as num?)?.toDouble() ?? 0,
      negativeDeltaPercent:
          (json['negative_delta_percent'] as num?)?.toDouble() ?? 0,
      neutralDeltaPercent:
          (json['neutral_delta_percent'] as num?)?.toDouble() ?? 0,
      previousTotal: (json['previous_total'] as num?)?.toInt() ?? 0,
      previousPositive: (json['previous_positive'] as num?)?.toInt() ?? 0,
      previousNegative: (json['previous_negative'] as num?)?.toInt() ?? 0,
      previousNeutral: (json['previous_neutral'] as num?)?.toInt() ?? 0,
      trendSeries: trends
          .map((e) => SentimentTrendPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      topIssues: issues
          .map((e) => TopIssueItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentFeedback: recent
          .map((e) => FeedbackItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      negativeSpikeAlert: json['negative_spike_alert'] as String?,
      hasValidDates: json['has_valid_dates'] as bool? ?? true,
      ratingSummary: json['rating_summary'] as Map<String, dynamic>? ?? const {},
      clustersOverview: (json['clusters_overview'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

class AbsaModelInfo {
  const AbsaModelInfo({
    required this.modelType,
    required this.aspectExtractor,
    required this.trainingSamples,
    required this.vocabSize,
    required this.numAspects,
    this.validationAccuracy,
  });

  final String modelType;
  final String aspectExtractor;
  final int trainingSamples;
  final int vocabSize;
  final int numAspects;
  final double? validationAccuracy;

  factory AbsaModelInfo.fromJson(Map<String, dynamic> json) {
    return AbsaModelInfo(
      modelType: json['model_type'] as String? ??
          'TF-IDF + Lexicon LogisticRegression',
      aspectExtractor: json['aspect_extractor'] as String? ??
          'TF-IDF + NMF Latent Aspect Discovery',
      trainingSamples: (json['training_samples'] as num?)?.toInt() ?? 0,
      vocabSize: (json['vocab_size'] as num?)?.toInt() ?? 0,
      numAspects: (json['num_aspects'] as num?)?.toInt() ?? 0,
      validationAccuracy: (json['validation_accuracy'] as num?)?.toDouble(),
    );
  }
}

class AspectSentimentSummary {
  const AspectSentimentSummary({
    required this.aspect,
    required this.totalMentions,
    required this.positive,
    required this.negative,
    required this.neutral,
    required this.positivePercent,
    required this.negativePercent,
    required this.neutralPercent,
    required this.avgScore,
    required this.avgConfidence,
    required this.netSentiment,
    required this.keywords,
    required this.samplePositive,
    required this.sampleNegative,
  });

  final String aspect;
  final int totalMentions;
  final int positive;
  final int negative;
  final int neutral;
  final double positivePercent;
  final double negativePercent;
  final double neutralPercent;
  final double avgScore;
  final double avgConfidence;
  final double netSentiment;
  final List<String> keywords;
  final List<String> samplePositive;
  final List<String> sampleNegative;

  factory AspectSentimentSummary.fromJson(Map<String, dynamic> json) {
    return AspectSentimentSummary(
      aspect: json['aspect'] as String? ?? 'Overall Experience',
      totalMentions: (json['total_mentions'] as num?)?.toInt() ?? 0,
      positive: (json['positive'] as num?)?.toInt() ?? 0,
      negative: (json['negative'] as num?)?.toInt() ?? 0,
      neutral: (json['neutral'] as num?)?.toInt() ?? 0,
      positivePercent: (json['positive_percent'] as num?)?.toDouble() ?? 0,
      negativePercent: (json['negative_percent'] as num?)?.toDouble() ?? 0,
      neutralPercent: (json['neutral_percent'] as num?)?.toDouble() ?? 0,
      avgScore: (json['avg_score'] as num?)?.toDouble() ?? 0,
      avgConfidence: (json['avg_confidence'] as num?)?.toDouble() ?? 0.5,
      netSentiment: (json['net_sentiment'] as num?)?.toDouble() ?? 0,
      keywords: (json['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      samplePositive: (json['sample_positive'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      sampleNegative: (json['sample_negative'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class AspectSentimentAnalytics {
  const AspectSentimentAnalytics({
    required this.hasData,
    required this.totalRecords,
    required this.recordsWithAspects,
    required this.totalAspectMentions,
    required this.aspects,
    this.modelInfo,
  });

  const AspectSentimentAnalytics.empty()
      : hasData = false,
        totalRecords = 0,
        recordsWithAspects = 0,
        totalAspectMentions = 0,
        aspects = const [],
        modelInfo = null;

  final bool hasData;
  final int totalRecords;
  final int recordsWithAspects;
  final int totalAspectMentions;
  final List<AspectSentimentSummary> aspects;
  final AbsaModelInfo? modelInfo;

  factory AspectSentimentAnalytics.fromJson(Map<String, dynamic> json) {
    final rawAspects = json['aspects'] as List<dynamic>? ?? const [];
    final rawModel = json['model_info'] as Map<String, dynamic>?;
    return AspectSentimentAnalytics(
      hasData: json['has_data'] as bool? ?? false,
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      recordsWithAspects: (json['records_with_aspects'] as num?)?.toInt() ?? 0,
      totalAspectMentions:
          (json['total_aspect_mentions'] as num?)?.toInt() ?? 0,
      aspects: rawAspects
          .map(
            (e) => AspectSentimentSummary.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      modelInfo: rawModel == null ? null : AbsaModelInfo.fromJson(rawModel),
    );
  }
}

class AbsaTextAnalysisResult {
  const AbsaTextAnalysisResult({
    required this.text,
    required this.aspects,
    this.modelInfo,
  });

  final String text;
  final List<AspectSentimentItem> aspects;
  final AbsaModelInfo? modelInfo;

  factory AbsaTextAnalysisResult.fromJson(Map<String, dynamic> json) {
    final rawAspects = json['aspects'] as List<dynamic>? ?? const [];
    final rawModel = json['model_info'] as Map<String, dynamic>?;
    return AbsaTextAnalysisResult(
      text: json['text'] as String? ?? '',
      aspects: rawAspects
          .map((e) => AspectSentimentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      modelInfo: rawModel == null ? null : AbsaModelInfo.fromJson(rawModel),
    );
  }
}

class SentimentAnalyticsData {
  const SentimentAnalyticsData({
    required this.hasData,
    required this.positiveCount,
    required this.negativeCount,
    required this.neutralCount,
    required this.positivePercent,
    required this.negativePercent,
    required this.neutralPercent,
    required this.positiveDelta,
    required this.negativeDelta,
    required this.neutralDelta,
    required this.trends,
    required this.bySource,
    required this.recentNegativeFeedback,
    this.aspectSentiment,
  });

  const SentimentAnalyticsData.empty()
      : hasData = false,
        positiveCount = 0,
        negativeCount = 0,
        neutralCount = 0,
        positivePercent = 0,
        negativePercent = 0,
        neutralPercent = 0,
        positiveDelta = 0,
        negativeDelta = 0,
        neutralDelta = 0,
        trends = const [],
        bySource = const [],
        recentNegativeFeedback = const [],
        aspectSentiment = null;

  final bool hasData;
  final int positiveCount;
  final int negativeCount;
  final int neutralCount;
  final double positivePercent;
  final double negativePercent;
  final double neutralPercent;
  final double positiveDelta;
  final double negativeDelta;
  final double neutralDelta;
  final List<SentimentTrendPoint> trends;
  final List<SourceSentimentBreakdown> bySource;
  final List<FeedbackItem> recentNegativeFeedback;
  final AspectSentimentAnalytics? aspectSentiment;

  int get totalCount => positiveCount + negativeCount + neutralCount;

  factory SentimentAnalyticsData.fromJson(Map<String, dynamic> json) {
    final trends = json['trends'] as List<dynamic>? ?? const [];
    final sources = json['by_source'] as List<dynamic>? ?? const [];
    final negs = json['recent_negative_feedback'] as List<dynamic>? ?? const [];
    final absaJson = json['aspect_sentiment'] as Map<String, dynamic>?;
    return SentimentAnalyticsData(
      hasData: json['has_data'] as bool? ?? false,
      positiveCount: (json['positive_count'] as num?)?.toInt() ?? 0,
      negativeCount: (json['negative_count'] as num?)?.toInt() ?? 0,
      neutralCount: (json['neutral_count'] as num?)?.toInt() ?? 0,
      positivePercent: (json['positive_percent'] as num?)?.toDouble() ?? 0,
      negativePercent: (json['negative_percent'] as num?)?.toDouble() ?? 0,
      neutralPercent: (json['neutral_percent'] as num?)?.toDouble() ?? 0,
      positiveDelta: (json['positive_delta'] as num?)?.toDouble() ?? 0,
      negativeDelta: (json['negative_delta'] as num?)?.toDouble() ?? 0,
      neutralDelta: (json['neutral_delta'] as num?)?.toDouble() ?? 0,
      trends: trends
          .map((e) => SentimentTrendPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      bySource: sources
          .map(
            (e) => SourceSentimentBreakdown.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      recentNegativeFeedback: negs
          .map((e) => FeedbackItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      aspectSentiment: absaJson == null
          ? null
          : AspectSentimentAnalytics.fromJson(absaJson),
    );
  }
}

class IssueOverviewStats {
  const IssueOverviewStats({
    required this.totalReviews,
    required this.negativeReviews,
    required this.positiveReviews,
    required this.neutralReviews,
    required this.negativePercent,
    required this.positivePercent,
    required this.neutralPercent,
    required this.priority,
    required this.distinctDates,
    this.dateSpanStart,
    this.dateSpanEnd,
  });

  final int totalReviews;
  final int negativeReviews;
  final int positiveReviews;
  final int neutralReviews;
  final double negativePercent;
  final double positivePercent;
  final double neutralPercent;
  final String priority;
  final int distinctDates;
  final String? dateSpanStart;
  final String? dateSpanEnd;

  factory IssueOverviewStats.fromJson(Map<String, dynamic> json) {
    return IssueOverviewStats(
      totalReviews: (json['total_reviews'] as num?)?.toInt() ?? 0,
      negativeReviews: (json['negative_reviews'] as num?)?.toInt() ?? 0,
      positiveReviews: (json['positive_reviews'] as num?)?.toInt() ?? 0,
      neutralReviews: (json['neutral_reviews'] as num?)?.toInt() ?? 0,
      negativePercent: (json['negative_percent'] as num?)?.toDouble() ?? 0,
      positivePercent: (json['positive_percent'] as num?)?.toDouble() ?? 0,
      neutralPercent: (json['neutral_percent'] as num?)?.toDouble() ?? 0,
      priority: json['priority'] as String? ?? 'Medium',
      distinctDates: (json['distinct_dates'] as num?)?.toInt() ?? 0,
      dateSpanStart: json['date_span_start'] as String?,
      dateSpanEnd: json['date_span_end'] as String?,
    );
  }
}

class IssuePhraseCount {
  const IssuePhraseCount({required this.phrase, required this.count});

  final String phrase;
  final int count;

  factory IssuePhraseCount.fromJson(Map<String, dynamic> json) {
    return IssuePhraseCount(
      phrase: json['phrase'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class IssueInvestigationData {
  const IssueInvestigationData({
    required this.hasData,
    required this.found,
    required this.issueName,
    required this.kind,
    required this.overview,
    required this.commonPhrases,
    required this.aspectBreakdown,
    required this.trendSeries,
    required this.trendDirection,
    required this.trendNote,
    required this.evidenceReviews,
    this.trendDelta,
  });

  final bool hasData;
  final bool found;
  final String issueName;
  final String kind;
  final IssueOverviewStats overview;
  final List<IssuePhraseCount> commonPhrases;
  final AspectSentimentAnalytics aspectBreakdown;
  final List<SentimentTrendPoint> trendSeries;
  final String trendDirection;
  final double? trendDelta;
  final String trendNote;
  final List<FeedbackItem> evidenceReviews;

  factory IssueInvestigationData.fromJson(Map<String, dynamic> json) {
    final overviewMap = json['overview'] as Map<String, dynamic>? ?? const {};
    final phrases = json['common_phrases'] as List<dynamic>? ?? const [];
    final aspectMap =
        json['aspect_breakdown'] as Map<String, dynamic>? ?? const {};
    final trends = json['trend_series'] as List<dynamic>? ?? const [];
    final reviews = json['evidence_reviews'] as List<dynamic>? ?? const [];

    return IssueInvestigationData(
      hasData: json['has_data'] as bool? ?? false,
      found: json['found'] as bool? ?? false,
      issueName: json['issue_name'] as String? ?? '',
      kind: json['kind'] as String? ?? 'category',
      overview: IssueOverviewStats.fromJson(overviewMap),
      commonPhrases: phrases
          .map((e) => IssuePhraseCount.fromJson(e as Map<String, dynamic>))
          .toList(),
      aspectBreakdown: AspectSentimentAnalytics.fromJson(aspectMap),
      trendSeries: trends
          .map((e) => SentimentTrendPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      trendDirection:
          json['trend_direction'] as String? ?? 'insufficient_data',
      trendDelta: (json['trend_delta'] as num?)?.toDouble(),
      trendNote: json['trend_note'] as String? ?? '',
      evidenceReviews: reviews
          .map((e) => FeedbackItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class BusinessRecommendationItem {
  const BusinessRecommendationItem({
    required this.id,
    required this.problem,
    required this.evidence,
    required this.observedComplaints,
    required this.aiHypothesisImpact,
    required this.recommendedInvestigation,
    required this.suggestedActions,
    required this.priority,
    required this.metricToMonitor,
    this.citations = const [],
    this.negativeCount = 0,
    this.negativeRate = 0,
    this.whyItMatters,
    this.constraintNotes,
    this.goalAlignment = const [],
  });

  final String id;
  final String problem;
  final String evidence;
  final String observedComplaints;
  final String aiHypothesisImpact;
  final String recommendedInvestigation;
  final List<String> suggestedActions;
  final String priority;
  final String metricToMonitor;
  final List<String> citations;
  final int negativeCount;
  final double negativeRate;
  final String? whyItMatters;
  final String? constraintNotes;
  final List<String> goalAlignment;

  factory BusinessRecommendationItem.fromJson(Map<String, dynamic> json) {
    return BusinessRecommendationItem(
      id: json['id'] as String? ?? '',
      problem: json['problem'] as String? ?? '',
      evidence: json['evidence'] as String? ?? '',
      observedComplaints: json['observed_complaints'] as String? ?? '',
      aiHypothesisImpact: json['ai_hypothesis_impact'] as String? ?? '',
      recommendedInvestigation:
          json['recommended_investigation'] as String? ?? '',
      suggestedActions:
          (json['suggested_actions'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      priority: json['priority'] as String? ?? 'Medium',
      metricToMonitor: json['metric_to_monitor'] as String? ?? '',
      citations: (json['citations'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      negativeCount: (json['negative_count'] as num?)?.toInt() ?? 0,
      negativeRate: (json['negative_rate'] as num?)?.toDouble() ?? 0,
      whyItMatters: json['why_it_matters'] as String?,
      constraintNotes: json['constraint_notes'] as String?,
      goalAlignment: (json['goal_alignment'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class BusinessRecommendationsData {
  const BusinessRecommendationsData({
    required this.hasData,
    required this.model,
    required this.generationMode,
    required this.recommendations,
    this.notice,
  });

  const BusinessRecommendationsData.empty()
      : hasData = false,
        model = 'Qwen/Qwen3.5-9B',
        generationMode = 'empty',
        recommendations = const [],
        notice = null;

  final bool hasData;
  final String model;
  final String generationMode;
  final String? notice;
  final List<BusinessRecommendationItem> recommendations;

  bool get isLiveLlm => generationMode == 'qwen_llm';

  factory BusinessRecommendationsData.fromJson(Map<String, dynamic> json) {
    final recs = json['recommendations'] as List<dynamic>? ?? const [];
    return BusinessRecommendationsData(
      hasData: json['has_data'] as bool? ?? false,
      model: json['model'] as String? ?? 'Qwen/Qwen3.5-9B',
      generationMode:
          json['generation_mode'] as String? ?? 'structured_evidence_fallback',
      notice: json['notice'] as String?,
      recommendations: recs
          .map(
            (e) =>
                BusinessRecommendationItem.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}
