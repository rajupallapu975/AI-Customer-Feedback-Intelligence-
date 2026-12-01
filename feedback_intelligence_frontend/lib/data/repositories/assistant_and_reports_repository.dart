import '../../core/constants/api_config.dart';
import '../models/assistant_models.dart';
import '../models/feedback_enums.dart';
import '../models/report_and_settings_models.dart';
import 'api_client.dart';

/// Contract for RAG-backed AI Assistant conversations and exportable reports.
abstract interface class AssistantRepository {
  Future<AssistantConversationsPayload> fetchConversations({String? query});

  Future<ChatConversation> createConversation();

  Future<void> deleteConversation(String conversationId);

  Future<ChatConversation> sendMessage({
    String? conversationId,
    required String message,
    bool useWebSearch = true,
  });

  Future<LlmStatusInfo> fetchLlmConfig();

  Future<LlmStatusInfo> updateLlmConfig({
    String? apiKey,
    String? model,
    String? tavilyApiKey,
  });

  Future<LlmConnectionTestResult> testLlmConnection();
}

abstract interface class ReportsRepository {
  Future<List<ReportSummary>> fetchReports(DateRangePreset range);

  Future<String> downloadMarkdownReport({
    required String reportId,
    required DateRangePreset range,
  });
}

class ApiAssistantRepository implements AssistantRepository {
  const ApiAssistantRepository(this._client);

  final ApiClient _client;

  @override
  Future<AssistantConversationsPayload> fetchConversations({String? query}) async {
    final json = await _client.getJson(
      ApiConfig.assistantConversationsEndpoint,
      queryParams: (query != null && query.trim().isNotEmpty)
          ? {'q': query.trim()}
          : null,
    );
    return AssistantConversationsPayload.fromJson(json);
  }

  @override
  Future<ChatConversation> createConversation() async {
    final json = await _client.postJson(ApiConfig.assistantConversationsEndpoint);
    return ChatConversation.fromJson(json);
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    await _client.deleteJson(
      '${ApiConfig.assistantConversationsEndpoint}/$conversationId',
    );
  }

  @override
  Future<ChatConversation> sendMessage({
    String? conversationId,
    required String message,
    bool useWebSearch = true,
  }) async {
    final json = await _client.postJson(
      ApiConfig.assistantChatEndpoint,
      body: {
        'conversation_id': conversationId,
        'message': message,
        'use_web_search': useWebSearch,
      },
    );
    return ChatConversation.fromJson(json);
  }

  @override
  Future<LlmStatusInfo> fetchLlmConfig() async {
    final json = await _client.getJson(ApiConfig.assistantLlmConfigEndpoint);
    return LlmStatusInfo.fromJson(json);
  }

  @override
  Future<LlmStatusInfo> updateLlmConfig({
    String? apiKey,
    String? model,
    String? tavilyApiKey,
  }) async {
    final json = await _client.postJson(
      ApiConfig.assistantLlmConfigEndpoint,
      body: {
        'api_key': ?apiKey,
        'model': ?model,
        'tavily_api_key': ?tavilyApiKey,
      },
    );
    return LlmStatusInfo.fromJson(json);
  }

  @override
  Future<LlmConnectionTestResult> testLlmConnection() async {
    final json = await _client.postJson(
      ApiConfig.assistantLlmTestEndpoint,
      body: const {},
    );
    return LlmConnectionTestResult.fromJson(json);
  }
}

class ApiReportsRepository implements ReportsRepository {
  const ApiReportsRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<ReportSummary>> fetchReports(DateRangePreset range) async {
    final json = await _client.getJson(
      ApiConfig.reportsEndpoint,
      queryParams: {'date_range': range.apiValue},
    );
    final raw = json['reports'] as List<dynamic>? ?? const [];
    return raw
        .map((e) => ReportSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<String> downloadMarkdownReport({
    required String reportId,
    required DateRangePreset range,
  }) {
    return _client.getText(
      '${ApiConfig.reportsEndpoint}/$reportId/download',
      queryParams: {'date_range': range.apiValue},
    );
  }
}
