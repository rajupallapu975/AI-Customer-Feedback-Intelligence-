import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/dataset_models.dart';
import 'web_drop_handler.dart';

/// Minimal Linear/Vercel-style drag-and-drop dataset upload zone with
/// Replace/Append mode toggle, progress bar, and inline validation errors.
class UploadDropZone extends StatefulWidget {
  const UploadDropZone({
    super.key,
    required this.mode,
    required this.isUploading,
    required this.activeJob,
    required this.errorMessage,
    required this.onModeChanged,
    required this.onBrowseFiles,
    required this.onFileDropped,
    required this.onDismissError,
  });

  final String mode;
  final bool isUploading;
  final IngestionJobStatus? activeJob;
  final String? errorMessage;
  final ValueChanged<String> onModeChanged;
  final VoidCallback onBrowseFiles;
  final void Function(String filename, Uint8List bytes) onFileDropped;
  final VoidCallback onDismissError;

  @override
  State<UploadDropZone> createState() => _UploadDropZoneState();
}

class _UploadDropZoneState extends State<UploadDropZone> {
  final GlobalKey _dropTargetKey = GlobalKey();
  bool _isDraggingOver = false;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final isHighlighted = _isDraggingOver && !widget.isUploading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 520;
            final segmented = SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: WidgetStateProperty.all(
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              segments: const [
                ButtonSegment(
                  value: 'replace',
                  label: Text('Replace Dataset'),
                ),
                ButtonSegment(
                  value: 'append',
                  label: Text('Append Rows'),
                ),
              ],
              selected: {widget.mode},
              onSelectionChanged: widget.isUploading
                  ? null
                  : (selection) => widget.onModeChanged(selection.first),
            );

            return Align(
              alignment: isNarrow ? Alignment.centerLeft : Alignment.centerRight,
              child: segmented,
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        WebDropTarget(
          targetKey: _dropTargetKey,
          enabled: !widget.isUploading,
          onDragStateChanged: (hovered) {
            if (mounted && _isDraggingOver != hovered) {
              setState(() => _isDraggingOver = hovered);
            }
          },
          onFileDropped: widget.onFileDropped,
          child: KeyedSubtree(
            key: _dropTargetKey,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xxl,
              ),
              decoration: BoxDecoration(
                color: isHighlighted
                    ? semantic.primarySoft.withValues(alpha: 0.45)
                    : semantic.surfaceMuted.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(
                  color: isHighlighted
                      ? AppColors.primary
                      : semantic.borderStrong,
                  width: isHighlighted ? 1.5 : 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isHighlighted
                          ? AppColors.primary
                          : semantic.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: widget.isUploading
                        ? const Padding(
                            padding: EdgeInsets.all(13),
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : Icon(
                            LucideIcons.upload,
                            size: 22,
                            color: isHighlighted
                                ? Colors.white
                                : AppColors.primary,
                          ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Upload Customer Feedback Dataset',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Drag and drop your CSV, JSON, or Excel (.xlsx) file here',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: semantic.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: widget.isUploading ? null : widget.onBrowseFiles,
                    icon: const Icon(LucideIcons.folderOpen, size: 16),
                    label: const Text('Browse Files'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Supported formats: CSV, JSON, and Excel (.xlsx)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.textMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (widget.isUploading && widget.activeJob != null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _UploadProgressBar(job: widget.activeJob!),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (widget.errorMessage != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _UploadErrorBanner(
            message: widget.errorMessage!,
            onDismiss: widget.onDismissError,
          ),
        ],
      ],
    );
  }
}

class _UploadProgressBar extends StatelessWidget {
  const _UploadProgressBar({required this.job});

  final IngestionJobStatus job;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    final pct = (job.progress * 100).round().clamp(0, 100);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  job.filename.isNotEmpty
                      ? 'Processing ${job.filename}...'
                      : 'Processing dataset...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantic.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$pct%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: job.progress.clamp(0.03, 1.0),
              minHeight: 7,
              backgroundColor: semantic.surface,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          if (job.totalRows > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${AppFormatters.count(job.processedRows)} of ${AppFormatters.count(job.totalRows)} records',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _UploadErrorBanner extends StatelessWidget {
  const _UploadErrorBanner({
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: semantic.negativeBg,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.negative.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.alertCircle,
            size: 16,
            color: semantic.negativeFg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                color: semantic.negativeFg,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            icon: Icon(LucideIcons.x, size: 15, color: semantic.negativeFg),
          ),
        ],
      ),
    );
  }
}
