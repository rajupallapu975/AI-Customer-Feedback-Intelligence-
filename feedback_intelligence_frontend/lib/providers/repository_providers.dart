import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/repositories/analytics_repository.dart';
import '../data/repositories/api_client.dart';
import '../data/repositories/assistant_and_reports_repository.dart';
import '../data/repositories/dataset_repository.dart';
import '../data/repositories/feedback_repository.dart';
import '../data/repositories/intelligence_repository.dart';
import '../data/repositories/workspace_repository.dart';
import 'theme_and_shell_providers.dart';
import 'workspace_providers.dart';

final httpClientProvider = Provider<http.Client>((ref) {
  return http.Client();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(settingsProvider.select((s) => s.apiBaseUrl));
  final workspaceId = ref.watch(activeWorkspaceIdProvider);
  final httpClient = ref.watch(httpClientProvider);
  return ApiClient(
    baseUrl: baseUrl,
    workspaceId: workspaceId,
    httpClient: httpClient,
  );
});

final workspaceRepositoryProvider = Provider<ApiWorkspaceRepository>((ref) {
  return ApiWorkspaceRepository(ref.watch(apiClientProvider));
});

final datasetRepositoryProvider = Provider<DatasetRepository>((ref) {
  return ApiDatasetRepository(ref.watch(apiClientProvider));
});

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  return ApiFeedbackRepository(ref.watch(apiClientProvider));
});

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return ApiAnalyticsRepository(ref.watch(apiClientProvider));
});

final intelligenceRepositoryProvider = Provider<IntelligenceRepository>((ref) {
  return ApiIntelligenceRepository(ref.watch(apiClientProvider));
});

final assistantRepositoryProvider = Provider<AssistantRepository>((ref) {
  return ApiAssistantRepository(ref.watch(apiClientProvider));
});

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  return ApiReportsRepository(ref.watch(apiClientProvider));
});
