enum ChatRole {
  user,
  assistant;

  static ChatRole fromString(String value) {
    return value.trim().toLowerCase() == 'user'
        ? ChatRole.user
        : ChatRole.assistant;
  }
}

class WebSourceCitation {
  const WebSourceCitation({
    required this.title,
    required this.url,
    required this.snippet,
  });

  final String title;
  final String url;
  final String snippet;

  factory WebSourceCitation.fromJson(Map<String, dynamic> json) {
    return WebSourceCitation(
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      snippet: json['snippet'] as String? ?? '',
    );
  }
}

class LlmStatusInfo {
  const LlmStatusInfo({
    required this.configured,
    required this.maskedApiKey,
    required this.model,
    required this.endpoint,
    required this.provider,
    this.webSearchConfigured = false,
    this.maskedTavilyKey = '',
    this.webSearchProvider = 'Tavily Web Search',
  });

  final bool configured;
  final String maskedApiKey;
  final String model;
  final String endpoint;
  final String provider;
  final bool webSearchConfigured;
  final String maskedTavilyKey;
  final String webSearchProvider;

  factory LlmStatusInfo.fromJson(Map<String, dynamic> json) {
    return LlmStatusInfo(
      configured: json['configured'] as bool? ?? false,
      maskedApiKey: json['masked_api_key'] as String? ?? '',
      model: json['model'] as String? ?? 'Qwen/Qwen3.5-9B',
      endpoint: json['endpoint'] as String? ??
          'https://router.huggingface.co/v1/chat/completions',
      provider:
          json['provider'] as String? ?? 'Hugging Face Inference Providers',
      webSearchConfigured: json['web_search_configured'] as bool? ?? false,
      maskedTavilyKey: json['masked_tavily_key'] as String? ?? '',
      webSearchProvider:
          json['web_search_provider'] as String? ?? 'Tavily Web Search',
    );
  }
}

class LlmConnectionTestResult {
  const LlmConnectionTestResult({
    required this.ok,
    required this.statusCode,
    required this.model,
    required this.message,
    this.webOk = false,
    this.webStatusCode = 0,
    this.webMessage = '',
  });

  final bool ok;
  final int statusCode;
  final String model;
  final String message;
  final bool webOk;
  final int webStatusCode;
  final String webMessage;

  factory LlmConnectionTestResult.fromJson(Map<String, dynamic> json) {
    return LlmConnectionTestResult(
      ok: json['ok'] as bool? ?? false,
      statusCode: (json['status_code'] as num?)?.toInt() ?? 0,
      model: json['model'] as String? ?? 'Qwen/Qwen3.5-9B',
      message: json['message'] as String? ?? '',
      webOk: json['web_ok'] as bool? ?? false,
      webStatusCode: (json['web_status_code'] as num?)?.toInt() ?? 0,
      webMessage: json['web_message'] as String? ?? '',
    );
  }
}

class ProposedKnowledgeRule {
  const ProposedKnowledgeRule({
    required this.kind,
    required this.label,
    required this.text,
  });

  final String kind;
  final String label;
  final String text;

  factory ProposedKnowledgeRule.fromJson(Map<String, dynamic> json) {
    return ProposedKnowledgeRule(
      kind: json['kind'] as String? ?? 'constraint',
      label: json['label'] as String? ?? 'Workspace Rule',
      text: json['text'] as String? ?? '',
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.citations = const [],
    this.webSources = const [],
    this.suggestedFollowUps = const [],
    this.model,
    this.llmMode,
    this.llmStatusNote,
    this.proposedKnowledgeRule,
  });

  final String id;
  final ChatRole role;
  final String content;
  final DateTime timestamp;
  final List<String> citations;
  final List<WebSourceCitation> webSources;
  final List<String> suggestedFollowUps;
  final String? model;
  final String? llmMode;
  final String? llmStatusNote;
  final ProposedKnowledgeRule? proposedKnowledgeRule;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawWeb = json['web_sources'] as List<dynamic>? ?? const [];
    final rawRule = json['proposed_knowledge_rule'] as Map<String, dynamic>?;
    return ChatMessage(
      id: json['id'] as String? ?? '',
      role: ChatRole.fromString(json['role'] as String? ?? 'assistant'),
      content: json['content'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      citations: (json['citations'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      webSources: rawWeb
          .map((e) => WebSourceCitation.fromJson(e as Map<String, dynamic>))
          .toList(),
      suggestedFollowUps: (json['suggested_follow_ups'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      model: json['model'] as String?,
      llmMode: json['llm_mode'] as String?,
      llmStatusNote: json['llm_status_note'] as String?,
      proposedKnowledgeRule: rawRule == null
          ? null
          : ProposedKnowledgeRule.fromJson(rawRule),
    );
  }
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
    this.llmStatus,
  });

  final String id;
  final String title;
  final DateTime updatedAt;
  final List<ChatMessage> messages;
  final LlmStatusInfo? llmStatus;

  ChatConversation copyWith({
    String? title,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
    LlmStatusInfo? llmStatus,
  }) {
    return ChatConversation(
      id: id,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
      llmStatus: llmStatus ?? this.llmStatus,
    );
  }

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    final msgs = json['messages'] as List<dynamic>? ?? const [];
    final rawLlm = json['llm_status'] as Map<String, dynamic>?;
    return ChatConversation(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Conversation',
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.now(),
      messages: msgs
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList(),
      llmStatus: rawLlm == null ? null : LlmStatusInfo.fromJson(rawLlm),
    );
  }
}

class AssistantConversationsPayload {
  const AssistantConversationsPayload({
    required this.hasData,
    required this.suggestedQuestions,
    required this.conversations,
    this.llmStatus,
  });

  const AssistantConversationsPayload.empty()
      : hasData = false,
        suggestedQuestions = const [],
        conversations = const [],
        llmStatus = null;

  final bool hasData;
  final List<String> suggestedQuestions;
  final List<ChatConversation> conversations;
  final LlmStatusInfo? llmStatus;

  factory AssistantConversationsPayload.fromJson(Map<String, dynamic> json) {
    final convs = json['conversations'] as List<dynamic>? ?? const [];
    final rawLlm = json['llm_status'] as Map<String, dynamic>?;
    return AssistantConversationsPayload(
      hasData: json['has_data'] as bool? ?? false,
      suggestedQuestions: (json['suggested_questions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      conversations: convs
          .map((e) => ChatConversation.fromJson(e as Map<String, dynamic>))
          .toList(),
      llmStatus: rawLlm == null ? null : LlmStatusInfo.fromJson(rawLlm),
    );
  }
}
