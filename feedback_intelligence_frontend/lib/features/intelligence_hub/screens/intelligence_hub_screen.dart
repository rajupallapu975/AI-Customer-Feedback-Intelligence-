import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/workspace_models.dart';
import '../../../providers/dataset_providers.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/repository_providers.dart';
import '../../../providers/workspace_providers.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/state_views.dart';

/// Unified Playbook ("Teach the AI Your Rules"), Semantic Clusters & ML Evaluation Lab screen.
class IntelligenceHubScreen extends ConsumerStatefulWidget {
  const IntelligenceHubScreen({super.key});

  @override
  ConsumerState<IntelligenceHubScreen> createState() =>
      _IntelligenceHubScreenState();
}

class _IntelligenceHubScreenState extends ConsumerState<IntelligenceHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = Responsive.pagePadding(context);
    final semantic = context.semanticColors;

    return Padding(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                title: 'Business Playbook & ML Lab',
                subtitle:
                    'Teach the AI your goals, policies & constraints, inspect semantic clusters, benchmark ML models, and verify ground-truth labels.',
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                decoration: BoxDecoration(
                  color: semantic.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: semantic.border),
                ),
                child: TabBar(
                  controller: _tabController,
                  tabs: const [
                    Tab(
                      icon: Icon(LucideIcons.bookOpenCheck, size: 16),
                      text: 'Business Knowledge Playbook',
                    ),
                    Tab(
                      icon: Icon(LucideIcons.brainCircuit, size: 16),
                      text: 'Clusters & ML Evaluation Lab',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: const [
                    _BusinessPlaybookTab(),
                    _MlEvaluationAndClustersTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusinessPlaybookTab extends ConsumerStatefulWidget {
  const _BusinessPlaybookTab();

  @override
  ConsumerState<_BusinessPlaybookTab> createState() =>
      _BusinessPlaybookTabState();
}

class _BusinessPlaybookTabState extends ConsumerState<_BusinessPlaybookTab> {
  final TextEditingController _guidelinesCtrl = TextEditingController();
  List<String> _goals = [];
  List<String> _policies = [];
  List<String> _constraints = [];
  List<String> _focusTopics = [];
  List<String> _excludedTopics = [];
  List<LearnedKnowledgeRule> _learnedRules = [];
  String? _loadedWorkspace;
  bool _saving = false;

  @override
  void dispose() {
    _guidelinesCtrl.dispose();
    super.dispose();
  }

  void _syncFromPlaybook(WorkspaceKnowledgePlaybook pb) {
    if (_loadedWorkspace == pb.workspaceId &&
        (_goals.isNotEmpty ||
            _policies.isNotEmpty ||
            _constraints.isNotEmpty ||
            _guidelinesCtrl.text.isNotEmpty)) {
      return;
    }
    _loadedWorkspace = pb.workspaceId;
    _goals = List.of(pb.goals);
    _policies = List.of(pb.policies);
    _constraints = List.of(pb.constraints);
    _focusTopics = List.of(pb.focusTopics);
    _excludedTopics = List.of(pb.excludedTopics);
    _learnedRules = List.of(pb.learnedRules);
    _guidelinesCtrl.text = pb.guidelines;
  }

  Future<void> _savePlaybook() async {
    setState(() => _saving = true);
    try {
      final wsId = ref.read(activeWorkspaceIdProvider);
      await ref.read(workspaceRepositoryProvider).updatePlaybook(
            WorkspaceKnowledgePlaybook(
              workspaceId: wsId,
              goals: _goals,
              policies: _policies,
              constraints: _constraints,
              focusTopics: _focusTopics,
              excludedTopics: _excludedTopics,
              guidelines: _guidelinesCtrl.text.trim(),
              learnedRules: _learnedRules,
            ),
          );
      ref.invalidate(knowledgePlaybookProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Saved workspace Business Playbook — recommendations and AI chat updated.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _promptAddItem(String title, List<String> target) async {
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'Enter concise business rule, SLA, goal, or constraint...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Add Rule'),
          ),
        ],
      ),
    );
    if (added != null && added.isNotEmpty && mounted) {
      setState(() {
        if (!target.contains(added)) target.add(added);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pbAsync = ref.watch(knowledgePlaybookProvider);
    final semantic = context.semanticColors;

    return pbAsync.when(
      loading: () =>
          const LoadingStateView(label: 'Loading workspace playbook...'),
      error: (err, _) => ErrorStateView(
        message: err.toString(),
        onRetry: () => ref.invalidate(knowledgePlaybookProvider),
      ),
      data: (pb) {
        _syncFromPlaybook(pb);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SaasCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Workspace Strategy & Rules',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'These rules steer priority scoring, recommendations, and AI Assistant responses for this workspace only.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _saving ? null : _savePlaybook,
                          icon: const Icon(LucideIcons.save, size: 15),
                          label: Text(_saving ? 'Saving...' : 'Save Playbook'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _RuleBucketEditor(
                      title: 'Business Goals',
                      subtitle:
                          'Issues supporting these goals receive higher priority weight.',
                      icon: LucideIcons.target,
                      color: AppColors.positive,
                      items: _goals,
                      onAdd: () => _promptAddItem('Add Business Goal', _goals),
                      onRemove: (item) => setState(() => _goals.remove(item)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _RuleBucketEditor(
                      title: 'Policies & SLAs',
                      subtitle:
                          'Refund policies, warranty windows, and service SLAs.',
                      icon: LucideIcons.shieldCheck,
                      color: AppColors.primary,
                      items: _policies,
                      onAdd: () =>
                          _promptAddItem('Add Policy or SLA', _policies),
                      onRemove: (item) =>
                          setState(() => _policies.remove(item)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _RuleBucketEditor(
                      title: 'Operational Constraints (Must Not Violate)',
                      subtitle:
                          'AI avoids infeasible recommendations violating these boundaries.',
                      icon: LucideIcons.ban,
                      color: AppColors.negative,
                      items: _constraints,
                      onAdd: () => _promptAddItem(
                        'Add Operational Constraint',
                        _constraints,
                      ),
                      onRemove: (item) =>
                          setState(() => _constraints.remove(item)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _RuleBucketEditor(
                      title: 'Priority Focus Topics & Excluded Out-of-Scope Areas',
                      subtitle:
                          'Highlight topics to track closely or deprioritize.',
                      icon: LucideIcons.slidersHorizontal,
                      color: AppColors.secondary,
                      items: [
                        for (final f in _focusTopics) 'Focus: $f',
                        for (final ex in _excludedTopics) 'Exclude: $ex',
                      ],
                      onAdd: () => _promptAddItem(
                        'Add Focus Topic',
                        _focusTopics,
                      ),
                      onRemove: (label) {
                        setState(() {
                          if (label.startsWith('Focus: ')) {
                            _focusTopics.remove(label.substring(7));
                          } else if (label.startsWith('Exclude: ')) {
                            _excludedTopics.remove(label.substring(9));
                          }
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Additional Seller Context & Domain Notes',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _guidelinesCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText:
                            'e.g. Our dine-in peak rush is 7-9 PM Friday-Sunday. Packaging comes from an external vendor.',
                        fillColor: semantic.surfaceMuted,
                        filled: true,
                      ),
                    ),
                  ],
                ),
              ),
              if (_learnedRules.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                SaasCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rules Learned From Chatbot Conversations',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      for (final rule in _learnedRules)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.sparkles,
                                size: 14,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '[${rule.kind}] ${rule.text}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RuleBucketEditor extends StatelessWidget {
  const _RuleBucketEditor({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.items,
    required this.onAdd,
    required this.onRemove,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final List<String> items;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: semantic.surfaceMuted.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: semantic.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    Text(
                      subtitle,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: onAdd,
                icon: const Icon(LucideIcons.plus, size: 13),
                label: const Text('Add'),
              ),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final item in items)
                  InputChip(
                    label: Text(item, style: const TextStyle(fontSize: 12)),
                    onDeleted: () => onRemove(item),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MlEvaluationAndClustersTab extends ConsumerStatefulWidget {
  const _MlEvaluationAndClustersTab();

  @override
  ConsumerState<_MlEvaluationAndClustersTab> createState() =>
      _MlEvaluationAndClustersTabState();
}

class _MlEvaluationAndClustersTabState
    extends ConsumerState<_MlEvaluationAndClustersTab> {
  bool _retraining = false;

  Future<void> _retrainWorkspace({bool forcePromote = false}) async {
    setState(() => _retraining = true);
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .retrainModels(forcePromote: forcePromote);
      ref.invalidate(mlOverviewProvider);
      ref.invalidate(mlClustersProvider);
      ref.invalidate(datasetProvider);
      ref.invalidate(feedbackExplorerProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Completed workspace ML evaluation & gated retraining.',
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Retrain failed: $err')),
      );
    } finally {
      if (mounted) setState(() => _retraining = false);
    }
  }

  Future<void> _openGoldLabelDialog() async {
    final repo = ref.read(workspaceRepositoryProvider);
    final candidates = await repo.sampleGoldCandidates(size: 12);
    if (!mounted) return;
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Upload a dataset first to label gold evaluation samples.'),
        ),
      );
      return;
    }

    final drafted = [
      for (final c in candidates)
        {
          'feedback_id': c['feedback_id'],
          'text': c['text'],
          'rating_raw': c['rating_raw'],
          'sentiment': c['predicted_sentiment'] ?? 'Neutral',
          'priority': c['predicted_priority'] ?? 'Medium',
          'split_role': 'gold_eval',
        },
    ];

    final savedCount = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Verify Gold Evaluation & Training Labels'),
          content: SizedBox(
            width: 640,
            height: 420,
            child: ListView.separated(
              itemCount: drafted.length,
              separatorBuilder: (_, _) => const Divider(height: 14),
              itemBuilder: (_, idx) {
                final row = drafted[idx];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${row['feedback_id']} · ${row['text']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        DropdownButton<String>(
                          value: row['sentiment'] as String,
                          items: const ['Positive', 'Negative', 'Neutral']
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s,
                                  child: Text('Sent: $s', style: TextStyle(fontSize: 12)),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => row['sentiment'] = v);
                            }
                          },
                        ),
                        DropdownButton<String>(
                          value: row['priority'] as String,
                          items: const ['Critical', 'High', 'Medium', 'Low']
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p,
                                  child: Text('Pri: $p', style: TextStyle(fontSize: 12)),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => row['priority'] = v);
                            }
                          },
                        ),
                        DropdownButton<String>(
                          value: row['split_role'] as String,
                          items: const [
                            DropdownMenuItem(
                              value: 'gold_eval',
                              child: Text('Holdout Gold Eval', style: TextStyle(fontSize: 12)),
                            ),
                            DropdownMenuItem(
                              value: 'train_human',
                              child: Text('Human Train Set', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => row['split_role'] = v);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(0),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final count = await repo.saveAnnotations([
                  for (final r in drafted)
                    {
                      'feedback_id': r['feedback_id'],
                      'sentiment': r['sentiment'],
                      'priority': r['priority'],
                      'split_role': r['split_role'],
                    },
                ]);
                if (ctx.mounted) Navigator.of(ctx).pop(count);
              },
              child: const Text('Save Verified Labels'),
            ),
          ],
        ),
      ),
    );

    if (savedCount != null && savedCount > 0 && mounted) {
      ref.invalidate(mlOverviewProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved $savedCount human-verified labels. Run Retrain Models to evaluate on them.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mlAsync = ref.watch(mlOverviewProvider);
    final clustersAsync = ref.watch(mlClustersProvider);
    final semantic = context.semanticColors;

    return mlAsync.when(
      loading: () =>
          const LoadingStateView(label: 'Loading workspace ML metrics...'),
      error: (err, _) => ErrorStateView(
        message: err.toString(),
        onRetry: () => ref.invalidate(mlOverviewProvider),
      ),
      data: (ml) {
        final activeModels =
            ml['active_models'] as Map<String, dynamic>? ?? const {};
        final sentModel = activeModels['sentiment'] as Map<String, dynamic>?;
        final priModel = activeModels['priority'] as Map<String, dynamic>?;
        final absaModel = activeModels['absa'] as Map<String, dynamic>?;
        final annCounts =
            ml['annotation_counts'] as Map<String, dynamic>? ?? const {};
        final versions = (ml['versions'] as List<dynamic>? ?? const [])
            .map((e) => MlModelVersionItem.fromJson(e as Map<String, dynamic>))
            .toList();

        final benchmarks = (sentModel?['metrics']?['benchmark_comparison']
                as List<dynamic>? ??
            const []);
        final clusterData = clustersAsync.value ?? const {};
        final clusterList = (clusterData['clusters'] as List<dynamic>? ?? const [])
            .map((e) => FeedbackClusterItem.fromJson(e as Map<String, dynamic>))
            .toList();

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SaasCard(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active ML Pipeline & Human Gold Set',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Gold Eval labels: ${annCounts['gold_eval'] ?? 0} · Human Train labels: ${annCounts['train_human'] ?? 0} · Priority Status: ${priModel == null ? 'Rule Fallback (requires >=16 verified labels)' : '${priModel['algorithm']} (${priModel['eval_source']})'}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _openGoldLabelDialog,
                          icon: const Icon(LucideIcons.tags, size: 14),
                          label: const Text('Label Gold Sample'),
                        ),
                        FilledButton.icon(
                          onPressed: _retraining
                              ? null
                              : () => _retrainWorkspace(forcePromote: false),
                          icon: _retraining
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(LucideIcons.refreshCw, size: 14),
                          label: Text(
                            _retraining ? 'Training...' : 'Retrain Models',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (benchmarks.isNotEmpty) ...[
                SaasCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sentiment Classification Benchmark (LogReg vs Linear SVM vs Naive Bayes)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Trained strictly on text features · Source: ${sentModel?['training_source'] ?? 'bootstrap'} · Eval: ${sentModel?['eval_source'] ?? 'cv'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Algorithm')),
                            DataColumn(label: Text('Eval Source')),
                            DataColumn(label: Text('Accuracy')),
                            DataColumn(label: Text('Macro F1')),
                            DataColumn(label: Text('Precision')),
                            DataColumn(label: Text('Recall')),
                            DataColumn(label: Text('Speed (ms)')),
                          ],
                          rows: [
                            for (final b in benchmarks)
                              DataRow(
                                cells: [
                                  DataCell(Text('${b['algorithm']}')),
                                  DataCell(Text('${b['eval_source']}')),
                                  DataCell(Text(
                                      '${((b['accuracy'] as num? ?? 0) * 100).toStringAsFixed(1)}%')),
                                  DataCell(Text(
                                      '${((b['macro_f1'] as num? ?? 0) * 100).toStringAsFixed(1)}%')),
                                  DataCell(Text(
                                      '${((b['macro_precision'] as num? ?? 0) * 100).toStringAsFixed(1)}%')),
                                  DataCell(Text(
                                      '${((b['macro_recall'] as num? ?? 0) * 100).toStringAsFixed(1)}%')),
                                  DataCell(Text('${b['fit_ms'] ?? '-'}')),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (clusterList.isNotEmpty) ...[
                SaasCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Semantic Problem Clusters (${clusterData['method'] ?? 'SVD + K-Means'})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (clusterData['silhouette_score'] != null)
                            Chip(
                              label: Text(
                                'Silhouette: ${clusterData['silhouette_score']}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final c in clusterList)
                            Container(
                              width: 320,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: semantic.surfaceMuted,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: semantic.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          c.label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                      ),
                                      Text(
                                        '${c.count} (${c.negativeRate.toStringAsFixed(0)}% neg)',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: c.negativeRate >= 40
                                              ? AppColors.negative
                                              : semantic.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  if (c.keywords.isNotEmpty)
                                    Text(
                                      'Keywords: ${c.keywords.join(', ')}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: () {
                                      ref
                                          .read(feedbackFilterProvider.notifier)
                                          .clearAll();
                                      ref
                                          .read(feedbackFilterProvider.notifier)
                                          .setSearchQuery(
                                            c.label.split(' & ').first,
                                          );
                                      context.go(AppRoutes.feedback);
                                    },
                                    icon: const Icon(LucideIcons.search, size: 13),
                                    label: const Text('Inspect Cluster'),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (absaModel != null) ...[
                SaasCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ABSA Training-Label Quality Audit',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Eval source: ${absaModel['eval_source']} · Accuracy: ${absaModel['metrics']?['validation_accuracy'] ?? 'N/A'} · Audit: ${absaModel['metrics']?['label_quality_audit'] ?? const {}}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (versions.isNotEmpty)
                SaasCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Model Version Registry & Rollback (${versions.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      for (final v in versions.take(12))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${v.taskName.toUpperCase()} · ${v.algorithm} (${v.versionId})',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Source: ${v.trainingSource} | Eval: ${v.evalSource} (${v.evalCount} rows) | F1: ${v.metrics['macro_f1'] ?? v.metrics['silhouette_score'] ?? '-'}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: v.isActive
                              ? Chip(
                                  backgroundColor: semantic.positiveBg,
                                  label: Text(
                                    'Active',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: semantic.positiveFg,
                                    ),
                                  ),
                                )
                              : OutlinedButton(
                                  onPressed: () async {
                                    await ref
                                        .read(workspaceRepositoryProvider)
                                        .activateModelVersion(v.versionId);
                                    ref.invalidate(mlOverviewProvider);
                                  },
                                  child: const Text('Promote'),
                                ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
