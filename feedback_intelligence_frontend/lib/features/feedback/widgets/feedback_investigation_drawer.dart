import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../data/models/feedback_item.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/repository_providers.dart';
import '../../../shared/widgets/sentiment_badge.dart';

/// Opens a smooth right-side investigation drawer on Desktop/Tablet, or a
/// full-screen detail view on Mobile, for reading and analyzing a feedback item.
Future<void> showFeedbackInvestigationPanel(
  BuildContext context,
  FeedbackItem item,
) {
  final isMobile = MediaQuery.sizeOf(context).width < 720;
  final disableAnimations =
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  if (isMobile) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text('Investigate ${item.id}'),
            leading: IconButton(
              tooltip: 'Back to feedback list',
              icon: const Icon(LucideIcons.arrowLeft),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          body: SafeArea(
            child: _FeedbackInvestigationContent(
              initialItem: item,
              isFullScreen: true,
            ),
          ),
        ),
      ),
    );
  }

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close feedback investigation drawer',
    barrierColor: Colors.black.withValues(alpha: 0.28),
    transitionDuration: disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, _, _) {
      final width = math.min(540.0, MediaQuery.sizeOf(dialogContext).width * 0.92);
      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: dialogContext.semanticColors.surface,
          elevation: 16,
          child: SizedBox(
            width: width,
            height: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: dialogContext.semanticColors.border),
                ),
              ),
              child: _FeedbackInvestigationContent(
                initialItem: item,
                isFullScreen: false,
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      if (disableAnimations) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

class _FeedbackInvestigationContent extends ConsumerStatefulWidget {
  const _FeedbackInvestigationContent({
    required this.initialItem,
    required this.isFullScreen,
  });

  final FeedbackItem initialItem;
  final bool isFullScreen;

  @override
  ConsumerState<_FeedbackInvestigationContent> createState() =>
      _FeedbackInvestigationContentState();
}

class _FeedbackInvestigationContentState
    extends ConsumerState<_FeedbackInvestigationContent> {
  late FeedbackItem _item;
  late SentimentType _sentiment;
  late TextEditingController _categoryController;
  late FeedbackPriority _priority;
  late String _status;
  late bool _verifyHuman;
  late String _splitRole;
  late TextEditingController _noteController;
  bool _saving = false;
  bool _showAdvancedNlp = false;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _sentiment = _item.sentiment;
    _categoryController = TextEditingController(text: _item.category);
    _priority = _item.priority;
    _status = _item.status;
    _verifyHuman = _item.verifyHuman;
    _splitRole = _item.splitRole ?? 'train_human';
    _noteController = TextEditingController(text: _item.internalNote ?? '');
    _refreshFromDetailEndpoint();
  }

  Future<void> _refreshFromDetailEndpoint() async {
    try {
      final latest = await ref
          .read(feedbackRepositoryProvider)
          .fetchFeedbackDetail(_item.id);
      if (!mounted) return;
      final unchanged = _sentiment == _item.sentiment &&
          _categoryController.text.trim() == _item.category &&
          _priority == _item.priority &&
          _status == _item.status &&
          _verifyHuman == _item.verifyHuman &&
          _noteController.text.trim() == (_item.internalNote ?? '').trim();
      setState(() {
        _item = latest;
        if (unchanged) {
          _sentiment = latest.sentiment;
          _categoryController.text = latest.category;
          _priority = latest.priority;
          _status = latest.status;
          _verifyHuman = latest.verifyHuman;
          _splitRole = latest.splitRole ?? 'train_human';
          _noteController.text = latest.internalNote ?? '';
        }
      });
    } catch (_) {
      // Keep the row item snapshot seamlessly when detail sync is unavailable.
    }
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  bool get _hasUnsavedChanges {
    final trimmedNote = _noteController.text.trim();
    final origNote = (_item.internalNote ?? '').trim();
    return _sentiment != _item.sentiment ||
        _categoryController.text.trim() != _item.category ||
        _priority != _item.priority ||
        _status != _item.status ||
        _verifyHuman != _item.verifyHuman ||
        (_verifyHuman && _splitRole != (_item.splitRole ?? 'train_human')) ||
        trimmedNote != origNote;
  }

  Future<void> _handleClose() async {
    if (!_hasUnsavedChanges) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: const Text(
          'You modified triage priority, status, or notes without saving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard Changes'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _confirmClearNote() async {
    if (_noteController.text.trim().isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear internal note?'),
        content: const Text(
          'This removes your triage note text for this review.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear Note'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _noteController.clear());
    }
  }

  Future<void> _saveChanges() async {
    setState(() => _saving = true);
    try {
      final noteText = _noteController.text.trim();
      final catText = _categoryController.text.trim();
      final updated = _item.copyWith(
        sentiment: _sentiment,
        category: catText.isEmpty ? _item.category : catText,
        priority: _priority,
        status: _status,
        internalNote: noteText.isEmpty ? null : noteText,
        clearInternalNote: noteText.isEmpty,
        verifyHuman: _verifyHuman,
        splitRole: _verifyHuman ? _splitRole : _item.splitRole,
      );
      await ref.read(feedbackExplorerProvider.notifier).updateRecord(updated);
      if (!mounted) return;
      setState(() {
        _item = updated;
        _sentiment = updated.sentiment;
        _categoryController.text = updated.category;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved investigation updates for ${_item.id}.')),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save changes: $err')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final hasMixedAspectSentiments = _item.aspectSentiments.any(
          (a) => a.sentiment != _item.sentiment,
        ) &&
        _item.aspectSentiments.isNotEmpty;

    return Column(
      children: [
        if (!widget.isFullScreen)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: semantic.border)),
            ),
            child: Row(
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
                    _item.id,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Feedback Investigation',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Copy original feedback',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _item.text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Feedback text copied to clipboard.'),
                      ),
                    );
                  },
                  icon: const Icon(LucideIcons.copy, size: 17),
                ),
                IconButton(
                  tooltip: 'Close investigation drawer',
                  onPressed: _handleClose,
                  icon: const Icon(LucideIcons.x, size: 18),
                ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // A. Customer Information
                _DrawerSection(
                  title: 'Customer Information',
                  icon: LucideIcons.userCheck,
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      _InfoTile(label: 'Feedback ID', value: _item.id),
                      _InfoTile(
                        label: 'Customer',
                        value: _item.customerCompany.isNotEmpty &&
                                _item.customerCompany != 'Uploaded Dataset'
                            ? '${_item.customerName} (${_item.customerCompany})'
                            : _item.customerName,
                      ),
                      if (_item.customerEmail.trim().isNotEmpty)
                        _InfoTile(
                          label: 'Customer Email / Contact',
                          value: _item.customerEmail,
                        ),
                      _InfoTile(label: 'Source', value: _item.source),
                      _InfoTile(
                        label: 'Submitted Date',
                        value: _item.hasValidDate
                            ? AppFormatters.shortDate(_item.submittedAt)
                            : 'Not provided in dataset',
                      ),
                      if (_item.ratingRaw != null)
                        _InfoTile(
                          label: 'Rating',
                          value:
                              '${_item.ratingRaw}${_item.ratingScale != null ? ' (${_item.ratingScale})' : ''}',
                        ),
                      if (_item.clusterLabel != null &&
                          _item.clusterLabel!.isNotEmpty)
                        _InfoTile(
                          label: 'Recurring Cluster',
                          value: _item.clusterLabel!,
                        ),
                      for (final entry in _item.metadata.entries.take(6))
                        if (entry.value != null &&
                            entry.value.toString().trim().isNotEmpty)
                          _InfoTile(
                            label: entry.key,
                            value: entry.value.toString(),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // B. Original Feedback
                _DrawerSection(
                  title: 'Original Feedback',
                  icon: LucideIcons.messageSquareQuote,
                  trailing: widget.isFullScreen
                      ? IconButton(
                          tooltip: 'Copy original feedback',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _item.text));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Feedback text copied to clipboard.'),
                              ),
                            );
                          },
                          icon: const Icon(LucideIcons.copy, size: 15),
                        )
                      : null,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: semantic.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: semantic.border),
                    ),
                    child: SelectableText(
                      _item.text,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        height: 1.55,
                        color: semantic.textPrimary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // C. Sentiment Analysis (Document-level overall sentiment)
                _DrawerSection(
                  title: 'Sentiment Analysis',
                  icon: LucideIcons.activity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SentimentBadge(sentiment: _item.sentiment),
                          _InfoTile(
                            label: 'Sentiment Score / Confidence',
                            value: '${(_item.sentimentScore * 100).round()}%',
                          ),
                        ],
                      ),
                      if (hasMixedAspectSentiments) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: semantic.primarySoft.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Mixed opinions detected: Overall sentiment summarizes the full review, while specific aspects below hold independent sentiments.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // D. Category, Priority & Extracted Keywords
                _DrawerSection(
                  title: 'Category, Keywords & Priority',
                  icon: LucideIcons.tag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _InfoTile(
                            label: 'Detected Category',
                            value: _item.category,
                          ),
                          PriorityBadge(priority: _item.priority),
                        ],
                      ),
                      if (_item.keyPhrases.isNotEmpty || _item.tags.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Extracted Keywords',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: semantic.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final kw in {
                              ..._item.keyPhrases,
                              ..._item.tags,
                            })
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: semantic.surfaceMuted,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: semantic.border),
                                ),
                                child: Text(
                                  kw,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantic.textPrimary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // E. Aspect-Level Sentiment (strictly backend-computed ABSA)
                _DrawerSection(
                  title: 'Aspect-Level Sentiment',
                  icon: LucideIcons.layers,
                  child: _item.aspectSentiments.isEmpty
                      ? Text(
                          'No separate aspect-level breakdown detected for this review.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantic.textMuted,
                          ),
                        )
                      : Column(
                          children: [
                            for (var i = 0;
                                i < _item.aspectSentiments.length;
                                i++) ...[
                              _AspectAnalysisRow(
                                aspect: _item.aspectSentiments[i],
                              ),
                              if (i < _item.aspectSentiments.length - 1)
                                const SizedBox(height: 8),
                            ],
                          ],
                        ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Team Triage & Human Label Curation (preserved + enhanced)
                _DrawerSection(
                  title: 'Triage, Labels & Investigation Notes',
                  icon: LucideIcons.clipboardEdit,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (context, c) {
                          final halfW = (c.maxWidth - 10) / 2;
                          final fullOrHalf = c.maxWidth < 360 ? c.maxWidth : halfW;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              SizedBox(
                                width: fullOrHalf,
                                child: DropdownButtonFormField<SentimentType>(
                                  initialValue: _sentiment,
                                  decoration: const InputDecoration(
                                    labelText: 'Sentiment Label',
                                  ),
                                  items: [
                                    for (final s in SentimentType.values)
                                      DropdownMenuItem(
                                        value: s,
                                        child: Text(s.label),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _sentiment = v);
                                    }
                                  },
                                ),
                              ),
                              SizedBox(
                                width: fullOrHalf,
                                child: TextField(
                                  controller: _categoryController,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Category',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: fullOrHalf,
                                child:
                                    DropdownButtonFormField<FeedbackPriority>(
                                  initialValue: _priority,
                                  decoration: const InputDecoration(
                                    labelText: 'Priority',
                                  ),
                                  items: [
                                    for (final p in FeedbackPriority.values)
                                      DropdownMenuItem(
                                        value: p,
                                        child: Text(p.label),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _priority = v);
                                    }
                                  },
                                ),
                              ),
                              SizedBox(
                                width: fullOrHalf,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _status,
                                  decoration: const InputDecoration(
                                    labelText: 'Status',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'Open',
                                      child: Text('Open'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'In Review',
                                      child: Text('In Review'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'Resolved',
                                      child: Text('Resolved'),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => _status = v);
                                  },
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Mark as Human-Verified Label',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Include this verified record in workspace ML training or isolated gold evaluation.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Switch.adaptive(
                            value: _verifyHuman,
                            onChanged: (v) => setState(() => _verifyHuman = v),
                          ),
                        ],
                      ),
                      if (_verifyHuman) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _splitRole == 'gold_eval'
                              ? 'gold_eval'
                              : 'train_human',
                          decoration: const InputDecoration(
                            labelText: 'ML Dataset Split Role',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'train_human',
                              child: Text('Human Training Label (train_human)'),
                            ),
                            DropdownMenuItem(
                              value: 'gold_eval',
                              child: Text('Gold Evaluation Holdout (gold_eval)'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _splitRole = v);
                          },
                        ),
                      ],
                      const SizedBox(height: 10),
                      TextField(
                        controller: _noteController,
                        minLines: 2,
                        maxLines: 4,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Internal Investigation Note',
                          hintText:
                              'Document findings or assign next investigation step...',
                          suffixIcon: _noteController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear note',
                                  onPressed: _confirmClearNote,
                                  icon: const Icon(LucideIcons.trash2, size: 15),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _saveChanges,
                          icon: Icon(
                            _saving ? LucideIcons.loader : LucideIcons.check,
                            size: 15,
                          ),
                          label: Text(_saving ? 'Saving...' : 'Save Changes'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // F. Advanced NLP Details (collapsed by default)
                Container(
                  decoration: BoxDecoration(
                    color: semantic.surfaceMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: semantic.border),
                  ),
                  child: Column(
                    children: [
                      InkWell(
                        onTap: () => setState(
                          () => _showAdvancedNlp = !_showAdvancedNlp,
                        ),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.cpu,
                                size: 16,
                                color: semantic.textSecondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Advanced NLP Details',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Icon(
                                _showAdvancedNlp
                                    ? LucideIcons.chevronUp
                                    : LucideIcons.chevronDown,
                                size: 16,
                                color: semantic.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showAdvancedNlp)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Divider(height: 1, color: semantic.border),
                              const SizedBox(height: 10),
                              if (_item.cleanedText != null &&
                                  _item.cleanedText!.isNotEmpty) ...[
                                Text(
                                  'Cleaned Text',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: semantic.textMuted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _item.cleanedText!,
                                  style: theme.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 10),
                              ],
                              if (_item.mlTokens.isNotEmpty) ...[
                                Text(
                                  'Lemmatized Tokens (${_item.mlTokens.length})',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: semantic.textMuted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _item.mlTokens.join(', '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                              Text(
                                'Technical Scores',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: semantic.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Confidence: ${_item.sentimentScore.toStringAsFixed(3)}'
                                '${_item.vaderCompound != null ? ' · VADER Compound: ${_item.vaderCompound!.toStringAsFixed(3)}' : ''}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DrawerSection extends StatelessWidget {
  const _DrawerSection({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: semantic.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: semantic.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: AppColors.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: semantic.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: semantic.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: semantic.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              color: semantic.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _AspectAnalysisRow extends StatelessWidget {
  const _AspectAnalysisRow({required this.aspect});

  final AspectSentimentItem aspect;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    return Container(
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
          Row(
            children: [
              Expanded(
                child: Text(
                  aspect.aspect,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SentimentBadge(sentiment: aspect.sentiment, compact: true),
              const SizedBox(width: 8),
              Text(
                '${(aspect.confidence * 100).round()}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: semantic.textMuted,
                ),
              ),
            ],
          ),
          if (aspect.evidence.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '"${aspect.evidence}"',
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: semantic.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
