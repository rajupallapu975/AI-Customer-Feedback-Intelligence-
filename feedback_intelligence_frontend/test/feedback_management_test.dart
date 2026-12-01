import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:feedback_intelligence_frontend/core/constants/app_routes.dart';
import 'package:feedback_intelligence_frontend/core/theme/app_theme.dart';
import 'package:feedback_intelligence_frontend/features/feedback/screens/feedback_screen.dart';
import 'package:feedback_intelligence_frontend/providers/repository_providers.dart';
import 'package:feedback_intelligence_frontend/shared/components/app_shell.dart';
import 'package:feedback_intelligence_frontend/shared/widgets/state_views.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  List<Map<String, dynamic>> sampleRecords() => [
        {
          'id': 'FB-5001',
          'text': 'The camera quality is excellent, but battery backup is terrible.',
          'cleaned_text': 'camera quality excellent battery backup terrible',
          'ml_tokens': ['camera', 'quality', 'excellent', 'battery', 'terrible'],
          'key_phrases': ['camera quality', 'battery backup'],
          'aspect_sentiments': [
            {
              'aspect': 'Camera',
              'sentiment': 'Positive',
              'confidence': 0.94,
              'score': 0.9,
              'evidence': 'The camera quality is excellent',
            },
            {
              'aspect': 'Battery',
              'sentiment': 'Negative',
              'confidence': 0.95,
              'score': -0.92,
              'evidence': 'battery backup is terrible',
            },
          ],
          'vader_compound': -0.35,
          'customer_name': 'Alice M',
          'customer_company': 'ApexTech',
          'customer_email': 'alice@apextech.io',
          'source': 'App Store',
          'sentiment': 'Negative',
          'sentiment_score': 0.89,
          'category': 'Battery & Power',
          'priority': 'High',
          'submitted_at': '2026-11-29T10:00:00Z',
          'tags': ['battery'],
          'status': 'Open',
          'internal_note': null,
        },
        {
          'id': 'FB-5002',
          'text': 'Checkout timed out with 504 gateway error.',
          'cleaned_text': 'checkout timed out 504 gateway error',
          'ml_tokens': ['checkout', 'timeout', '504'],
          'key_phrases': ['504 gateway error'],
          'aspect_sentiments': [],
          'vader_compound': -0.82,
          'customer_name': 'Marcus B',
          'customer_company': 'PayCo',
          'customer_email': 'marcus@payco.com',
          'source': 'Support Tickets',
          'sentiment': 'Negative',
          'sentiment_score': 0.96,
          'category': 'Payment Problems',
          'priority': 'Critical',
          'submitted_at': '2026-11-30T11:00:00Z',
          'tags': ['504-error'],
          'status': 'Open',
          'internal_note': 'Investigating gateway latency',
        },
        {
          'id': 'FB-5003',
          'text': 'Onboarding flow is super clean and responsive.',
          'cleaned_text': 'onboarding flow clean responsive',
          'ml_tokens': ['onboarding', 'clean', 'responsive'],
          'key_phrases': ['onboarding flow'],
          'aspect_sentiments': [
            {
              'aspect': 'Onboarding',
              'sentiment': 'Positive',
              'confidence': 0.97,
              'score': 0.91,
              'evidence': 'Onboarding flow is super clean',
            },
          ],
          'vader_compound': 0.86,
          'customer_name': 'Clara P',
          'customer_company': 'CloudStart',
          'customer_email': 'clara@cloudstart.dev',
          'source': 'G2 Reviews',
          'sentiment': 'Positive',
          'sentiment_score': 0.95,
          'category': 'User Experience',
          'priority': 'Low',
          'submitted_at': '2026-11-27T09:00:00Z',
          'tags': ['onboarding'],
          'status': 'Resolved',
          'internal_note': null,
        },
        {
          'id': 'FB-5004',
          'text': 'Subscription invoice arrives monthly on the 1st.',
          'cleaned_text': 'subscription invoice arrives monthly',
          'ml_tokens': ['subscription', 'invoice', 'monthly'],
          'key_phrases': ['monthly invoice'],
          'aspect_sentiments': [],
          'vader_compound': 0.0,
          'customer_name': 'Daniel R',
          'customer_company': 'OpsHub',
          'customer_email': 'dan@opshub.io',
          'source': 'In-App Survey',
          'sentiment': 'Neutral',
          'sentiment_score': 0.80,
          'category': 'Billing',
          'priority': 'Medium',
          'submitted_at': '2026-10-01T08:00:00Z',
          'tags': [],
          'status': 'Open',
          'internal_note': null,
        },
      ];

  http.Client createFeedbackStub({
    bool emptyDataset = false,
    bool failNextFetch = false,
    Completer<void>? loadingGate,
  }) {
    final records = emptyDataset ? <Map<String, dynamic>>[] : sampleRecords();

    return MockClient((request) async {
      final path = request.url.path;
      final qp = request.url.queryParameters;

      if (path.endsWith('/datasets/status')) {
        return http.Response(
          jsonEncode({
            'has_dataset': records.isNotEmpty,
            'total_records': records.length,
            'dataset': records.isNotEmpty
                ? {
                    'id': 'ds-fm',
                    'filename': 'fm_reviews.csv',
                    'file_format': 'CSV',
                    'row_count': records.length,
                    'newly_processed_count': records.length,
                    'ml_feature_dims': 4,
                    'llm_ready_count': records.length,
                    'detected_columns': {'text': 'text'},
                    'uploaded_at': '2026-11-30T12:00:00Z',
                  }
                : null,
          }),
          200,
        );
      }

      if (path.contains('/feedback/') && request.method == 'GET') {
        final id = path.split('/feedback/').last;
        final match = records.where((r) => r['id'] == id).toList();
        if (match.isEmpty) {
          return http.Response(jsonEncode({'detail': 'Not found'}), 404);
        }
        return http.Response(jsonEncode(match.first), 200);
      }

      if (path.contains('/feedback/') && request.method == 'PATCH') {
        final id = path.split('/feedback/').last;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final idx = records.indexWhere((r) => r['id'] == id);
        if (idx >= 0) {
          records[idx] = {
            ...records[idx],
            'priority': body['priority'] ?? records[idx]['priority'],
            'status': body['status'] ?? records[idx]['status'],
            'internal_note': body['internal_note'],
          };
          return http.Response(jsonEncode(records[idx]), 200);
        }
      }

      if (path.endsWith('/feedback')) {
        if (loadingGate != null && !loadingGate.isCompleted) {
          await loadingGate.future;
        }
        if (failNextFetch) {
          return http.Response(
            jsonEncode({'detail': 'Database unavailable'}),
            500,
          );
        }

        var base = List<Map<String, dynamic>>.from(records);
        final search = (qp['search'] ?? '').trim().toLowerCase();
        final category = qp['category'];
        final priority = qp['priority'];
        final source = qp['source'];
        final sentiment = qp['sentiment'];
        final dateRange = qp['date_range'];
        final sortBy = qp['sort_by'] ?? 'date';
        final sortOrder = qp['sort_order'] ?? 'desc';
        final page = int.tryParse(qp['page'] ?? '1') ?? 1;
        final pageSize = int.tryParse(qp['page_size'] ?? '8') ?? 8;

        if (category != null && category.isNotEmpty) {
          base = base.where((r) => r['category'] == category).toList();
        }
        if (priority != null && priority.isNotEmpty) {
          base = base
              .where(
                (r) =>
                    (r['priority'] as String).toLowerCase() ==
                    priority.toLowerCase(),
              )
              .toList();
        }
        if (source != null && source.isNotEmpty) {
          base = base.where((r) => r['source'] == source).toList();
        }
        if (dateRange == '7d' || dateRange == '30d') {
          base = base
              .where((r) => (r['submitted_at'] as String).startsWith('2026-11'))
              .toList();
        }
        if (search.isNotEmpty) {
          base = base
              .where(
                (r) =>
                    (r['text'] as String).toLowerCase().contains(search) ||
                    (r['id'] as String).toLowerCase().contains(search) ||
                    (r['customer_name'] as String)
                        .toLowerCase()
                        .contains(search) ||
                    (r['category'] as String).toLowerCase().contains(search),
              )
              .toList();
        }

        final pos = base.where((r) => r['sentiment'] == 'Positive').length;
        final neg = base.where((r) => r['sentiment'] == 'Negative').length;
        final neu = base.where((r) => r['sentiment'] == 'Neutral').length;

        var filtered = List<Map<String, dynamic>>.from(base);
        if (sentiment != null && sentiment.isNotEmpty) {
          filtered = filtered
              .where(
                (r) =>
                    (r['sentiment'] as String).toLowerCase() ==
                    sentiment.toLowerCase(),
              )
              .toList();
        }

        int priVal(String p) => switch (p) {
              'Critical' => 4,
              'High' => 3,
              'Medium' => 2,
              _ => 1,
            };

        filtered.sort((a, b) {
          final cmp = switch (sortBy) {
            'priority' => priVal(a['priority'] as String)
                .compareTo(priVal(b['priority'] as String)),
            'sentiment' =>
              (a['sentiment'] as String).compareTo(b['sentiment'] as String),
            'category' =>
              (a['category'] as String).compareTo(b['category'] as String),
            'source' =>
              (a['source'] as String).compareTo(b['source'] as String),
            _ => (a['submitted_at'] as String)
                .compareTo(b['submitted_at'] as String),
          };
          return sortOrder == 'asc' ? cmp : -cmp;
        });

        final start = ((page - 1) * pageSize).clamp(0, filtered.length);
        final end = (start + pageSize).clamp(0, filtered.length);
        final items = filtered.sublist(start, end);

        return http.Response(
          jsonEncode({
            'has_data': records.isNotEmpty,
            'dataset_total': records.length,
            'total': filtered.length,
            'page': page,
            'page_size': pageSize,
            'sentiment_counts': {
              'total': base.length,
              'Positive': pos,
              'Negative': neg,
              'Neutral': neu,
            },
            'categories': {
              for (final r in records) r['category'] as String,
            }.toList()
              ..sort(),
            'priorities': const ['Critical', 'High', 'Medium', 'Low'],
            'sources': {
              for (final r in records) r['source'] as String,
            }.toList()
              ..sort(),
            'search_suggestions': const ['Battery & Power', 'Payment Problems'],
            'items': items,
          }),
          200,
        );
      }

      return http.Response('{}', 200);
    });
  }

  Future<void> openFeedbackPage(
    WidgetTester tester, {
    required Size size,
    required http.Client client,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: AppRoutes.feedback,
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppShell(
            currentLocation: state.uri.toString(),
            child: child,
          ),
          routes: [
            GoRoute(
              path: AppRoutes.feedback,
              builder: (_, _) => const FeedbackScreen(),
            ),
            GoRoute(
              path: AppRoutes.upload,
              builder: (_, _) => const EmptyStateView(
                title: 'Upload Redirect',
                message: 'Upload route',
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [httpClientProvider.overrideWithValue(client)],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets(
      'Feedback Management page covers header, interactive KPIs, search, filters, sorting, pagination, and investigation drawer',
      (WidgetTester tester) async {
    await openFeedbackPage(
      tester,
      size: const Size(1440, 900),
      client: createFeedbackStub(),
    );

    // 1. Clean Header without top-bar global search / bell / profile chrome
    expect(find.text('Customer Feedback'), findsOneWidget);
    expect(
      find.text('Explore, search, and investigate customer feedback.'),
      findsOneWidget,
    );
    expect(find.text('Refresh'), findsOneWidget);
    expect(find.text('Import Feedback'), findsOneWidget);
    expect(find.text('Global search...'), findsNothing);
    expect(find.byIcon(LucideIcons.bell), findsNothing);

    // 2. Interactive 4 statistics cards
    expect(find.text('Total Feedback'), findsOneWidget);
    expect(find.text('50.0%'), findsOneWidget); // 2 of 4 negative
    expect(find.text('25.0%'), findsNWidgets(2)); // positive & neutral

    // Click Negative KPI card -> filters to 2 Negative records
    await tester.tap(find.text('Negative').first);
    await tester.pumpAndSettle();
    expect(find.text('2 of 4 feedback records'), findsOneWidget);
    expect(find.textContaining('FB-5001'), findsOneWidget);
    expect(find.textContaining('FB-5002'), findsOneWidget);
    expect(find.textContaining('FB-5003'), findsNothing);

    // Click Total Feedback card -> clears sentiment filter back to 4 records
    await tester.tap(find.text('Total Feedback'));
    await tester.pumpAndSettle();
    expect(find.text('4 matching results'), findsOneWidget);

    // 3. Search bar & quick filter dropdowns + Active filter chips
    expect(
      find.text('Search feedback, customer ID, keywords, or feedback ID...'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, 'camera');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('1 of 4 feedback records'), findsOneWidget);
    expect(find.textContaining('FB-5001'), findsOneWidget);

    // Open Feedback Investigation Drawer on Desktop click
    await tester.tap(find.textContaining('The camera quality is excellent'));
    await tester.pumpAndSettle();
    expect(find.text('Feedback Investigation'), findsOneWidget);
    expect(find.text('Customer Information'), findsOneWidget);
    expect(find.text('Original Feedback'), findsOneWidget);
    expect(find.text('Aspect-Level Sentiment'), findsOneWidget);
    expect(find.text('Camera'), findsWidgets);
    expect(find.text('Battery'), findsWidgets);

    // Advanced NLP Details collapsed by default, opens smoothly when expanded
    expect(find.text('Cleaned Text'), findsNothing);
    await tester.ensureVisible(find.text('Advanced NLP Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advanced NLP Details'));
    await tester.pumpAndSettle();
    expect(find.text('Cleaned Text'), findsOneWidget);
    expect(find.textContaining('Lemmatized Tokens'), findsOneWidget);

    // Save triage note inside investigation drawer
    await tester.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.labelText == 'Internal Investigation Note',
      ),
      'Verified battery drain vs camera contrast',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(
      find.text('Saved investigation updates for FB-5001.'),
      findsOneWidget,
    );

    // Close drawer cleanly
    await tester.tap(find.byTooltip('Close investigation drawer'));
    await tester.pumpAndSettle();
    expect(find.text('Feedback Investigation'), findsNothing);

    // Clear Filters returns all 4 records + test Priority sort header & empty search state
    await tester.tap(find.text('Clear Filters'));
    await tester.pumpAndSettle();
    expect(find.text('4 matching results'), findsOneWidget);
    await tester.tap(find.text('PRIORITY'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FB-5002'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'nonexistent_xyz_term');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No feedback matches your filters. Try changing or clearing your filters.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Clear Filters').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Feedback Management handles Loading, Error recovery, Empty Dataset, and Mobile full-screen detail view without overflow',
      (WidgetTester tester) async {
    // 1. Loading skeleton state
    final gate = Completer<void>();
    await openFeedbackPage(
      tester,
      size: const Size(1280, 860),
      client: createFeedbackStub(loadingGate: gate),
      settle: false,
    );
    expect(find.text('Loading customer feedback...'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('4 matching results'), findsOneWidget);

    // 2. API Error + retry state
    await openFeedbackPage(
      tester,
      size: const Size(1280, 860),
      client: createFeedbackStub(failNextFetch: true),
    );
    expect(
      find.text('Unable to load feedback. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);

    // 3. Empty dataset state
    await openFeedbackPage(
      tester,
      size: const Size(1280, 860),
      client: createFeedbackStub(emptyDataset: true),
    );
    expect(
      find.text('Upload customer feedback to start exploring customer opinions.'),
      findsOneWidget,
    );

    // 4. Mobile responsive cards + Full-screen detail view (390x844) with zero overflow
    await openFeedbackPage(
      tester,
      size: const Size(390, 844),
      client: createFeedbackStub(),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.textContaining('FB-5001'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('The camera quality is excellent'));
    await tester.pumpAndSettle();
    expect(find.text('Investigate FB-5001'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Back to feedback list'));
    await tester.pumpAndSettle();
    expect(find.text('Investigate FB-5001'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
