import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/models/feedback_item.dart';
import '../../../data/models/workspace_models.dart';
import '../../../providers/dashboard_providers.dart';
import '../../../providers/dataset_providers.dart';
import '../../../providers/feedback_providers.dart';
import '../../../providers/workspace_providers.dart';
import '../../../shared/widgets/feedback_detail_dialog.dart';
import '../../../shared/widgets/saas_card.dart';
import '../widgets/feedback_preview_table.dart';
import '../widgets/processing_summary_section.dart';
import '../widgets/upload_drop_zone.dart';

class UploadDatasetScreen extends ConsumerStatefulWidget {
  const UploadDatasetScreen({super.key});

  @override
  ConsumerState<UploadDatasetScreen> createState() =>
      UploadDatasetScreenState();
}

class UploadDatasetScreenState extends ConsumerState<UploadDatasetScreen> {
  String _mode = 'replace';
  String? _validationError;
  bool _isHandlingFile = false;

  static bool isSupportedDatasetFile(String filename) {
    final lower = filename.trim().toLowerCase();
    return lower.endsWith('.csv') ||
        lower.endsWith('.json') ||
        lower.endsWith('.xlsx');
  }

  Future<void> _browseFiles() async {
    if (_isHandlingFile) return;
    const typeGroup = XTypeGroup(
      label: 'CSV, JSON, and Excel datasets',
      extensions: ['csv', 'json', 'xlsx'],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    await handleSelectedFileBytes(filename: file.name, bytes: bytes);
  }

  /// Validates extension and payload, offers 1-click schema/domain preview confirmation, and triggers ingestion.
  Future<void> handleSelectedFileBytes({
    required String filename,
    required Uint8List bytes,
  }) async {
    if (_isHandlingFile) return;
    if (!isSupportedDatasetFile(filename)) {
      setState(() {
        _validationError =
            'Unsupported file format for "$filename". Please upload a .csv, .json, or .xlsx file.';
      });
      return;
    }
    if (bytes.isEmpty) {
      setState(() {
        _validationError =
            'The selected file "$filename" is empty. Please choose a valid dataset file.';
      });
      return;
    }

    _isHandlingFile = true;
    try {
      setState(() => _validationError = null);
      ref.read(datasetProvider.notifier).clearError();

      final preview = await ref
          .read(datasetProvider.notifier)
          .previewFileBytes(filename: filename, bytes: bytes);
      if (!mounted) return;

      dynamic result;
      if (preview != null && preview.draftId.isNotEmpty) {
        final confirmData = await _showPreviewConfirmDialog(preview);
        if (!mounted || confirmData == null) return;
        result = await ref.read(datasetProvider.notifier).confirmDraft(
              draftId: preview.draftId,
              filename: filename,
              mode: _mode,
              mappingOverrides:
                  confirmData['mapping_overrides'] as Map<String, dynamic>?,
              confirmedDomain: confirmData['confirmed_domain'] as String?,
              confirmedSubdomain:
                  confirmData['confirmed_subdomain'] as String?,
            );
      } else {
        result = await ref.read(datasetProvider.notifier).uploadBytes(
              filename: filename,
              bytes: bytes,
              mode: _mode,
            );
      }
      if (!mounted || result == null) return;

      ref.invalidate(workspacesProvider);
      ref.invalidate(workspaceDatasetsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Processed ${result.dataset.rowCount} records from ${result.dataset.filename} (${result.dataset.detectedDomain}).',
          ),
        ),
      );
      context.go(AppRoutes.dashboard);
    } finally {
      _isHandlingFile = false;
    }
  }

  Future<Map<String, dynamic>?> _showPreviewConfirmDialog(
    DatasetPreviewResult preview,
  ) {
    final domainCtrl = TextEditingController(text: preview.detectedDomain);
    final subdomainCtrl =
        TextEditingController(text: preview.detectedSubdomain);
    String selectedTextCol = preview.detectedColumns['text'] ?? '';
    bool mergeSplit = preview.combineSplitFields;

    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final hasDates =
              preview.capabilities['has_valid_dates'] as bool? ?? false;
          final ratingScale = preview.ratingScale['label'] as String?;
          final extraCols = (preview.capabilities['extra_metadata_columns']
                  as List<dynamic>? ??
              const []);
          return AlertDialog(
            title: Text('Confirm Dataset Schema & Domain (${preview.fileFormat})'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${preview.filename} · ${preview.rowCount} rows detected · Confidence: ${preview.confidenceLevel} (${(preview.domainConfidence * 100).round()}%)',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: domainCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Business Domain',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: subdomainCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Specific Subdomain / Category',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: preview.columns.contains(selectedTextCol)
                          ? selectedTextCol
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Primary Feedback Text Column',
                      ),
                      items: preview.columns
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setDialogState(() => selectedTextCol = v);
                        }
                      },
                    ),
                    if (preview.textColumns.length > 1)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: mergeSplit,
                        onChanged: (v) =>
                            setDialogState(() => mergeSplit = v ?? true),
                        title: Text(
                          'Combine split feedback fields (${preview.textColumns.join(' + ')})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Chip(
                          label: Text(
                            hasDates
                                ? 'Dates: Valid'
                                : 'Dates: Missing (trends disabled)',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                        Chip(
                          label: Text(
                            ratingScale != null
                                ? 'Ratings: Preserved ($ratingScale)'
                                : 'Ratings: Not found',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                        if (extraCols.isNotEmpty)
                          Chip(
                            label: Text(
                              'Metadata JSON: ${extraCols.join(', ')}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final overrides = <String, dynamic>{};
                  if (selectedTextCol.isNotEmpty) {
                    overrides['text_columns'] = mergeSplit &&
                            preview.textColumns.contains(selectedTextCol)
                        ? preview.textColumns
                        : [selectedTextCol];
                  }
                  Navigator.of(ctx).pop({
                    'mapping_overrides': overrides,
                    'confirmed_domain': domainCtrl.text.trim(),
                    'confirmed_subdomain': subdomainCtrl.text.trim(),
                  });
                },
                child: const Text('Confirm & Run Analysis'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _dismissError() {
    setState(() => _validationError = null);
    ref.read(datasetProvider.notifier).clearError();
  }

  @override
  Widget build(BuildContext context) {
    final dsState =
        ref.watch(datasetProvider).value ?? const DatasetState.initial();
    final overviewAsync = dsState.hasDataset
        ? ref.watch(dashboardOverviewProvider)
        : const AsyncValue<DashboardOverview>.data(DashboardOverview.empty());
    final feedbackAsync = dsState.hasDataset
        ? ref.watch(feedbackListProvider)
        : const AsyncValue<List<FeedbackItem>>.data(<FeedbackItem>[]);

    final padding = Responsive.pagePadding(context);
    final activeDataset = dsState.status.dataset;
    final overview = overviewAsync.value;
    final lastResult = dsState.lastResult;

    final positiveCount = (overview != null && overview.hasData)
        ? overview.positiveFeedback
        : (lastResult?.sentimentBreakdown['Positive'] ?? 0);
    final negativeCount = (overview != null && overview.hasData)
        ? overview.negativeFeedback
        : (lastResult?.sentimentBreakdown['Negative'] ?? 0);
    final neutralCount = (overview != null && overview.hasData)
        ? overview.neutralFeedback
        : (lastResult?.sentimentBreakdown['Neutral'] ?? 0);

    final List<FeedbackItem> previewRecords =
        (feedbackAsync.value != null && feedbackAsync.value!.isNotEmpty)
            ? feedbackAsync.value!
            : (overview?.recentFeedback ?? const <FeedbackItem>[]);

    final totalRecords = activeDataset?.rowCount ??
        overview?.totalFeedback ??
        previewRecords.length;

    final errorMessage = _validationError ?? dsState.uploadError;

    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Page Header
              const PageHeader(
                title: 'Customer Feedback Intelligence',
                subtitle:
                    'Upload and analyze customer feedback using NLP and Machine Learning.',
              ),
              const SizedBox(height: AppSpacing.lg),

              // 2. Dataset Upload and Processing Summary
              SaasCard(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    UploadDropZone(
                      mode: _mode,
                      isUploading: dsState.isUploading,
                      activeJob: dsState.activeJob,
                      errorMessage: errorMessage,
                      onModeChanged: (next) => setState(() => _mode = next),
                      onBrowseFiles: _browseFiles,
                      onFileDropped: (name, bytes) =>
                          handleSelectedFileBytes(filename: name, bytes: bytes),
                      onDismissError: _dismissError,
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      child: (dsState.hasDataset &&
                              activeDataset != null &&
                              !dsState.isUploading)
                          ? Padding(
                              padding: const EdgeInsets.only(top: AppSpacing.lg),
                              child: ProcessingSummarySection(
                                dataset: activeDataset,
                                positiveCount: positiveCount,
                                negativeCount: negativeCount,
                                neutralCount: neutralCount,
                                elapsedSeconds: dsState.activeJob?.elapsedSeconds,
                                completionPercent: 100,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),

              // 3. Feedback Preview
              if (dsState.hasDataset) ...[
                const SizedBox(height: AppSpacing.lg),
                FeedbackPreviewTable(
                  records: previewRecords,
                  totalRecords: totalRecords,
                  isLoading:
                      feedbackAsync.isLoading && previewRecords.isEmpty,
                  onViewDetails: (item) =>
                      showFeedbackDetailDialog(context, item),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
