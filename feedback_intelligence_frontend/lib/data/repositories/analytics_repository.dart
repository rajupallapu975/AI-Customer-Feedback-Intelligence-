import '../../core/constants/api_config.dart';
import '../models/analytics_models.dart';
import '../models/feedback_enums.dart';
import '../models/report_and_settings_models.dart';
import '../models/topic_model.dart';
import 'api_client.dart';

/// Contract for real aggregated analytics, sentiment breakdowns, and topic clusters.
abstract interface class AnalyticsRepository {
  Future<DashboardOverview> fetchDashboardOverview({
    required DateRangePreset range,
  });

  Future<SentimentAnalyticsData> fetchSentimentAnalytics({
    required DateRangePreset range,
  });

  Future<AspectSentimentAnalytics> fetchAspectAnalytics({
    required DateRangePreset range,
  });

  Future<AspectSentimentAnalytics> recomputeAspectAnalytics({
    required DateRangePreset range,
  });

  Future<IssueInvestigationData> fetchIssueInvestigation({
    required String issueName,
    String kind = 'category',
    required DateRangePreset range,
  });

  Future<BusinessRecommendationsData> fetchRecommendations({
    required DateRangePreset range,
  });

  Future<AbsaTextAnalysisResult> analyzeTextAspects(String text);

  Future<List<TopicCategory>> fetchTopics({
    required DateRangePreset range,
  });

  Future<List<AppNotificationItem>> fetchNotifications();
}

class ApiAnalyticsRepository implements AnalyticsRepository {
  const ApiAnalyticsRepository(this._client);

  final ApiClient _client;

  @override
  Future<DashboardOverview> fetchDashboardOverview({
    required DateRangePreset range,
  }) async {
    final json = await _client.getJson(
      ApiConfig.dashboardOverviewEndpoint,
      queryParams: {'date_range': range.apiValue},
    );
    return DashboardOverview.fromJson(json);
  }

  @override
  Future<SentimentAnalyticsData> fetchSentimentAnalytics({
    required DateRangePreset range,
  }) async {
    final json = await _client.getJson(
      ApiConfig.sentimentAnalyticsEndpoint,
      queryParams: {'date_range': range.apiValue},
    );
    return SentimentAnalyticsData.fromJson(json);
  }

  @override
  Future<AspectSentimentAnalytics> fetchAspectAnalytics({
    required DateRangePreset range,
  }) async {
    final json = await _client.getJson(
      ApiConfig.aspectAnalyticsEndpoint,
      queryParams: {'date_range': range.apiValue},
    );
    return AspectSentimentAnalytics.fromJson(json);
  }

  @override
  Future<AspectSentimentAnalytics> recomputeAspectAnalytics({
    required DateRangePreset range,
  }) async {
    final json = await _client.postJson(
      '${ApiConfig.aspectRecomputeEndpoint}?date_range=${Uri.encodeQueryComponent(range.apiValue)}',
      body: const {},
    );
    return AspectSentimentAnalytics.fromJson(json);
  }

  @override
  Future<IssueInvestigationData> fetchIssueInvestigation({
    required String issueName,
    String kind = 'category',
    required DateRangePreset range,
  }) async {
    final encoded = Uri.encodeComponent(issueName);
    final json = await _client.getJson(
      '${ApiConfig.issueInvestigationEndpoint}/$encoded',
      queryParams: {
        'kind': kind,
        'date_range': range.apiValue,
      },
    );
    return IssueInvestigationData.fromJson(json);
  }

  @override
  Future<BusinessRecommendationsData> fetchRecommendations({
    required DateRangePreset range,
  }) async {
    final json = await _client.getJson(
      ApiConfig.recommendationsEndpoint,
      queryParams: {'date_range': range.apiValue},
    );
    return BusinessRecommendationsData.fromJson(json);
  }

  @override
  Future<AbsaTextAnalysisResult> analyzeTextAspects(String text) async {
    final json = await _client.postJson(
      ApiConfig.absaAnalyzeEndpoint,
      body: {'text': text},
    );
    return AbsaTextAnalysisResult.fromJson(json);
  }

  @override
  Future<List<TopicCategory>> fetchTopics({
    required DateRangePreset range,
  }) async {
    final json = await _client.getJson(
      ApiConfig.topicsEndpoint,
      queryParams: {'date_range': range.apiValue},
    );
    final raw = json['topics'] as List<dynamic>? ?? const [];
    return raw
        .map((e) => TopicCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<AppNotificationItem>> fetchNotifications() async {
    final json = await _client.getJson(ApiConfig.notificationsEndpoint);
    final raw = json['items'] as List<dynamic>? ?? const [];
    return raw
        .map((e) => AppNotificationItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
