import 'package:flutter/foundation.dart';

/// Configuration for the local Python FastAPI + NLP/ML backend.
class ApiConfig {
  const ApiConfig._();

  static String get defaultBaseUrl {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://127.0.0.1:8000/api/v1';
  }

  static const String healthEndpoint = '/health';
  static const String workspacesEndpoint = '/workspaces';
  static const String datasetsListEndpoint = '/datasets';
  static const String datasetStatusEndpoint = '/datasets/status';
  static const String datasetPreviewEndpoint = '/datasets/preview';
  static const String datasetConfirmEndpoint = '/datasets/confirm';
  static const String datasetUploadEndpoint = '/datasets/upload';
  static const String datasetUploadTextEndpoint = '/datasets/upload-text';
  static const String datasetJobsEndpoint = '/datasets/jobs';
  static const String datasetClearEndpoint = '/datasets/current';
  static const String datasetExportCsvEndpoint = '/datasets/export/csv';
  static const String datasetExportLlmJsonlEndpoint =
      '/datasets/export/llm-jsonl';

  static const String mlOverviewEndpoint = '/ml/overview';
  static const String mlClustersEndpoint = '/ml/clusters';
  static const String mlRetrainEndpoint = '/ml/retrain';
  static const String mlModelsEndpoint = '/ml/models';
  static const String mlAnnotationsEndpoint = '/ml/annotations';
  static const String mlAnnotationsSampleEndpoint = '/ml/annotations/sample';

  static const String knowledgeEndpoint = '/knowledge';
  static const String knowledgeRulesEndpoint = '/knowledge/rules';

  static const String feedbackEndpoint = '/feedback';
  static const String dashboardOverviewEndpoint = '/analytics/overview';
  static const String sentimentAnalyticsEndpoint = '/analytics/sentiment';
  static const String aspectAnalyticsEndpoint = '/analytics/aspects';
  static const String issueInvestigationEndpoint = '/analytics/issues';
  static const String recommendationsEndpoint = '/analytics/recommendations';
  static const String aspectRecomputeEndpoint = '/analytics/aspects/recompute';
  static const String absaAnalyzeEndpoint = '/absa/analyze';
  static const String topicsEndpoint = '/topics';
  static const String insightsEndpoint = '/insights';
  static const String semanticSearchEndpoint = '/search/semantic';
  static const String assistantConversationsEndpoint =
      '/assistant/conversations';
  static const String assistantChatEndpoint = '/assistant/chat';
  static const String assistantLlmConfigEndpoint = '/assistant/llm-config';
  static const String assistantLlmTestEndpoint = '/assistant/llm-test';
  static const String reportsEndpoint = '/reports';
  static const String notificationsEndpoint = '/notifications';
}
