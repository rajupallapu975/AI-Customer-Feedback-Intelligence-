import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/feedback_enums.dart';
import '../../data/models/feedback_item.dart';
import '../../providers/feedback_providers.dart';
import 'sentiment_badge.dart';

/// Opens an interactive detail dialog for inspecting and triaging a feedback record.
Future<void> showFeedbackDetailDialog(
  BuildContext context,
  FeedbackItem item,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FeedbackDetailDialog(item: item),
  );
}

class _FeedbackDetailDialog extends ConsumerStatefulWidget {
  const _FeedbackDetailDialog({required this.item});

  final FeedbackItem item;

  @override
  ConsumerState<_FeedbackDetailDialog> createState() =>
      _FeedbackDetailDialogState();
}

class _FeedbackDetailDialogState extends ConsumerState<_FeedbackDetailDialog> {
  late FeedbackPriority _priority;
  late String _status;
  late TextEditingController _noteController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _priority = widget.item.priority;
    _status = widget.item.status;
    _noteController = TextEditingController(
      text: widget.item.internalNote ?? '',
    );
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    setState(() => _saving = true);
    final updated = widget.item.copyWith(
      priority: _priority,
      status: _status,
      internalNote: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    );
    await ref.read(feedbackListProvider.notifier).updateRecord(updated);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Updated ${widget.item.id} triage details.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final item = widget.item;
    final initials = item.customerName
        .split(' ')
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: semantic.primarySoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item.id,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SentimentBadge(sentiment: item.sentiment),
                  const SizedBox(width: 8),
                  SourceBadge(source: item.source),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Copy feedback text',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: item.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Feedback text copied to clipboard.'),
                        ),
                      );
                    },
                    icon: const Icon(LucideIcons.copy, size: 17),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: semantic.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: semantic.border),
                ),
                child: Text(
                  '"${item.text}"',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    height: 1.55,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: semantic.primarySoft,
                    child: Text(
                      initials.isEmpty ? 'U' : initials,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.customerName} · ${item.customerCompany}',
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          '${item.customerEmail} · Submitted ${AppFormatters.shortDate(item.submittedAt)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetadataPill(
                    label: 'Category',
                    value: item.category,
                  ),
                  _MetadataPill(
                    label: 'NLP Confidence',
                    value: '${(item.sentimentScore * 100).round()}%',
                  ),
                  if (item.vaderCompound != null)
                    _MetadataPill(
                      label: 'VADER Compound',
                      value: item.vaderCompound!.toStringAsFixed(2),
                    ),
                  for (final tag in item.tags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: semantic.border),
                      ),
                      child: Text(
                        '#$tag',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
              if (item.cleanedText != null || item.mlTokens.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: semantic.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: semantic.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NLP & ML Prepared Data',
                        style: theme.textTheme.labelLarge,
                      ),
                      if (item.cleanedText != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Cleaned: ${item.cleanedText}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                      if (item.mlTokens.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'ML Tokens: ${item.mlTokens.join(', ')}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (item.aspectSentiments.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: semantic.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: semantic.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aspect-Based Sentiment (ML)',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final asp in item.aspectSentiments)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: semantic.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: semantic.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        asp.aspect,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(fontSize: 12),
                                      ),
                                      const SizedBox(width: 6),
                                      SentimentBadge(
                                        sentiment: asp.sentiment,
                                        compact: true,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        '${(asp.confidence * 100).round()}%',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (asp.evidence.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      '"${asp.evidence}"',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const Divider(),
              const SizedBox(height: AppSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 420;
                  final priorityDropdown = DropdownButtonFormField<FeedbackPriority>(
                    initialValue: _priority,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Priority'),
                    items: FeedbackPriority.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _priority = v);
                    },
                  );
                  final statusDropdown = DropdownButtonFormField<String>(
                    initialValue: _status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Triage Status'),
                    items: const ['Open', 'In Review', 'Resolved']
                        .map(
                          (s) => DropdownMenuItem(value: s, child: Text(s)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  );

                  if (compact) {
                    return Column(
                      children: [
                        priorityDropdown,
                        const SizedBox(height: 12),
                        statusDropdown,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: priorityDropdown),
                      const SizedBox(width: 12),
                      Expanded(child: statusDropdown),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _noteController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Internal Triage Note',
                  hintText: 'Add engineering ticket ID or customer follow-up context...',
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _saving ? null : _saveChanges,
                    child: Text(_saving ? 'Saving...' : 'Save Changes'),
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

class _MetadataPill extends StatelessWidget {
  const _MetadataPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: semantic.surfaceMuted,
        borderRadius: BorderRadius.circular(6),
      ),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodySmall,
          children: [
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: semantic.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
