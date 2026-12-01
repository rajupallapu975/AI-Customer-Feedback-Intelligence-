import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/feedback_providers.dart';

Future<void> showCsvUploadDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _CsvUploadDialog(),
  );
}

class _CsvUploadDialog extends ConsumerStatefulWidget {
  const _CsvUploadDialog();

  @override
  ConsumerState<_CsvUploadDialog> createState() => _CsvUploadDialogState();
}

class _CsvUploadDialogState extends ConsumerState<_CsvUploadDialog> {
  final TextEditingController _csvController = TextEditingController();
  String? _selectedFileName;
  String? _errorText;
  bool _isImporting = false;

  @override
  void dispose() {
    _csvController.dispose();
    super.dispose();
  }

  Future<void> _pickCsvFile() async {
    setState(() => _errorText = null);
    try {
      const typeGroup = XTypeGroup(
        label: 'CSV / JSON files',
        extensions: ['csv', 'json', 'txt'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null) return;
      final content = await file.readAsString();
      if (!mounted) return;
      setState(() {
        _selectedFileName = file.name;
        _csvController.text = content;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorText =
            'Could not read file on this device ($err). Paste CSV/JSON rows below.';
      });
    }
  }

  Future<void> _importRows() async {
    final raw = _csvController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _errorText = 'Please choose a CSV/JSON file or paste dataset rows first.';
      });
      return;
    }

    setState(() {
      _isImporting = true;
      _errorText = null;
    });

    try {
      final count =
          await ref.read(feedbackExplorerProvider.notifier).importCsv(raw);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Processed and appended $count feedback records.'),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _errorText = 'Import failed: $err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: semantic.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.upload,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Append Feedback CSV / JSON',
                          style: theme.textTheme.titleLarge,
                        ),
                        Text(
                          'Runs backend NLP cleaning, sentiment scoring, and topic extraction.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: semantic.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: semantic.borderStrong),
                ),
                child: Column(
                  children: [
                    const Icon(
                      LucideIcons.fileText,
                      size: 28,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _selectedFileName ?? 'Choose a .csv or .json dataset file',
                      style: theme.textTheme.titleSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      onPressed: _pickCsvFile,
                      icon: const Icon(LucideIcons.upload, size: 15),
                      label: const Text('Choose File'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Raw Dataset Preview / Paste',
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _csvController,
                maxLines: 6,
                style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  hintText: 'text,source,submitted_at,rating\n...',
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: semantic.negativeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.alertCircle,
                        size: 16,
                        color: semantic.negativeFg,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorText!,
                          style: TextStyle(
                            color: semantic.negativeFg,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
                    onPressed: _isImporting ? null : _importRows,
                    child: Text(
                      _isImporting ? 'Processing...' : 'Process & Append',
                    ),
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
