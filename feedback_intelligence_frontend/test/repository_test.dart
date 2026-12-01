import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:feedback_intelligence_frontend/core/utils/formatters.dart';
import 'package:feedback_intelligence_frontend/data/models/feedback_enums.dart';
import 'package:feedback_intelligence_frontend/data/repositories/analytics_repository.dart';
import 'package:feedback_intelligence_frontend/data/repositories/api_client.dart';
import 'package:feedback_intelligence_frontend/data/repositories/assistant_and_reports_repository.dart';
import 'package:feedback_intelligence_frontend/data/repositories/dataset_repository.dart';
import 'package:feedback_intelligence_frontend/data/repositories/intelligence_repository.dart';

void main() {
  group('API Repositories & Formatters', () {
    test('ApiDatasetRepository parses NLP upload summary from FastAPI response',
        () async {
      final mockHttp = MockClient((request) async {
        expect(request.url.path, contains('/datasets/upload-text'));
        return http.Response(
          jsonEncode({
            'dataset': {
              'id': 'ds-123',
              'filename': 'reviews.csv',
              'file_format': 'CSV',
              'row_count': 4,
              'newly_processed_count': 4,
              'ml_feature_dims': 4,
              'llm_ready_count': 4,
              'detected_columns': {'text': 'text', 'source': 'source'},
              'uploaded_at': '2026-11-30T10:00:00Z',
            },
            'sentiment_breakdown': {'Positive': 2, 'Negative': 1, 'Neutral': 1},
            'category_breakdown': {'Payment Problems': 1, 'User Experience': 3},
            'sample_processed': [
              {
                'id': 'FB-1001',
                'raw_text': 'Checkout timed out with 504 error',
                'cleaned_text': 'Checkout timed out with 504 error',
                'ml_tokens': ['checkout', 'time', '504', 'error'],
                'sentiment': 'Negative',
                'sentiment_score': 0.91,
                'category': 'Payment Problems',
                'priority': 'Critical',
                'key_phrases': ['checkout time', '504 error'],
              },
            ],
          }),
          200,
        );
      });

      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000/api/v1',
        httpClient: mockHttp,
      );
      final repo = ApiDatasetRepository(client);
      final res = await repo.uploadRawText(
        filename: 'reviews.csv',
        content: 'text\nCheckout timed out with 504 error',
      );

      expect(res.dataset.rowCount, 4);
      expect(res.dataset.mlFeatureDims, 4);
      expect(res.sampleProcessed.first.mlTokens, contains('checkout'));
    });

    test('ApiAnalyticsRepository & ApiIntelligenceRepository parse backend metrics',
        () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/analytics/overview')) {
          return http.Response(
            jsonEncode({
              'has_data': true,
              'total_feedback': 4,
              'positive_feedback': 2,
              'negative_feedback': 1,
              'neutral_feedback': 1,
              'total_delta_percent': 0,
              'positive_delta_percent': 0,
              'negative_delta_percent': 0,
              'neutral_delta_percent': 0,
              'previous_total': 0,
              'previous_positive': 0,
              'previous_negative': 0,
              'previous_neutral': 0,
              'trend_series': [
                {'label': 'Nov 29', 'positive': 2, 'negative': 1, 'neutral': 1},
              ],
              'top_issues': [
                {
                  'title': 'Payment Problems',
                  'percentage': 100.0,
                  'count': 1,
                  'category': 'Payment Problems',
                },
              ],
              'recent_feedback': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/search/semantic')) {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'feedback': {
                    'id': 'FB-1001',
                    'text': 'Checkout timed out',
                    'source': 'Support Tickets',
                    'sentiment': 'Negative',
                    'sentiment_score': 0.91,
                    'category': 'Payment Problems',
                    'priority': 'Critical',
                    'submitted_at': '2026-11-29T10:00:00Z',
                  },
                  'similarity_score': 0.87,
                  'matched_concepts': ['checkout'],
                  'explanation': 'Vector cosine similarity 87%',
                },
              ],
              'total': 1,
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/analytics/aspects')) {
          return http.Response(
            jsonEncode({
              'has_data': true,
              'total_records': 4,
              'records_with_aspects': 4,
              'total_aspect_mentions': 5,
              'model_info': {
                'model_type': 'TF-IDF + Lexicon LogisticRegression',
                'aspect_extractor': 'TF-IDF + NMF Latent Aspect Discovery',
                'training_samples': 120,
                'vocab_size': 500,
                'num_aspects': 3,
                'validation_accuracy': 0.9,
              },
              'aspects': [
                {
                  'aspect': 'Checkout & Payment',
                  'total_mentions': 2,
                  'positive': 0,
                  'negative': 2,
                  'neutral': 0,
                  'positive_percent': 0.0,
                  'negative_percent': 100.0,
                  'neutral_percent': 0.0,
                  'avg_score': -0.88,
                  'avg_confidence': 0.91,
                  'net_sentiment': -100.0,
                  'keywords': ['checkout', 'payment'],
                  'sample_positive': [],
                  'sample_negative': ['Checkout timed out'],
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/absa/analyze')) {
          return http.Response(
            jsonEncode({
              'text': 'Great UI, bad checkout',
              'aspects': [
                {
                  'aspect': 'UI',
                  'sentiment': 'Positive',
                  'confidence': 0.92,
                  'score': 0.87,
                  'evidence': 'Great UI',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/assistant/llm-config')) {
          return http.Response(
            jsonEncode({
              'configured': true,
              'masked_api_key': 'hf_xXg...UFsb',
              'model': 'Qwen/Qwen3.5-9B',
              'endpoint': 'https://router.huggingface.co/v1/chat/completions',
              'provider': 'Hugging Face Inference Providers',
              'web_search_configured': true,
              'masked_tavily_key': 'tvly-r...vYCr',
              'web_search_provider': 'Tavily Web Search',
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000/api/v1',
        httpClient: mockHttp,
      );
      final analyticsRepo = ApiAnalyticsRepository(client);
      final overview = await analyticsRepo.fetchDashboardOverview(
        range: DateRangePreset.allTime,
      );
      expect(overview.hasData, isTrue);
      expect(overview.totalFeedback, 4);

      final aspects = await analyticsRepo.fetchAspectAnalytics(
        range: DateRangePreset.allTime,
      );
      expect(aspects.hasData, isTrue);
      expect(aspects.aspects.first.aspect, 'Checkout & Payment');

      final liveAbsa = await analyticsRepo.analyzeTextAspects(
        'Great UI, bad checkout',
      );
      expect(liveAbsa.aspects.first.sentiment, SentimentType.positive);

      final assistantRepo = ApiAssistantRepository(client);
      final llmCfg = await assistantRepo.fetchLlmConfig();
      expect(llmCfg.configured, isTrue);
      expect(llmCfg.model, 'Qwen/Qwen3.5-9B');
      expect(llmCfg.webSearchConfigured, isTrue);

      final intelRepo = ApiIntelligenceRepository(client);
      final search = await intelRepo.semanticSearch(query: 'checkout');
      expect(search.length, 1);
      expect(search.first.similarityScore, 0.87);
      expect(AppFormatters.count(4), '4');
    });
  });
}
