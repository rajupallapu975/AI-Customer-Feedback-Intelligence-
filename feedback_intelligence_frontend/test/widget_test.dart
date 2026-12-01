import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:feedback_intelligence_frontend/features/dashboard/widgets/recent_feedback_card.dart';
import 'package:feedback_intelligence_frontend/features/upload/screens/upload_dataset_screen.dart';
import 'package:feedback_intelligence_frontend/features/upload/widgets/feedback_preview_table.dart';
import 'package:feedback_intelligence_frontend/features/upload/widgets/processing_summary_section.dart';
import 'package:feedback_intelligence_frontend/main.dart';
import 'package:feedback_intelligence_frontend/providers/repository_providers.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  http.Client createStatefulBackendStub({
    bool failNextUpload = false,
    Completer<void>? jobGate,
  }) {
    var hasDataset = false;
    var activeFilename = 'reviews.csv';
    var activeRowCount = 3;
    var newlyProcessed = 3;
    var posCount = 1;
    var negCount = 1;
    var neuCount = 1;
    var lastMode = 'replace';
    var lastFormat = 'CSV';

    final baseFeedback = [
      {
        'id': 'FB-1001',
        'text': 'Checkout timed out with 504 gateway error.',
        'cleaned_text': 'Checkout timed out with 504 gateway error.',
        'ml_tokens': ['checkout', 'time', '504', 'gateway', 'error'],
        'key_phrases': ['checkout time', 'gateway error'],
        'aspect_sentiments': [
          {
            'aspect': 'Checkout',
            'sentiment': 'Negative',
            'confidence': 0.94,
            'score': -0.92,
            'evidence': 'Checkout timed out with 504 gateway error.',
          },
        ],
        'vader_compound': -0.72,
        'customer_name': 'Elena R',
        'customer_company': 'Northstar',
        'customer_email': 'elena@northstar.io',
        'source': 'Support Tickets',
        'sentiment': 'Negative',
        'sentiment_score': 0.91,
        'category': 'Payment Problems',
        'priority': 'Critical',
        'submitted_at': '2026-11-29T10:00:00Z',
        'tags': ['checkout-time', '504'],
        'status': 'Open',
      },
      {
        'id': 'FB-1002',
        'text': 'Clean interface and super fast onboarding!',
        'cleaned_text': 'Clean interface and super fast onboarding!',
        'ml_tokens': ['clean', 'interface', 'fast', 'onboarding'],
        'key_phrases': ['clean interface', 'fast onboarding'],
        'vader_compound': 0.84,
        'customer_name': 'Marcus V',
        'customer_company': 'Vanguard',
        'customer_email': 'marcus@vanguard.com',
        'source': 'G2 Reviews',
        'sentiment': 'Positive',
        'sentiment_score': 0.95,
        'category': 'User Experience',
        'priority': 'Low',
        'submitted_at': '2026-11-28T10:00:00Z',
        'tags': ['clean-interface'],
        'status': 'Resolved',
      },
      {
        'id': 'FB-1003',
        'text': 'Please add dark mode customization.',
        'cleaned_text': 'Please add dark mode customization.',
        'ml_tokens': ['please', 'add', 'dark', 'mode', 'customization'],
        'key_phrases': ['dark mode', 'mode customization'],
        'vader_compound': 0.04,
        'customer_name': 'Daniel P',
        'customer_company': 'LinearFlow',
        'customer_email': 'dp@linearflow.dev',
        'source': 'In-App Survey',
        'sentiment': 'Neutral',
        'sentiment_score': 0.78,
        'category': 'Feature Requests',
        'priority': 'Medium',
        'submitted_at': '2026-11-27T10:00:00Z',
        'tags': ['dark-mode', 'feature-request'],
        'status': 'Open',
      },
    ];

    var currentFeedback = List<Map<String, dynamic>>.from(baseFeedback);
    var jobPolls = 0;

    return MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/datasets/status')) {
        return http.Response(
          jsonEncode({
            'has_dataset': hasDataset,
            'total_records': hasDataset ? activeRowCount : 0,
            'dataset': hasDataset
                ? {
                    'id': 'ds-1',
                    'filename': activeFilename,
                    'file_format': lastFormat,
                    'row_count': activeRowCount,
                    'newly_processed_count': newlyProcessed,
                    'ml_feature_dims': 3,
                    'llm_ready_count': activeRowCount,
                    'detected_columns': {'text': 'text', 'source': 'source'},
                    'uploaded_at': '2026-11-30T10:00:00Z',
                  }
                : null,
          }),
          200,
        );
      }

      if (path.endsWith('/datasets/upload')) {
        if (failNextUpload) {
          return http.Response(
            jsonEncode({'detail': 'Could not locate a feedback text column.'}),
            400,
          );
        }
        final bodyText = utf8.decode(request.bodyBytes, allowMalformed: true);
        final modeMatch = RegExp(r'name="mode"\r\n\r\n(\w+)').firstMatch(bodyText);
        final fileMatch = RegExp(r'filename="([^"]+)"').firstMatch(bodyText);
        lastMode = modeMatch?.group(1) ?? 'replace';
        activeFilename = fileMatch?.group(1) ?? 'uploaded.csv';
        lastFormat = activeFilename.toLowerCase().endsWith('.json') ? 'JSON' : 'CSV';
        jobPolls = 0;

        if (lastMode == 'append' && hasDataset) {
          newlyProcessed = 2;
          activeRowCount += 2;
          posCount += 2;
          currentFeedback = [
            {
              'id': 'FB-1004',
              'text': 'JSON import works smoothly and exports quickly.',
              'cleaned_text': 'JSON import works smoothly and exports quickly.',
              'ml_tokens': ['json', 'import', 'smoothly'],
              'key_phrases': ['json import'],
              'vader_compound': 0.72,
              'customer_name': 'Nadia K',
              'customer_company': 'Acme',
              'customer_email': 'nadia@acme.io',
              'source': 'G2 Reviews',
              'sentiment': 'Positive',
              'sentiment_score': 0.92,
              'category': 'User Experience',
              'priority': 'Low',
              'submitted_at': '2026-11-30T11:00:00Z',
              'tags': ['json-import'],
              'status': 'Open',
            },
            ...currentFeedback,
          ];
        } else {
          newlyProcessed = 3;
          activeRowCount = 3;
          posCount = 1;
          negCount = 1;
          neuCount = 1;
          currentFeedback = List<Map<String, dynamic>>.from(baseFeedback);
        }

        return http.Response(
          jsonEncode({
            'job_id': 'job-1',
            'filename': activeFilename,
            'status': 'processing',
            'stage_index': 2,
            'stage_name': '2. Opinion Scoring',
            'stage_detail': 'Scored sentiment for 2 of $newlyProcessed records',
            'progress': 0.55,
            'processed_rows': 2,
            'total_rows': newlyProcessed,
            'live_sentiment': {'Positive': 1, 'Negative': 1, 'Neutral': 0},
            'elapsed_seconds': 0.2,
          }),
          200,
        );
      }

      if (path.endsWith('/datasets/jobs/job-1')) {
        jobPolls += 1;
        if (jobGate != null && !jobGate.isCompleted && jobPolls == 1) {
          return http.Response(
            jsonEncode({
              'job_id': 'job-1',
              'filename': activeFilename,
              'status': 'processing',
              'stage_index': 2,
              'stage_name': '2. Opinion Scoring',
              'stage_detail': 'Processing...',
              'progress': 0.65,
              'processed_rows': 2,
              'total_rows': newlyProcessed,
              'live_sentiment': {'Positive': 1, 'Negative': 1, 'Neutral': 0},
              'elapsed_seconds': 0.3,
            }),
            200,
          );
        }
        hasDataset = true;
        return http.Response(
          jsonEncode({
            'job_id': 'job-1',
            'filename': activeFilename,
            'status': 'completed',
            'stage_index': 4,
            'stage_name': 'Completed',
            'stage_detail': 'Processed $activeRowCount feedback records.',
            'progress': 1.0,
            'processed_rows': newlyProcessed,
            'total_rows': newlyProcessed,
            'live_sentiment': {
              'Positive': posCount,
              'Negative': negCount,
              'Neutral': neuCount,
            },
            'elapsed_seconds': 0.8,
            'result': {
              'dataset': {
                'id': 'ds-1',
                'filename': activeFilename,
                'file_format': lastFormat,
                'row_count': activeRowCount,
                'newly_processed_count': newlyProcessed,
                'ml_feature_dims': 3,
                'llm_ready_count': activeRowCount,
                'detected_columns': {'text': 'text', 'source': 'source'},
                'uploaded_at': '2026-11-30T10:00:00Z',
              },
              'sentiment_breakdown': {
                'Positive': posCount,
                'Negative': negCount,
                'Neutral': neuCount,
              },
              'category_breakdown': {
                'Payment Problems': 1,
                'User Experience': 1,
                'Feature Requests': 1,
              },
              'sample_processed': [],
            },
          }),
          200,
        );
      }

      if (path.endsWith('/analytics/overview')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'total_feedback': hasDataset ? activeRowCount : 0,
            'positive_feedback': hasDataset ? posCount : 0,
            'negative_feedback': hasDataset ? negCount : 0,
            'neutral_feedback': hasDataset ? neuCount : 0,
            'total_delta_percent': 0,
            'positive_delta_percent': 0,
            'negative_delta_percent': 0,
            'neutral_delta_percent': 0,
            'previous_total': 0,
            'previous_positive': 0,
            'previous_negative': 0,
            'previous_neutral': 0,
            'trend_series': hasDataset
                ? [
                    {
                      'label': 'Nov 28',
                      'positive': posCount,
                      'negative': 0,
                      'neutral': neuCount,
                    },
                    {
                      'label': 'Nov 29',
                      'positive': 0,
                      'negative': negCount,
                      'neutral': 0,
                    },
                  ]
                : [],
            'top_issues': hasDataset
                ? [
                    {
                      'title': 'Payment Problems',
                      'percentage': 100.0,
                      'count': 1,
                      'category': 'Payment Problems',
                    },
                  ]
                : [],
            'recent_feedback': hasDataset ? currentFeedback : [],
          }),
          200,
        );
      }

      if (path.endsWith('/analytics/aspects')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'total_records': hasDataset ? activeRowCount : 0,
            'records_with_aspects': hasDataset ? 1 : 0,
            'total_aspect_mentions': hasDataset ? 1 : 0,
            'aspects': hasDataset
                ? [
                    {
                      'aspect': 'Checkout',
                      'total_mentions': 1,
                      'positive': 0,
                      'negative': 1,
                      'neutral': 0,
                      'positive_percent': 0.0,
                      'negative_percent': 100.0,
                      'neutral_percent': 0.0,
                      'avg_score': -0.92,
                      'avg_confidence': 0.94,
                      'net_sentiment': -100.0,
                      'keywords': ['checkout', 'timeout'],
                      'sample_positive': [],
                      'sample_negative': ['Checkout timed out with 504 gateway error.'],
                    },
                  ]
                : [],
          }),
          200,
        );
      }

      if (path.contains('/analytics/issues/')) {
        final issueName = Uri.decodeComponent(path.split('/analytics/issues/').last);
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'found': hasDataset,
            'issue_name': issueName,
            'kind': 'category',
            'overview': {
              'total_reviews': 1,
              'negative_reviews': 1,
              'positive_reviews': 0,
              'neutral_reviews': 0,
              'negative_percent': 100.0,
              'positive_percent': 0.0,
              'neutral_percent': 0.0,
              'priority': 'Critical',
              'distinct_dates': 1,
              'date_span_start': '2026-11-29T10:00:00Z',
              'date_span_end': '2026-11-29T10:00:00Z',
            },
            'common_phrases': [
              {'phrase': 'checkout time', 'count': 1},
            ],
            'aspect_breakdown': {
              'has_data': true,
              'total_records': 1,
              'records_with_aspects': 1,
              'total_aspect_mentions': 1,
              'aspects': [
                {
                  'aspect': 'Checkout',
                  'total_mentions': 1,
                  'positive': 0,
                  'negative': 1,
                  'neutral': 0,
                  'positive_percent': 0.0,
                  'negative_percent': 100.0,
                  'neutral_percent': 0.0,
                  'avg_score': -0.92,
                  'avg_confidence': 0.94,
                  'net_sentiment': -100.0,
                  'keywords': ['checkout'],
                  'sample_positive': [],
                  'sample_negative': ['Checkout timed out with 504 gateway error.'],
                },
              ],
            },
            'trend_series': [
              {'label': 'Nov 29', 'positive': 0, 'negative': 1, 'neutral': 0},
            ],
            'trend_direction': 'insufficient_data',
            'trend_delta': null,
            'trend_note': 'Single date snapshot in test dataset.',
            'evidence_reviews': [baseFeedback.first],
          }),
          200,
        );
      }

      if (path.endsWith('/analytics/recommendations')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'model': 'Qwen/Qwen3.5-9B',
            'generation_mode': 'structured_evidence_fallback',
            'notice': 'Test evidence-grounded recommendations.',
            'recommendations': hasDataset
                ? [
                    {
                      'id': 'rec-1',
                      'problem': 'Payment Problems',
                      'evidence': '1 negative complaint out of 1 total (100.0% negative).',
                      'observed_complaints': 'Checkout timed out with 504 gateway error (FB-1001).',
                      'ai_hypothesis_impact': 'Hypothesis: gateway timeouts block checkout completion.',
                      'recommended_investigation': 'Inspect 504 gateway logs and timeout thresholds.',
                      'suggested_actions': [
                        'Add gateway retries and idempotency checks.',
                      ],
                      'priority': 'Critical',
                      'metric_to_monitor': 'Checkout 504 negative review count',
                      'citations': ['FB-1001'],
                      'negative_count': 1,
                      'negative_rate': 100.0,
                    },
                  ]
                : [],
          }),
          200,
        );
      }

      if (path.endsWith('/feedback')) {
        return http.Response(
          jsonEncode({
            'total': hasDataset ? currentFeedback.length : 0,
            'items': hasDataset ? currentFeedback : [],
          }),
          200,
        );
      }

      if (path.endsWith('/assistant/conversations') && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'id': 'conv-2',
            'title': 'New Conversation',
            'updated_at': '2026-11-30T10:02:00Z',
            'messages': [
              {
                'id': 'msg-2',
                'role': 'assistant',
                'content': 'Started a new conversation.',
                'timestamp': '2026-11-30T10:02:00Z',
                'citations': [],
                'suggested_follow_ups': [
                  'What are the biggest customer complaints?',
                ],
                'model': 'Qwen/Qwen3.5-9B',
                'llm_mode': 'ready',
              },
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/assistant/conversations')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'suggested_questions': hasDataset
                ? ['What are the biggest customer complaints?']
                : [],
            'llm_status': {
              'configured': true,
              'masked_api_key': 'hf_xXg...UFsb',
              'model': 'Qwen/Qwen3.5-9B',
              'endpoint': 'https://router.huggingface.co/v1/chat/completions',
              'provider': 'Hugging Face Inference Providers',
              'web_search_configured': true,
              'masked_tavily_key': 'tvly-r...vYCr',
              'web_search_provider': 'Tavily Web Search',
            },
            'conversations': hasDataset
                ? [
                    {
                      'id': 'conv-1',
                      'title': 'Dataset Analysis Thread',
                      'updated_at': '2026-11-30T10:00:00Z',
                      'messages': [
                        {
                          'id': 'msg-1',
                          'role': 'assistant',
                          'content': 'Loaded processed records.',
                          'timestamp': '2026-11-30T10:00:00Z',
                          'citations': [],
                          'suggested_follow_ups': [
                            'What are the biggest customer complaints?',
                          ],
                          'model': 'Qwen/Qwen3.5-9B',
                          'llm_mode': 'ready',
                        },
                      ],
                    },
                  ]
                : [],
          }),
          200,
        );
      }

      if (path.endsWith('/assistant/chat')) {
        return http.Response(
          jsonEncode({
            'id': 'conv-1',
            'title': 'Dataset Analysis Thread',
            'updated_at': '2026-11-30T10:01:00Z',
            'llm_status': {
              'configured': true,
              'masked_api_key': 'hf_xXg...UFsb',
              'model': 'Qwen/Qwen3.5-9B',
              'endpoint': 'https://router.huggingface.co/v1/chat/completions',
              'provider': 'Hugging Face Inference Providers',
              'web_search_configured': true,
              'masked_tavily_key': 'tvly-r...vYCr',
              'web_search_provider': 'Tavily Web Search',
            },
            'messages': [
              {
                'id': 'u-1',
                'role': 'user',
                'content': 'What are the biggest customer complaints?',
                'timestamp': '2026-11-30T10:01:00Z',
                'citations': [],
                'suggested_follow_ups': [],
              },
              {
                'id': 'a-1',
                'role': 'assistant',
                'content': 'Payment Problems (1 record) is the top negative issue.',
                'timestamp': '2026-11-30T10:01:01Z',
                'citations': ['FB-1001'],
                'web_sources': [
                  {
                    'title': 'Gateway Timeout Guide',
                    'url': 'https://example.com/timeout',
                    'snippet': '504 timeouts happen when upstream exceeds limit.',
                  },
                ],
                'suggested_follow_ups': [],
                'model': 'Qwen/Qwen3.5-9B',
                'llm_mode': 'huggingface',
              },
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/reports')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'reports': hasDataset
                ? [
                    {
                      'id': 'rep-summary',
                      'title': 'Executive Feedback Summary Report',
                      'category': 'Feedback Summary',
                      'description': 'Actual volume summary across 3 records.',
                      'generated_at_label': 'Live Dataset',
                      'record_count': activeRowCount,
                      'metrics': [
                        {'label': 'Total Volume', 'value': '$activeRowCount'},
                      ],
                      'highlights': ['1 positive, 1 negative, 1 neutral.'],
                    },
                  ]
                : [],
          }),
          200,
        );
      }

      if (path.endsWith('/notifications')) {
        return http.Response(jsonEncode({'items': []}), 200);
      }

      return http.Response('{}', 200);
    });
  }

  Future<void> pumpAppAtSize(
    WidgetTester tester,
    Size size,
    http.Client client,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          httpClientProvider.overrideWithValue(client),
        ],
        child: const FeedbackIntelligenceApp(),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
  }

  testWidgets(
      'Redesigned Upload page shows 3 clean areas, validates files, uploads CSV & JSON, and navigates cleanly',
      (WidgetTester tester) async {
    final client = createStatefulBackendStub();
    await pumpAppAtSize(tester, const Size(1440, 900), client);

    // 1. Page Header & Upload Section (no top-bar chrome or pipeline clutter)
    expect(find.text('Customer Feedback Intelligence'), findsOneWidget);
    expect(
      find.text(
        'Upload and analyze customer feedback using NLP and Machine Learning.',
      ),
      findsOneWidget,
    );
    expect(find.text('Upload Customer Feedback Dataset'), findsOneWidget);
    expect(
      find.text('Drag and drop your CSV, JSON, or Excel (.xlsx) file here'),
      findsOneWidget,
    );
    expect(find.text('Browse Files'), findsOneWidget);
    expect(
      find.text('Supported formats: CSV, JSON, and Excel (.xlsx)'),
      findsOneWidget,
    );
    expect(find.text('Replace Dataset'), findsOneWidget);
    expect(find.text('Append Rows'), findsOneWidget);

    // Removed elements must NOT appear
    expect(find.text('Global search...'), findsNothing);
    expect(find.text('NLP Backend Connected'), findsNothing);
    expect(find.text('1. Text Preprocessing'), findsNothing);
    expect(find.text('Paste Raw CSV / JSON'), findsNothing);
    expect(find.text('AI Insights'), findsNothing);
    expect(find.text('Sentiment Analysis'), findsNothing);
    expect(find.text('Topics & Categories'), findsNothing);
    expect(find.text('Semantic Search'), findsNothing);
    expect(find.byIcon(LucideIcons.bell), findsNothing);

    final screenState =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));

    // 2. Invalid file-type validation (.ipynb) & empty file check
    unawaited(
      screenState.handleSelectedFileBytes(
        filename: 'notebook.ipynb',
        bytes: Uint8List.fromList(utf8.encode('{}')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Unsupported file format for "notebook.ipynb"'),
      findsOneWidget,
    );

    // Dismiss error banner
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unsupported file format'), findsNothing);

    // 3. Valid CSV upload in Replace Dataset mode auto-navigates to Dashboard
    unawaited(
      screenState.handleSelectedFileBytes(
        filename: 'customer_reviews.csv',
        bytes: Uint8List.fromList(
          utf8.encode('text,source\n"Checkout timed out",Support Tickets'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 250));
    // During entrance animation on Dashboard, Skip animation is visible
    expect(find.text('Sentiment Overview'), findsOneWidget);
    if (find.text('Skip animation').evaluate().isNotEmpty) {
      await tester.tap(find.text('Skip animation'));
      await tester.pumpAndSettle();
    } else {
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }

    expect(find.text('Customer Feedback Intelligence'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('sentiment_overview_total_count')),
      findsOneWidget,
    );
    expect(find.text('Positive Feedback'), findsOneWidget);
    expect(find.text('Negative Feedback'), findsOneWidget);
    expect(find.text('Neutral Feedback'), findsOneWidget);

    // Clicking Negative Feedback segment opens filtered /feedback view
    await tester.ensureVisible(find.text('Negative Feedback'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Negative Feedback'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1001'), findsOneWidget);
    expect(find.textContaining('FB-1002'), findsNothing);

    // Return to Upload Dataset to inspect ProcessingSummary & Feedback Preview
    await tester.tap(find.text('Upload Dataset').first);
    await tester.pumpAndSettle();
    expect(find.text('customer_reviews.csv'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('0.8s'), findsOneWidget);
    final summaryFinder = find.byType(ProcessingSummarySection);
    expect(
      find.descendant(of: summaryFinder, matching: find.text('Positive')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summaryFinder, matching: find.text('Negative')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summaryFinder, matching: find.text('Neutral')),
      findsOneWidget,
    );

    // Minimal Feedback Preview table + View Details modal
    expect(find.text('Feedback Preview'), findsOneWidget);
    final previewFinder = find.byType(FeedbackPreviewTable);
    expect(
      find.descendant(of: previewFinder, matching: find.text('FB-1001')),
      findsOneWidget,
    );
    expect(find.text('ML Tokens:'), findsNothing);
    await tester.ensureVisible(find.text('View Details').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Details').first);
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // 4. Switch to Append Rows and upload a JSON file -> redirects to Dashboard with updated count
    await tester.tap(find.text('Append Rows'));
    await tester.pumpAndSettle();
    final uploadState2 =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));
    unawaited(
      uploadState2.handleSelectedFileBytes(
        filename: 'extra_feedback.json',
        bytes: Uint8List.fromList(
          utf8.encode('[{"text": "JSON import works smoothly"}]'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Sentiment Overview'), findsOneWidget);
    expect(find.text('5'), findsWidgets);

    // Verify Upload page persisted updated filename & preview
    await tester.tap(find.text('Upload Dataset').first);
    await tester.pumpAndSettle();
    expect(find.text('extra_feedback.json'), findsOneWidget);
    expect(find.text('FB-1004'), findsOneWidget);

    // 5. Navigate across remaining workspace routes
    await tester.tap(find.text('Dashboard').first);
    await tester.pumpAndSettle();
    expect(find.text('Customer Feedback Intelligence'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.messageSquareText).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1001'), findsOneWidget);

    await tester.tap(find.text('AI Assistant').first);
    await tester.pumpAndSettle();
    expect(find.text('LLM & Web Keys'), findsOneWidget);
    expect(find.text('Web Search: ON (Tavily)'), findsOneWidget);
    await tester.tap(find.text('What are the biggest customer complaints?').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.textContaining('Payment Problems (1 record)'), findsOneWidget);
    expect(find.text('Qwen/Qwen3.5-9B'), findsWidgets);
    expect(find.textContaining('[W1] Gateway Timeout Guide'), findsOneWidget);

    await tester.tap(find.text('Reports').first);
    await tester.pumpAndSettle();
    expect(find.text('Executive Feedback Summary Report'), findsOneWidget);

    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Backend FastAPI Endpoint URL'), findsOneWidget);
  });

  testWidgets('Processing progress bar and backend failure error state render cleanly',
      (WidgetTester tester) async {
    final gate = Completer<void>();
    final progressClient = createStatefulBackendStub(jobGate: gate);
    await pumpAppAtSize(tester, const Size(1280, 860), progressClient);

    final state =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));

    // Trigger upload and observe active progress bar while job is processing
    unawaited(
      state.handleSelectedFileBytes(
        filename: 'in_progress.csv',
        bytes: Uint8List.fromList(utf8.encode('text\n"Great product"')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('Processing in_progress.csv'), findsOneWidget);

    gate.complete();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Sentiment Overview'), findsOneWidget);

    // Backend 400 error displays inline error banner
    final errorClient = createStatefulBackendStub(failNextUpload: true);
    await pumpAppAtSize(tester, const Size(1280, 860), errorClient);
    final errState =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));
    unawaited(
      errState.handleSelectedFileBytes(
        filename: 'bad_columns.csv',
        bytes: Uint8List.fromList(utf8.encode('foo,bar\n1,2')),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not locate a feedback text column.'),
      findsOneWidget,
    );
  });

  testWidgets('Tablet and Mobile layouts render Upload page without overflow and support drawer navigation',
      (WidgetTester tester) async {
    // Tablet layout (840x900)
    final tabletClient = createStatefulBackendStub();
    await pumpAppAtSize(tester, const Size(840, 900), tabletClient);
    final tabletState =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));
    unawaited(
      tabletState.handleSelectedFileBytes(
        filename: 'tablet.csv',
        bytes: Uint8List.fromList(utf8.encode('text\n"Fast onboarding"')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('Sentiment Overview'), findsOneWidget);

    // Mobile layout (390x844)
    final mobileClient = createStatefulBackendStub();
    await pumpAppAtSize(tester, const Size(390, 844), mobileClient);
    final mobileState =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));
    unawaited(
      mobileState.handleSelectedFileBytes(
        filename: 'mobile.csv',
        bytes: Uint8List.fromList(utf8.encode('text\n"Great mobile app"')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('Customer Feedback Intelligence'), findsOneWidget);
    expect(find.text('Sentiment Overview'), findsOneWidget);

    // Drawer opens cleanly from minimal mobile menu icon -> return to Upload to verify preview
    await tester.tap(find.byIcon(LucideIcons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload Dataset').last);
    await tester.pumpAndSettle();
    expect(find.text('mobile.csv'), findsOneWidget);
    expect(find.text('Feedback Preview'), findsOneWidget);
  });

  testWidgets(
      'AnimatedSentimentOverview honors reduced motion and routes Neutral & Positive clicks',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = createStatefulBackendStub();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(1440, 900),
          disableAnimations: true,
        ),
        child: ProviderScope(
          key: UniqueKey(),
          overrides: [httpClientProvider.overrideWithValue(client)],
          child: const FeedbackIntelligenceApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final state =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));
    unawaited(
      state.handleSelectedFileBytes(
        filename: 'reduced_motion.csv',
        bytes: Uint8List.fromList(utf8.encode('text\n"Great battery"')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // With reduced motion, Skip animation button is omitted and total renders immediately
    expect(find.text('Sentiment Overview'), findsOneWidget);
    expect(find.text('Skip animation'), findsNothing);
    expect(find.text('3'), findsWidgets);
    expect(find.text('33.3%'), findsNWidgets(3));

    // Clicking Neutral Feedback navigates directly to Neutral-only explorer
    await tester.tap(find.text('Neutral Feedback'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1003'), findsOneWidget);
    expect(find.textContaining('FB-1001'), findsNothing);

    // Return to Dashboard and click Positive Feedback
    await tester.tap(find.text('Dashboard').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Positive Feedback'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1002'), findsOneWidget);
    expect(find.textContaining('FB-1003'), findsNothing);

    // Return to Dashboard, tap Top Customer Problem -> opens Issue Investigation view
    await tester.tap(find.text('Dashboard').first);
    await tester.pumpAndSettle();
    expect(find.text('Top Customer Problems'), findsOneWidget);
    final issueFinder = find.text('Payment Problems').first;
    await tester.ensureVisible(issueFinder);
    await tester.pumpAndSettle();
    await tester.tap(issueFinder);
    await tester.pumpAndSettle();
    expect(find.text('Representative Customer Complaints'), findsOneWidget);
    expect(find.text('checkout time (1)'), findsOneWidget);
    await tester.tap(find.text('Back to Dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Aspect-Based Sentiment Analysis'), findsOneWidget);
    await tester.ensureVisible(find.text('Checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1001'), findsOneWidget);
    expect(find.textContaining('FB-1002'), findsNothing);

    // Clear active Aspect chip in Customer Feedback and verify Priority filter & sortable DATE column
    await tester.tap(find.text('Clear Filters'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1001'), findsOneWidget);
    expect(find.textContaining('FB-1002'), findsOneWidget);
    expect(find.text('All priorities'), findsOneWidget);
    await tester.tap(find.text('DATE'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-1003'), findsOneWidget);

    // Verify Recent Customer Feedback inline filter pills on Dashboard
    await tester.tap(find.text('Dashboard').first);
    await tester.pumpAndSettle();
    expect(find.text('Recent Customer Feedback'), findsOneWidget);
    await tester.ensureVisible(find.text('View All'));
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(
            of: find.byType(RecentFeedbackCard),
            matching: find.text('Neutral'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Please add dark mode customization.'), findsOneWidget);
    expect(find.textContaining('Checkout timed out with 504 gateway error.'), findsNothing);

    // Verify bottom-right Dashboard AI Chatbot option + single previous conversation retention
    expect(find.byKey(const ValueKey('dashboard_chatbot_fab')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dashboard_chatbot_fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dashboard_chatbot_panel')), findsOneWidget);
    expect(find.text('AI Feedback Chatbot'), findsOneWidget);
    await tester.tap(find.byTooltip('New conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Started a new conversation.'), findsOneWidget);
    // Switch back to the single retained previous conversation ('Dataset Analysis Thread')
    await tester.tap(
      find.byTooltip('Switch to previous conversation (Dataset Analysis Thread)'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Loaded processed records.'), findsOneWidget);
    await tester.tap(find.byTooltip('Close chatbot'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dashboard_chatbot_fab')), findsOneWidget);
  });

  testWidgets(
      'Supports workspace switcher, XLSX preview confirmation, missing-dates notice, and Playbook & ML Lab',
      (WidgetTester tester) async {
    var hasDataset = false;
    final stub = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/workspaces')) {
        return http.Response(
          jsonEncode({
            'workspaces': [
              {
                'id': 'ws-default',
                'name': 'Default Workspace',
                'slug': 'default-workspace',
                'default_domain': 'General',
                'default_subdomain': 'Customer Feedback',
                'dataset_count': hasDataset ? 1 : 0,
                'total_records': hasDataset ? 2 : 0,
              },
              {
                'id': 'ws-bistro',
                'name': 'Bistro Italiano',
                'slug': 'bistro-italiano',
                'default_domain': 'Restaurant',
                'default_subdomain': 'Dining Reviews',
                'dataset_count': 0,
                'total_records': 0,
              },
            ],
          }),
          200,
        );
      }

      if (path.endsWith('/datasets')) {
        return http.Response(jsonEncode({'datasets': []}), 200);
      }

      if (path.endsWith('/datasets/status')) {
        return http.Response(
          jsonEncode({
            'has_dataset': hasDataset,
            'total_records': hasDataset ? 2 : 0,
            'dataset': hasDataset
                ? {
                    'id': 'ds-xlsx',
                    'filename': 'dining.xlsx',
                    'file_format': 'XLSX',
                    'row_count': 2,
                    'ml_feature_dims': 64,
                    'llm_ready_count': 2,
                    'detected_columns': {'text': 'review', 'rating': 'stars'},
                    'uploaded_at': '2026-12-01T10:00:00Z',
                    'detected_domain': 'Restaurant',
                    'detected_subdomain': 'Dining Reviews',
                    'domain_confidence': 0.91,
                    'capabilities': {'has_valid_dates': false},
                  }
                : null,
          }),
          200,
        );
      }

      if (path.endsWith('/datasets/preview')) {
        return http.Response(
          jsonEncode({
            'draft_id': 'draft-xlsx-1',
            'workspace_id': 'ws-default',
            'filename': 'dining.xlsx',
            'file_format': 'XLSX',
            'row_count': 2,
            'columns': ['review', 'stars', 'branch'],
            'detected_columns': {'text': 'review', 'rating': 'stars'},
            'text_columns': ['review'],
            'combine_split_fields': false,
            'rating_scale': {'min': 1.0, 'max': 5.0, 'label': '1-5'},
            'capabilities': {
              'has_valid_dates': false,
              'extra_metadata_columns': ['branch'],
            },
            'domain_detection': {
              'detected_domain': 'Restaurant',
              'detected_subdomain': 'Dining Reviews',
              'confidence': 0.91,
              'confidence_level': 'High',
              'candidates': [],
            },
            'sample_rows': [],
          }),
          200,
        );
      }

      if (path.endsWith('/datasets/confirm')) {
        hasDataset = true;
        return http.Response(
          jsonEncode({
            'job_id': 'job-xlsx-1',
            'status': 'completed',
            'stage': 'Completed',
            'progress': 1.0,
            'total_rows': 2,
            'processed_rows': 2,
            'result': {
              'dataset': {
                'id': 'ds-xlsx',
                'filename': 'dining.xlsx',
                'file_format': 'XLSX',
                'row_count': 2,
                'newly_processed_count': 2,
                'ml_feature_dims': 64,
                'llm_ready_count': 2,
                'detected_columns': {'text': 'review', 'rating': 'stars'},
                'uploaded_at': '2026-12-01T10:00:00Z',
                'detected_domain': 'Restaurant',
                'detected_subdomain': 'Dining Reviews',
                'domain_confidence': 0.91,
                'capabilities': {'has_valid_dates': false},
              },
              'summary': {
                'total_rows': 2,
                'positive_count': 1,
                'negative_count': 1,
                'neutral_count': 0,
                'top_categories': [
                  {'category': 'Food Temperature', 'count': 1},
                ],
                'top_keywords': ['cold', 'pasta'],
                'aspect_counts': {},
                'ml_model_info': {'vocab_size': 32},
                'processed_samples': [],
              },
            },
          }),
          200,
        );
      }

      if (path.endsWith('/analytics/overview')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'has_valid_dates': false,
            'rating_summary': {
              'has_ratings': true,
              'count': 2,
              'average': 4.2,
              'scale': '1-5',
            },
            'clusters_overview': [
              {
                'cluster_id': 0,
                'label': 'Delivery Delay',
                'count': 2,
                'negative_count': 1,
                'negative_rate': 50.0,
              },
            ],
            'total_feedback': 2,
            'positive_feedback': 1,
            'negative_feedback': 1,
            'neutral_feedback': 0,
            'total_delta_percent': 0,
            'positive_delta_percent': 0,
            'negative_delta_percent': 0,
            'neutral_delta_percent': 0,
            'previous_total': 0,
            'previous_positive': 0,
            'previous_negative': 0,
            'previous_neutral': 0,
            'trend_series': [],
            'top_issues': [],
            'recent_feedback': [],
          }),
          200,
        );
      }

      if (path.endsWith('/analytics/aspects')) {
        return http.Response(
          jsonEncode({
            'has_data': hasDataset,
            'total_aspects': 0,
            'aspects': [],
          }),
          200,
        );
      }

      if (path.endsWith('/analytics/recommendations')) {
        return http.Response(
          jsonEncode({'has_data': hasDataset, 'recommendations': []}),
          200,
        );
      }

      if (path.endsWith('/knowledge')) {
        return http.Response(
          jsonEncode({
            'workspace_id': 'ws-default',
            'goals': ['Reduce cold food orders under 15m'],
            'policies': ['Instant voucher on late delivery'],
            'constraints': ['No extra packaging fee'],
            'focus_topics': ['Delivery Speed'],
            'excluded_topics': [],
            'guidelines': 'Focus on dining turnaround.',
            'learned_rules': [],
          }),
          200,
        );
      }

      if (path.endsWith('/ml/overview')) {
        return http.Response(
          jsonEncode({
            'workspace_id': 'ws-default',
            'annotation_counts': {'gold_eval': 5, 'train_human': 2},
            'active_models': {
              'sentiment': {
                'algorithm': 'LinearSVM_Calibrated',
                'training_source': 'hybrid',
                'eval_source': 'gold_eval',
                'metrics': {
                  'benchmark_comparison': [
                    {
                      'algorithm': 'LogisticRegression',
                      'eval_source': 'gold_eval',
                      'accuracy': 0.85,
                      'macro_f1': 0.84,
                      'macro_precision': 0.85,
                      'macro_recall': 0.83,
                      'fit_ms': 12.4,
                    },
                    {
                      'algorithm': 'LinearSVM_Calibrated',
                      'eval_source': 'gold_eval',
                      'accuracy': 0.88,
                      'macro_f1': 0.87,
                      'macro_precision': 0.88,
                      'macro_recall': 0.87,
                      'fit_ms': 15.1,
                    },
                  ],
                },
              },
            },
            'versions': [],
          }),
          200,
        );
      }

      if (path.endsWith('/ml/clusters')) {
        return http.Response(
          jsonEncode({
            'workspace_id': 'ws-default',
            'method': 'SentenceTransformer + SVD + K-Means',
            'silhouette_score': 0.61,
            'clusters': [
              {
                'cluster_id': 0,
                'label': 'Delivery Delay',
                'count': 2,
                'share_percent': 100.0,
                'negative_count': 1,
                'negative_rate': 50.0,
                'positive_count': 1,
                'neutral_count': 0,
                'keywords': ['cold', 'late'],
                'top_aspects': ['Delivery'],
                'sample_quotes': [],
              },
            ],
          }),
          200,
        );
      }

      return http.Response('{}', 200);
    });

    await pumpAppAtSize(tester, const Size(1440, 900), stub);

    // Sidebar workspace switcher is rendered
    expect(find.text('WORKSPACE'), findsOneWidget);
    expect(find.text('Default Workspace'), findsOneWidget);

    // Select .xlsx file -> opens Schema & Domain Preview Dialog
    final uploadState =
        tester.state<UploadDatasetScreenState>(find.byType(UploadDatasetScreen));
    unawaited(
      uploadState.handleSelectedFileBytes(
        filename: 'dining.xlsx',
        bytes: Uint8List.fromList([0x50, 0x4B, 0x03, 0x04]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Confirm Dataset Schema & Domain (XLSX)'), findsOneWidget);
    await tester.tap(find.text('Confirm & Run Analysis'));
    await tester.pumpAndSettle();

    // Dashboard renders honest missing-dates notice, rating pill, and cluster pill
    expect(
      find.textContaining(
        'Time trends disabled: uploaded dataset does not include valid timestamps',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Avg Rating: 4.2'), findsOneWidget);
    expect(find.textContaining('Cluster: Delivery Delay'), findsOneWidget);

    // Navigate to Business Playbook & ML Lab
    await tester.tap(find.text('Playbook & ML').first);
    await tester.pumpAndSettle();
    expect(find.text('Business Playbook & ML Lab'), findsWidgets);
    expect(find.text('Workspace Strategy & Rules'), findsOneWidget);
    expect(find.text('Reduce cold food orders under 15m'), findsOneWidget);

    // Switch to Clusters & ML Evaluation Lab tab
    await tester.tap(find.text('Clusters & ML Evaluation Lab'));
    await tester.pumpAndSettle();
    expect(find.text('Active ML Pipeline & Human Gold Set'), findsOneWidget);
    expect(
      find.text(
        'Sentiment Classification Benchmark (LogReg vs Linear SVM vs Naive Bayes)',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('LinearSVM_Calibrated'), findsWidgets);
    expect(find.textContaining('Delivery Delay'), findsWidgets);
  });
}
