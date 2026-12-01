import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/chat_providers.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/repository_providers.dart';
import '../../../shared/widgets/feedback_detail_dialog.dart';
import '../../ai_assistant/widgets/chat_message_bubble.dart';

/// Floating AI Assistant chatbot launcher and docked popup widget positioned at
/// the bottom-right corner of the Dashboard. Shares live state and SQLite history
/// (current + single previous conversation) with the full AI Assistant view.
class DashboardChatbotLauncher extends ConsumerStatefulWidget {
  const DashboardChatbotLauncher({
    super.key,
    required this.onOpenFullAssistant,
    required this.onOpenUpload,
  });

  final VoidCallback onOpenFullAssistant;
  final VoidCallback onOpenUpload;

  @override
  ConsumerState<DashboardChatbotLauncher> createState() =>
      _DashboardChatbotLauncherState();
}

class _DashboardChatbotLauncherState
    extends ConsumerState<DashboardChatbotLauncher> {
  bool _isOpen = false;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _inputController.clear();
    await ref.read(assistantChatProvider.notifier).sendMessage(trimmed);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openCitation(String id) async {
    final cached = ref.read(feedbackListProvider).value ?? const [];
    final localMatch = cached.where((r) => r.id == id).firstOrNull;
    if (localMatch != null) {
      await showFeedbackDetailDialog(context, localMatch);
      return;
    }
    try {
      final fetched =
          await ref.read(feedbackRepositoryProvider).fetchFeedbackDetail(id);
      if (!mounted) return;
      await showFeedbackDetailDialog(context, fetched);
    } catch (_) {
      // Ignore missing citation details silently in quick widget.
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return AnimatedSwitcher(
      duration:
          disableAnimations ? Duration.zero : const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      child: _isOpen
          ? _buildChatPanel(context)
          : _buildLauncherButton(context),
    );
  }

  Widget _buildLauncherButton(BuildContext context) {
    return Tooltip(
      message: 'Open AI Feedback Chatbot',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: FilledButton.icon(
          key: const ValueKey('dashboard_chatbot_fab'),
          onPressed: () => setState(() => _isOpen = true),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: const StadiumBorder(),
          ),
          icon: const Icon(LucideIcons.bot, size: 18),
          label: const Text('AI Chatbot'),
        ),
      ),
    );
  }

  Widget _buildChatPanel(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    final chatAsync = ref.watch(assistantChatProvider);

    final panelWidth = math.min(410.0, math.max(290.0, screen.width - 32));
    final panelHeight = math.min(520.0, math.max(320.0, screen.height - 96));

    return Material(
      key: const ValueKey('dashboard_chatbot_panel'),
      elevation: 14,
      color: semantic.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
      child: Container(
        width: panelWidth,
        height: panelHeight,
        decoration: BoxDecoration(
          color: semantic.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
          border: Border.all(color: semantic.border),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: semantic.surfaceMuted,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppSpacing.radiusXl),
                ),
                border: Border(bottom: BorderSide(color: semantic.border)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: semantic.primarySoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      LucideIcons.bot,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Feedback Chatbot',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          chatAsync.value?.llmStatus?.model ??
                              'Qwen/Qwen3.5-9B',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (chatAsync.value != null &&
                      chatAsync.value!.conversations.length > 1)
                    _buildPreviousSwitchButton(chatAsync.value!),
                  IconButton(
                    tooltip: 'New conversation',
                    visualDensity: VisualDensity.compact,
                    onPressed: chatAsync.value?.hasData == true
                        ? () => ref
                            .read(assistantChatProvider.notifier)
                            .startNewConversation()
                        : null,
                    icon: const Icon(LucideIcons.plus, size: 16),
                  ),
                  IconButton(
                    tooltip: 'Open full AI Assistant',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() => _isOpen = false);
                      widget.onOpenFullAssistant();
                    },
                    icon: const Icon(LucideIcons.maximize2, size: 15),
                  ),
                  IconButton(
                    tooltip: 'Close chatbot',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _isOpen = false),
                    icon: const Icon(LucideIcons.x, size: 16),
                  ),
                ],
              ),
            ),
            Expanded(
              child: chatAsync.when(
                loading: () => const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(strokeWidth: 2.2),
                      SizedBox(height: 10),
                      Text('Loading conversation...'),
                    ],
                  ),
                ),
                error: (err, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Unable to load chatbot ($err)',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () =>
                              ref.invalidate(assistantChatProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (chatState) {
                  if (!chatState.hasData ||
                      chatState.activeConversation == null) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.uploadCloud,
                              size: 28,
                              color: AppColors.primary,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Upload a customer feedback dataset to chat with the AI Assistant.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () {
                                setState(() => _isOpen = false);
                                widget.onOpenUpload();
                              },
                              child: const Text('Upload Dataset'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final activeConv = chatState.activeConversation!;
                  return Column(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(12),
                          itemCount: activeConv.messages.length +
                              (chatState.isGenerating ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (chatState.isGenerating &&
                                index == activeConv.messages.length) {
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: semantic.surfaceMuted,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Analyzing dataset insights...',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ),
                              );
                            }

                            final msg = activeConv.messages[index];
                            return ChatMessageBubble(
                              message: msg,
                              onCitationTap: _openCitation,
                              onFollowUpTap: _send,
                            );
                          },
                        ),
                      ),
                      if (chatState.errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                          child: Text(
                            chatState.errorMessage!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: semantic.negativeFg,
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: semantic.border),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: () => ref
                                  .read(assistantChatProvider.notifier)
                                  .toggleWebSearch(!chatState.useWebSearch),
                              borderRadius: BorderRadius.circular(99),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: chatState.useWebSearch
                                      ? semantic.secondarySoft
                                      : semantic.surfaceMuted,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.globe,
                                      size: 12,
                                      color: chatState.useWebSearch
                                          ? AppColors.secondary
                                          : semantic.textMuted,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      chatState.useWebSearch
                                          ? 'Web Search ON'
                                          : 'Web Search OFF',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: chatState.useWebSearch
                                            ? AppColors.secondary
                                            : semantic.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _inputController,
                                    minLines: 1,
                                    maxLines: 2,
                                    onSubmitted: (_) =>
                                        _send(_inputController.text),
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Ask about feedback or web context...',
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: chatState.isGenerating
                                      ? null
                                      : () => _send(_inputController.text),
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                  ),
                                  child: const Icon(LucideIcons.send, size: 15),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviousSwitchButton(AssistantChatState chatState) {
    final conversations = chatState.conversations;
    final activeId = chatState.activeConversationId;
    final previous = conversations.where((c) => c.id != activeId).firstOrNull;
    if (previous == null) return const SizedBox.shrink();

    return Tooltip(
      message: 'Switch to previous conversation (${previous.title})',
      child: IconButton(
        visualDensity: VisualDensity.compact,
        onPressed: () => ref
            .read(assistantChatProvider.notifier)
            .selectConversation(previous.id),
        icon: const Icon(LucideIcons.history, size: 16),
      ),
    );
  }
}

extension _FirstOrNullExt<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
