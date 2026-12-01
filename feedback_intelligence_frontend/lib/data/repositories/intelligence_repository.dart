import '../../core/constants/api_config.dart';
import '../models/feedback_enums.dart';
import '../models/insight_model.dart';
import '../models/search_models.dart';
import 'api_client.dart';

/// Contract for data-driven AI insights and backend TF-IDF/SVD semantic vector search.
abstract interface class IntelligenceRepository {
  Future<InsightsBundle> fetchInsights();

  Future<void> setInsightAcknowledged(String insightId, bool acknowledged);

  Future<List<SemanticSearchResult>> semanticSearch({
    required String query,
    SentimentType? sentimentFilter,
    String? categoryFilter,
    String? sourceFilter,
    double minSimilarity = 0.15,
  });
}

class ApiIntelligenceRepository implements IntelligenceRepository {
  const ApiIntelligenceRepository(this._client);

  final ApiClient _client;

  @override
  Future<InsightsBundle> fetchInsights() async {
    final json = await _client.getJson(ApiConfig.insightsEndpoint);
    return InsightsBundle.fromJson(json);
  }

  @override
  Future<void> setInsightAcknowledged(
    String insightId,
    bool acknowledged,
  ) async {
    await _client.postJson(
      '${ApiConfig.insightsEndpoint}/$insightId/acknowledge',
      body: {'acknowledged': acknowledged},
    );
  }

  @override
  Future<List<SemanticSearchResult>> semanticSearch({
    required String query,
    SentimentType? sentimentFilter,
    String? categoryFilter,
    String? sourceFilter,
    double minSimilarity = 0.15,
  }) async {
    final json = await _client.postJson(
      ApiConfig.semanticSearchEndpoint,
      body: {
        'query': query,
        'sentiment': sentimentFilter?.label,
        'category': categoryFilter,
        'source': sourceFilter,
        'min_similarity': minSimilarity,
      },
    );
    final raw = json['results'] as List<dynamic>? ?? const [];
    return raw
        .map((e) => SemanticSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
