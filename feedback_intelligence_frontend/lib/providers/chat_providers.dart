import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/assistant_models.dart';
import 'repository_providers.dart';

class AssistantChatState {
  const AssistantChatState({
    required this.hasData,
    required this.conversations,
    required this.activeConversationId,
    required this.suggestedQuestions,
    this.llmStatus,
    this.useWebSearch = true,
    this.isGenerating = false,
    this.errorMessage,
  });

  final bool hasData;
  final List<ChatConversation> conversations;
  final String? activeConversationId;
  final List<String> suggestedQuestions;
  final LlmStatusInfo? llmStatus;
  final bool useWebSearch;
  final bool isGenerating;
  final String? errorMessage;

  ChatConversation? get activeConversation {
    if (conversations.isEmpty) return null;
    return conversations.firstWhere(
      (c) => c.id == activeConversationId,
      orElse: () => conversations.first,
    );
  }

  AssistantChatState copyWith({
    bool? hasData,
    List<ChatConversation>? conversations,
    String? activeConversationId,
    List<String>? suggestedQuestions,
    LlmStatusInfo? llmStatus,
    bool? useWebSearch,
    bool? isGenerating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AssistantChatState(
      hasData: hasData ?? this.hasData,
      conversations: conversations ?? this.conversations,
      activeConversationId: activeConversationId ?? this.activeConversationId,
      suggestedQuestions: suggestedQuestions ?? this.suggestedQuestions,
      llmStatus: llmStatus ?? this.llmStatus,
      useWebSearch: useWebSearch ?? this.useWebSearch,
      isGenerating: isGenerating ?? this.isGenerating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AssistantChatNotifier extends AsyncNotifier<AssistantChatState> {
  @override
  Future<AssistantChatState> build() async {
    final payload =
        await ref.read(assistantRepositoryProvider).fetchConversations();
    return AssistantChatState(
      hasData: payload.hasData,
      conversations: payload.conversations,
      activeConversationId:
          payload.conversations.isEmpty ? null : payload.conversations.first.id,
      suggestedQuestions: payload.suggestedQuestions,
      llmStatus: payload.llmStatus,
    );
  }

  void selectConversation(String id) {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(
      current.copyWith(activeConversationId: id, clearError: true),
    );
  }

  Future<void> startNewConversation() async {
    final current = state.value;
    if (current == null || !current.hasData) return;
    try {
      final created =
          await ref.read(assistantRepositoryProvider).createConversation();
      // Preserve full persistent conversation history per workspace.
      final retainedPrevious = current.conversations
          .where((c) => c.id != created.id)
          .toList();
      state = AsyncValue.data(
        current.copyWith(
          conversations: [created, ...retainedPrevious],
          activeConversationId: created.id,
          llmStatus: created.llmStatus ?? current.llmStatus,
          clearError: true,
        ),
      );
    } catch (err) {
      state = AsyncValue.data(
        current.copyWith(errorMessage: err.toString()),
      );
    }
  }

  Future<void> searchConversations(String query) async {
    final current = state.value;
    if (current == null) return;
    try {
      final payload = await ref
          .read(assistantRepositoryProvider)
          .fetchConversations(query: query);
      state = AsyncValue.data(
        current.copyWith(
          conversations: payload.conversations,
          activeConversationId: payload.conversations.isEmpty
              ? null
              : payload.conversations.first.id,
        ),
      );
    } catch (err) {
      state = AsyncValue.data(
        current.copyWith(errorMessage: err.toString()),
      );
    }
  }

  Future<void> deleteConversation(String id) async {
    final current = state.value;
    if (current == null) return;
    await ref.read(assistantRepositoryProvider).deleteConversation(id);
    final remaining = current.conversations.where((c) => c.id != id).toList();
    state = AsyncValue.data(
      current.copyWith(
        conversations: remaining,
        activeConversationId:
            remaining.isEmpty ? null : remaining.first.id,
      ),
    );
  }

  void toggleWebSearch(bool enabled) {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(current.copyWith(useWebSearch: enabled));
  }

  Future<void> sendMessage(String text) async {
    final current = state.value;
    final trimmed = text.trim();
    if (current == null ||
        !current.hasData ||
        trimmed.isEmpty ||
        current.isGenerating) {
      return;
    }

    state = AsyncValue.data(
      current.copyWith(isGenerating: true, clearError: true),
    );

    try {
      final updatedConv =
          await ref.read(assistantRepositoryProvider).sendMessage(
                conversationId: current.activeConversationId,
                message: trimmed,
                useWebSearch: current.useWebSearch,
              );
      state = AsyncValue.data(
        current.copyWith(
          isGenerating: false,
          activeConversationId: updatedConv.id,
          llmStatus: updatedConv.llmStatus ?? current.llmStatus,
          conversations: [
            for (final c in current.conversations)
              if (c.id == updatedConv.id) updatedConv else c,
          ],
        ),
      );
    } catch (err) {
      state = AsyncValue.data(
        current.copyWith(
          isGenerating: false,
          errorMessage: err.toString(),
        ),
      );
    }
  }

  Future<LlmStatusInfo> updateLlmConfig({
    String? apiKey,
    String? model,
    String? tavilyApiKey,
  }) async {
    final updated = await ref.read(assistantRepositoryProvider).updateLlmConfig(
          apiKey: apiKey,
          model: model,
          tavilyApiKey: tavilyApiKey,
        );
    final current = state.value;
    if (current != null) {
      state = AsyncValue.data(current.copyWith(llmStatus: updated));
    }
    return updated;
  }

  Future<LlmConnectionTestResult> testLlmConnection() {
    return ref.read(assistantRepositoryProvider).testLlmConnection();
  }
}

final assistantChatProvider =
    AsyncNotifierProvider<AssistantChatNotifier, AssistantChatState>(
  AssistantChatNotifier.new,
);
