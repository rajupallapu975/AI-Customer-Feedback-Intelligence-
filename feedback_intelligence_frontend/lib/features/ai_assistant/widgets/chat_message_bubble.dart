import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/assistant_models.dart';

class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.onCitationTap,
    required this.onFollowUpTap,
    this.onAcceptRule,
  });

  final ChatMessage message;
  final ValueChanged<String> onCitationTap;
  final ValueChanged<String> onFollowUpTap;
  final ValueChanged<ProposedKnowledgeRule>? onAcceptRule;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final isUser = message.role == ChatRole.user;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: isUser ? AppColors.primary : semantic.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: isUser ? null : Border.all(color: semantic.border),
            boxShadow: isUser
                ? null
                : [
                    BoxShadow(
                      color: semantic.cardShadow,
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: isUser ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Icon(
                    isUser ? LucideIcons.user : LucideIcons.bot,
                    size: 14,
                    color: isUser
                        ? Colors.white.withValues(alpha: 0.9)
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      isUser ? 'You' : 'AI Feedback Assistant',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isUser
                            ? Colors.white.withValues(alpha: 0.92)
                            : semantic.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppFormatters.time(message.timestamp),
                    style: TextStyle(
                      fontSize: 11,
                      color: isUser
                          ? Colors.white.withValues(alpha: 0.72)
                          : semantic.textMuted,
                    ),
                  ),
                  if (!isUser && message.llmMode != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: message.llmMode == 'huggingface'
                            ? semantic.positiveBg
                            : semantic.surfaceMuted,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: message.llmMode == 'huggingface'
                              ? AppColors.positive.withValues(alpha: 0.35)
                              : semantic.border,
                        ),
                      ),
                      child: Text(
                        message.llmMode == 'huggingface'
                            ? (message.model ?? 'Qwen/Qwen3.5-9B')
                            : message.llmMode == 'local_rag_fallback'
                                ? 'Local RAG Fallback'
                                : (message.model ?? 'Qwen/Qwen3.5-9B'),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: message.llmMode == 'huggingface'
                              ? semantic.positiveFg
                              : semantic.textSecondary,
                        ),
                      ),
                    ),
                  ],
                  if (!isUser) ...[
                    const Spacer(),
                    IconButton(
                      tooltip: 'Copy response',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: message.content));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('AI response copied to clipboard.'),
                          ),
                        );
                      },
                      icon: Icon(
                        LucideIcons.copy,
                        size: 14,
                        color: semantic.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              _FormattedMessageText(
                content: message.content,
                textColor: isUser ? Colors.white : semantic.textPrimary,
                baseStyle: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.55,
                  color: isUser ? Colors.white : semantic.textPrimary,
                ),
              ),
              if (!isUser &&
                  message.llmStatusNote != null &&
                  message.llmStatusNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: semantic.warningBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    message.llmStatusNote!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: semantic.warningFg,
                    ),
                  ),
                ),
              ],
              if (message.citations.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Cited records:',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    for (final id in message.citations)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          id,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        onPressed: () => onCitationTap(id),
                      ),
                  ],
                ),
              ],
              if (message.webSources.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Web sources:',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    for (var i = 0; i < message.webSources.length; i++)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(
                          LucideIcons.globe,
                          size: 13,
                          color: AppColors.secondary,
                        ),
                        label: Text(
                          '[W${i + 1}] ${message.webSources[i].title}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondary,
                          ),
                        ),
                        onPressed: () => _showWebSourceDialog(
                          context,
                          message.webSources[i],
                        ),
                      ),
                  ],
                ),
              ],
              if (message.proposedKnowledgeRule != null &&
                  message.proposedKnowledgeRule!.text.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: semantic.primarySoft.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.bookOpenCheck,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Suggested Workspace Rule (${message.proposedKnowledgeRule!.label})',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message.proposedKnowledgeRule!.text,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (onAcceptRule != null) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                onAcceptRule!(message.proposedKnowledgeRule!),
                            icon: const Icon(LucideIcons.plus, size: 13),
                            label: const Text('Save to Workspace Playbook'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (message.suggestedFollowUps.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final q in message.suggestedFollowUps)
                      ActionChip(
                        avatar: const Icon(
                          LucideIcons.sparkles,
                          size: 13,
                          color: AppColors.primary,
                        ),
                        label: Text(q),
                        onPressed: () => onFollowUpTap(q),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showWebSourceDialog(BuildContext context, WebSourceCitation src) {
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          children: [
            const Icon(LucideIcons.globe, size: 18, color: AppColors.secondary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                src.title,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (src.snippet.isNotEmpty) ...[
                Text(src.snippet, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 12),
              ],
              SelectableText(
                src.url,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: src.url));
              Navigator.of(dialogCtx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Web URL copied to clipboard.')),
              );
            },
            child: const Text('Copy URL'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

/// Renders lightweight inline `**bold**` spans cleanly without heavy dependencies.
class _FormattedMessageText extends StatelessWidget {
  const _FormattedMessageText({
    required this.content,
    required this.textColor,
    this.baseStyle,
  });

  final String content;
  final Color textColor;
  final TextStyle? baseStyle;

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    final parts = content.split('**');
    for (var i = 0; i < parts.length; i++) {
      final isBold = i.isOdd;
      spans.add(
        TextSpan(
          text: parts[i],
          style: isBold
              ? baseStyle?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: textColor,
                )
              : baseStyle?.copyWith(color: textColor),
        ),
      );
    }

    return SelectableText.rich(TextSpan(children: spans));
  }
}
