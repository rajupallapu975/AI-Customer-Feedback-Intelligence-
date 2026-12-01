import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../data/models/report_and_settings_models.dart';
import '../../../providers/reports_providers.dart';
import '../../../providers/repository_providers.dart';
import '../../../shared/widgets/saas_card.dart';
import '../../../shared/widgets/state_views.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportCategory? _selectedCategory;

  Future<void> _exportCsv() async {
    try {
      final csv =
          await ref.read(datasetRepositoryProvider).downloadProcessedCsv();
      if (!mounted) return;
      await _showExportDialog(
        title: 'Export Processed CSV',
        suggestedFilename: 'processed_feedback_intelligence.csv',
        mimeType: 'text/csv',
        content: csv,
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV export failed: $err')),
      );
    }
  }

  Future<void> _downloadReport(
    ReportSummary report,
    DateRangePreset range,
  ) async {
    try {
      final doc = await ref
          .read(reportsRepositoryProvider)
          .downloadMarkdownReport(reportId: report.id, range: range);
      if (!mounted) return;
      await _showExportDialog(
        title: 'Download ${report.title}',
        suggestedFilename: '${report.id}.md',
        mimeType: 'text/markdown',
        content: doc,
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Report generation failed: $err')),
      );
    }
  }

  Future<void> _showExportDialog({
    required String title,
    required String suggestedFilename,
    required String mimeType,
    required String content,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final semantic = dialogContext.semanticColors;
        return Dialog(
          insetPadding: const EdgeInsets.all(AppSpacing.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(dialogContext).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        icon: const Icon(LucideIcons.x, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Generated from backend dataset ($suggestedFilename)',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 280),
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: semantic.surfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: semantic.border),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        content,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: content));
                          Navigator.of(dialogContext).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Export copied to clipboard.'),
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.copy, size: 15),
                        label: const Text('Copy to Clipboard'),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final navigator = Navigator.of(dialogContext);
                          try {
                            final location = await getSaveLocation(
                              suggestedName: suggestedFilename,
                            );
                            if (location == null) return;
                            final bytes = Uint8List.fromList(
                              utf8.encode(content),
                            );
                            final xfile = XFile.fromData(
                              bytes,
                              mimeType: mimeType,
                              name: suggestedFilename,
                            );
                            await xfile.saveTo(location.path);
                            if (dialogContext.mounted) {
                              navigator.pop();
                            }
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Saved $suggestedFilename successfully.',
                                  ),
                                ),
                              );
                            }
                          } catch (_) {
                            await Clipboard.setData(
                              ClipboardData(text: content),
                            );
                            if (dialogContext.mounted) {
                              navigator.pop();
                            }
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Report "$suggestedFilename" prepared and copied to clipboard.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        icon: const Icon(LucideIcons.download, size: 15),
                        label: const Text('Save File'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedRange = ref.watch(reportsDateRangeProvider);
    final reportsAsync = ref.watch(reportsListProvider);
    final semantic = context.semanticColors;
    final padding = Responsive.pagePadding(context);

    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Reports & Exports',
                subtitle:
                    'Generate summary, sentiment, and ML/topic reports computed from your uploaded dataset.',
                trailing: reportsAsync.maybeWhen(
                  data: (reports) => reports.isEmpty
                      ? null
                      : Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _exportCsv,
                              icon: const Icon(LucideIcons.download, size: 15),
                              label: const Text('Export CSV'),
                            ),
                            FilledButton.icon(
                              onPressed: () =>
                                  _downloadReport(reports.first, selectedRange),
                              icon: const Icon(LucideIcons.fileText, size: 15),
                              label: const Text('Download Report'),
                            ),
                          ],
                        ),
                  orElse: () => null,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              reportsAsync.when(
                loading: () => const LoadingStateView(
                  label: 'Generating reports from backend data...',
                ),
                error: (err, _) => ErrorStateView(
                  message: err.toString(),
                  onRetry: () => ref.invalidate(reportsListProvider),
                ),
                data: (reports) {
                  if (reports.isEmpty) {
                    return NoDatasetStateView(
                      sectionName: 'Reports & Exports',
                      onUploadPressed: () => context.go(AppRoutes.upload),
                    );
                  }

                  final visibleReports = _selectedCategory == null
                      ? reports
                      : reports
                          .where((r) => r.category == _selectedCategory)
                          .toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SaasCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: 210,
                              child: DropdownButtonFormField<DateRangePreset>(
                                initialValue: selectedRange,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Report Date Range',
                                ),
                                items: [
                                  for (final preset in DateRangePreset.values)
                                    DropdownMenuItem(
                                      value: preset,
                                      child: Text(preset.label),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    ref
                                        .read(reportsDateRangeProvider.notifier)
                                        .select(value);
                                  }
                                },
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('All Reports'),
                              selected: _selectedCategory == null,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = null),
                            ),
                            for (final category in ReportCategory.values)
                              ChoiceChip(
                                label: Text(category.label),
                                selected: _selectedCategory == category,
                                onSelected: (_) => setState(
                                  () => _selectedCategory = category,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      for (final report in visibleReports) ...[
                        SaasCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final isCompact = constraints.maxWidth < 680;
                                  final reportHeader = Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: semantic.primarySoft,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: const Icon(
                                          LucideIcons.fileText,
                                          size: 19,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              report.title,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge,
                                            ),
                                            Text(
                                              '${report.category.label} · ${report.generatedAtLabel}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );

                                  final reportActions = Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _exportCsv,
                                        icon: const Icon(
                                          LucideIcons.download,
                                          size: 14,
                                        ),
                                        label: const Text('Export CSV'),
                                      ),
                                      FilledButton.icon(
                                        onPressed: () => _downloadReport(
                                          report,
                                          selectedRange,
                                        ),
                                        icon: const Icon(
                                          LucideIcons.fileText,
                                          size: 14,
                                        ),
                                        label: const Text('Download Report'),
                                      ),
                                    ],
                                  );

                                  if (isCompact) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        reportHeader,
                                        const SizedBox(height: 12),
                                        reportActions,
                                      ],
                                    );
                                  }

                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(child: reportHeader),
                                      const SizedBox(width: 12),
                                      reportActions,
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                report.description,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                children: [
                                  for (final metric in report.metrics)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: semantic.surfaceMuted,
                                        borderRadius:
                                            BorderRadius.circular(10),
                                        border:
                                            Border.all(color: semantic.border),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            metric.label,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            metric.value,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              const Divider(),
                              const SizedBox(height: AppSpacing.sm),
                              for (final bullet in report.highlights)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 5),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.only(top: 6),
                                        child: Icon(
                                          Icons.circle,
                                          size: 6,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          bullet,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
