import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/assistant_models.dart';
import '../../../providers/chat_providers.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/repository_providers.dart';
import '../../../providers/workspace_providers.dart';
import '../../../shared/widgets/feedback_detail_dialog.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../widgets/chat_message_bubble.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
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
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openCitation(String id) {
    final records = ref.read(feedbackListProvider).value ?? const [];
    final match = records.where((r) => r.id == id).firstOrNull;
    if (match != null) {
      showFeedbackDetailDialog(context, match);
    }
  }

  Future<void> _acceptKnowledgeRule(ProposedKnowledgeRule rule) async {
    try {
      await ref.read(workspaceRepositoryProvider).addLearnedRule(
            kind: rule.kind,
            text: rule.text,
          );
      ref.invalidate(knowledgePlaybookProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved rule to workspace playbook (${rule.label}).'),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save workspace rule: $err')),
      );
    }
  }

  void _showHistorySheet(BuildContext context, AssistantChatState chatState) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: _ConversationHistoryPanel(
            conversations: chatState.conversations,
            activeId: chatState.activeConversationId ?? '',
            onSelect: (id) {
              ref.read(assistantChatProvider.notifier).selectConversation(id);
              Navigator.of(context).pop();
            },
            onNewConversation: () {
              ref.read(assistantChatProvider.notifier).startNewConversation();
              Navigator.of(context).pop();
            },
            onSearch: (q) => ref
                .read(assistantChatProvider.notifier)
                .searchConversations(q),
            onDelete: (id) => ref
                .read(assistantChatProvider.notifier)
                .deleteConversation(id),
          ),
        ),
      ),
    );
  }

  Future<void> _showLlmConfigDialog(LlmStatusInfo? currentStatus) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _LlmConfigDialog(
        initialStatus: currentStatus,
        onSave: (apiKey, model, tavilyApiKey) => ref
            .read(assistantChatProvider.notifier)
            .updateLlmConfig(
              apiKey: apiKey,
              model: model,
              tavilyApiKey: tavilyApiKey,
            ),
        onTest: () =>
            ref.read(assistantChatProvider.notifier).testLlmConnection(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatAsync = ref.watch(assistantChatProvider);
    final semantic = context.semanticColors;
    final padding = Responsive.pagePadding(context);
    final showDesktopHistory = MediaQuery.sizeOf(context).width >= 1040;

    return Padding(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: chatAsync.when(
            loading: () => const LoadingStateView(
              label: 'Initializing RAG assistant with dataset index...',
            ),
            error: (err, _) => ErrorStateView(
              message: err.toString(),
              onRetry: () => ref.invalidate(assistantChatProvider),
            ),
            data: (chatState) {
              if (!chatState.hasData || chatState.activeConversation == null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PageHeader(
                      title: 'AI Feedback Assistant',
                      subtitle:
                          'Ask questions and discover insights grounded directly in your uploaded dataset.',
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    NoDatasetStateView(
                      sectionName: 'AI Feedback Assistant',
                      onUploadPressed: () => context.go(AppRoutes.upload),
                    ),
                  ],
                );
              }

              final activeConversation = chatState.activeConversation!;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PageHeader(
                    title: 'AI Feedback Assistant',
                    subtitle:
                        'Ask questions and discover insights grounded in your processed feedback records.',
                    trailing: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!showDesktopHistory)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showHistorySheet(context, chatState),
                            icon: const Icon(LucideIcons.history, size: 15),
                            label: const Text('History'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _showLlmConfigDialog(chatState.llmStatus),
                          icon: const Icon(LucideIcons.keyRound, size: 15),
                          label: const Text('LLM & Web Keys'),
                        ),
                        FilledButton.icon(
                          onPressed: () {
                            ref
                                .read(assistantChatProvider.notifier)
                                .startNewConversation();
                          },
                          icon: const Icon(LucideIcons.plus, size: 15),
                          label: const Text('New Conversation'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDesktopHistory) ...[
                          SizedBox(
                            width: 270,
                            child: SaasCard(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              child: _ConversationHistoryPanel(
                                conversations: chatState.conversations,
                                activeId: activeConversation.id,
                                onSelect: (id) => ref
                                    .read(assistantChatProvider.notifier)
                                    .selectConversation(id),
                                onNewConversation: () => ref
                                    .read(assistantChatProvider.notifier)
                                    .startNewConversation(),
                                onSearch: (q) => ref
                                    .read(assistantChatProvider.notifier)
                                    .searchConversations(q),
                                onDelete: (id) => ref
                                    .read(assistantChatProvider.notifier)
                                    .deleteConversation(id),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                        ],
                        Expanded(
                          child: SaasCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.lg,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom:
                                          BorderSide(color: semantic.border),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: semantic.primarySoft,
                                          borderRadius:
                                              BorderRadius.circular(8),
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
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              activeConversation.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                            Text(
                                              chatState.llmStatus != null
                                                  ? '${chatState.llmStatus!.model} · ${chatState.llmStatus!.configured ? 'HF (${chatState.llmStatus!.maskedApiKey})' : 'HF Missing'} · ${chatState.llmStatus!.webSearchConfigured ? 'Tavily Web ON' : 'Web Off'}'
                                                  : 'Grounded RAG over uploaded SQLite + TF-IDF/SVD index',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: ListView(
                                    controller: _scrollController,
                                    padding:
                                        const EdgeInsets.all(AppSpacing.lg),
                                    children: [
                                      for (final message
                                          in activeConversation.messages)
                                        ChatMessageBubble(
                                          message: message,
                                          onCitationTap: _openCitation,
                                          onFollowUpTap: _send,
                                          onAcceptRule: _acceptKnowledgeRule,
                                        ),
                                      if (chatState.isGenerating)
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: semantic.surfaceMuted,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Text(
                                                  'Retrieving relevant feedback & synthesizing...',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  decoration: BoxDecoration(
                                    color: semantic.surface,
                                    borderRadius: const BorderRadius.vertical(
                                      bottom:
                                          Radius.circular(AppSpacing.radiusLg),
                                    ),
                                    border: Border(
                                      top: BorderSide(color: semantic.border),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (chatState
                                          .suggestedQuestions.isNotEmpty) ...[
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(
                                            children: [
                                              for (final q in chatState
                                                  .suggestedQuestions)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          right: 8),
                                                  child: ActionChip(
                                                    label: Text(q),
                                                    onPressed:
                                                        chatState.isGenerating
                                                            ? null
                                                            : () => _send(q),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                      ],
                                        Row(
                                          children: [
                                            FilterChip(
                                              selected: chatState.useWebSearch,
                                              onSelected: chatState.isGenerating
                                                  ? null
                                                  : (val) => ref
                                                      .read(
                                                        assistantChatProvider
                                                            .notifier,
                                                      )
                                                      .toggleWebSearch(val),
                                              avatar: Icon(
                                                LucideIcons.globe,
                                                size: 14,
                                                color: chatState.useWebSearch
                                                    ? AppColors.secondary
                                                    : semantic.textMuted,
                                              ),
                                              label: Text(
                                                chatState.useWebSearch
                                                    ? 'Web Search: ON (Tavily)'
                                                    : 'Web Search: OFF',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                          Expanded(
                                            child: TextField(
                                              controller: _inputController,
                                              onSubmitted: _send,
                                              textInputAction:
                                                  TextInputAction.send,
                                              decoration: const InputDecoration(
                                                hintText:
                                                    'Ask about complaints, feature demand, sentiment spikes...',
                                                contentPadding:
                                                    EdgeInsets.symmetric(
                                                  horizontal: 14,
                                                  vertical: 13,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          FilledButton.icon(
                                            onPressed: chatState.isGenerating
                                                ? null
                                                : () => _send(
                                                      _inputController.text,
                                                    ),
                                            style: FilledButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 14,
                                              ),
                                            ),
                                            icon: const Icon(
                                              LucideIcons.send,
                                              size: 16,
                                            ),
                                            label: const Text('Send'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ConversationHistoryPanel extends StatefulWidget {
  const _ConversationHistoryPanel({
    required this.conversations,
    required this.activeId,
    required this.onSelect,
    required this.onNewConversation,
    this.onSearch,
    this.onDelete,
  });

  final List<ChatConversation> conversations;
  final String activeId;
  final ValueChanged<String> onSelect;
  final VoidCallback onNewConversation;
  final ValueChanged<String>? onSearch;
  final ValueChanged<String>? onDelete;

  @override
  State<_ConversationHistoryPanel> createState() =>
      _ConversationHistoryPanelState();
}

class _ConversationHistoryPanelState extends State<_ConversationHistoryPanel> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(
            children: [
              Icon(LucideIcons.history, size: 15, color: semantic.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Conversations',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      'Full workspace history',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'New conversation',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onNewConversation,
                icon: const Icon(LucideIcons.plus, size: 16),
              ),
            ],
          ),
        ),
        if (widget.onSearch != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: TextField(
              controller: _searchCtrl,
              onSubmitted: widget.onSearch,
              onChanged: (v) {
                setState(() {});
                if (v.trim().isEmpty) {
                  widget.onSearch!('');
                }
              },
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search workspace chats...',
                prefixIcon: const Icon(LucideIcons.search, size: 14),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear chat search',
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          widget.onSearch!('');
                        },
                        icon: const Icon(LucideIcons.x, size: 13),
                      )
                    : null,
              ),
            ),
          ),
        ],
        const Divider(),
        const SizedBox(height: 6),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.conversations.length,
            itemBuilder: (context, index) {
              final conv = widget.conversations[index];
              final selected = conv.id == widget.activeId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: InkWell(
                  onTap: () => widget.onSelect(conv.id),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color:
                          selected ? semantic.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                conv.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: selected
                                      ? AppColors.primary
                                      : semantic.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${conv.messages.length} messages · ${AppFormatters.relativeTime(conv.updatedAt)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (widget.onDelete != null &&
                            widget.conversations.length > 1)
                          IconButton(
                            tooltip: 'Delete conversation',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => widget.onDelete!(conv.id),
                            icon: Icon(
                              LucideIcons.trash2,
                              size: 13,
                              color: semantic.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LlmConfigDialog extends StatefulWidget {
  const _LlmConfigDialog({
    required this.initialStatus,
    required this.onSave,
    required this.onTest,
  });

  final LlmStatusInfo? initialStatus;
  final Future<LlmStatusInfo> Function(
    String? apiKey,
    String? model,
    String? tavilyApiKey,
  ) onSave;
  final Future<LlmConnectionTestResult> Function() onTest;

  @override
  State<_LlmConfigDialog> createState() => _LlmConfigDialogState();
}

class _LlmConfigDialogState extends State<_LlmConfigDialog> {
  late final TextEditingController _modelController;
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _tavilyController = TextEditingController();
  LlmConnectionTestResult? _testResult;
  bool _saving = false;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _modelController = TextEditingController(
      text: widget.initialStatus?.model ?? 'Qwen/Qwen3.5-9B',
    );
  }

  @override
  void dispose() {
    _modelController.dispose();
    _keyController.dispose();
    _tavilyController.dispose();
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    setState(() => _saving = true);
    try {
      final rawKey = _keyController.text.trim();
      final rawTavily = _tavilyController.text.trim();
      await widget.onSave(
        rawKey.isEmpty ? null : rawKey,
        _modelController.text.trim(),
        rawTavily.isEmpty ? null : rawTavily,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Updated Hugging Face & Tavily Web Search settings.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() => _testing = true);
    try {
      final rawKey = _keyController.text.trim();
      final rawTavily = _tavilyController.text.trim();
      if (rawKey.isNotEmpty ||
          rawTavily.isNotEmpty ||
          _modelController.text.trim() != (widget.initialStatus?.model ?? '')) {
        await widget.onSave(
          rawKey.isEmpty ? null : rawKey,
          _modelController.text.trim(),
          rawTavily.isEmpty ? null : rawTavily,
        );
      }
      final res = await widget.onTest();
      if (!mounted) return;
      setState(() {
        _testResult = res;
        _testing = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _testResult = LlmConnectionTestResult(
          ok: false,
          statusCode: 0,
          model: _modelController.text.trim(),
          message: err.toString(),
        );
        _testing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final status = widget.initialStatus;

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.keyRound,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'LLM & Web Search Configuration',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Connects your dataset & ML ABSA insights to Qwen/Qwen3.5-9B (Hugging Face) and live web search (Tavily).',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              if (status != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: semantic.surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: semantic.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.configured
                            ? 'Hugging Face key: ${status.maskedApiKey} (${status.provider})'
                            : 'Hugging Face key: Not configured',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        status.webSearchConfigured
                            ? 'Tavily Web key: ${status.maskedTavilyKey} (${status.webSearchProvider})'
                            : 'Tavily Web key: Not configured',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _modelController,
                decoration: const InputDecoration(
                  labelText: 'Hugging Face Model ID',
                  hintText: 'Qwen/Qwen3.5-9B',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _keyController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Hugging Face API Key (blank keeps current)',
                  hintText: 'hf_...',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _tavilyController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Tavily Web Search Key (blank keeps current)',
                  hintText: 'tvly-...',
                ),
              ),
              if (_testResult != null) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _testResult!.ok
                        ? semantic.positiveBg
                        : semantic.warningBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hugging Face (HTTP ${_testResult!.statusCode}): ${_testResult!.message}',
                        style: TextStyle(
                          fontSize: 12,
                          color: _testResult!.ok
                              ? semantic.positiveFg
                              : semantic.warningFg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tavily Web (HTTP ${_testResult!.webStatusCode}): ${_testResult!.webMessage}',
                        style: TextStyle(
                          fontSize: 12,
                          color: _testResult!.webOk
                              ? semantic.positiveFg
                              : semantic.negativeFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: _testing ? null : _testConnection,
                    icon: _testing
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.plugZap, size: 14),
                    label: Text(_testing ? 'Testing...' : 'Test Connections'),
                  ),
                  FilledButton(
                    onPressed: _saving ? null : _saveAndClose,
                    child: Text(_saving ? 'Saving...' : 'Save Config'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
