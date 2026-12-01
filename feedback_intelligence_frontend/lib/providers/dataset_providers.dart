import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/dataset_models.dart';
import '../data/models/workspace_models.dart';
import 'chat_providers.dart';
import 'dashboard_providers.dart';
import 'feedback_providers.dart';
import 'reports_providers.dart';
import 'repository_providers.dart';
import 'theme_and_shell_providers.dart';
import 'workspace_providers.dart';

class DatasetState {
  const DatasetState({
    required this.status,
    this.lastResult,
    this.activeJob,
    this.isUploading = false,
    this.uploadError,
    this.backendReachable = true,
  });

  const DatasetState.initial()
      : status = const DatasetStatus.empty(),
        lastResult = null,
        activeJob = null,
        isUploading = false,
        uploadError = null,
        backendReachable = true;

  final DatasetStatus status;
  final UploadProcessingResult? lastResult;
  final IngestionJobStatus? activeJob;
  final bool isUploading;
  final String? uploadError;
  final bool backendReachable;

  bool get hasDataset => status.hasDataset;

  DatasetState copyWith({
    DatasetStatus? status,
    UploadProcessingResult? lastResult,
    bool clearLastResult = false,
    IngestionJobStatus? activeJob,
    bool clearActiveJob = false,
    bool? isUploading,
    String? uploadError,
    bool clearError = false,
    bool? backendReachable,
  }) {
    return DatasetState(
      status: status ?? this.status,
      lastResult: clearLastResult ? null : (lastResult ?? this.lastResult),
      activeJob: clearActiveJob ? null : (activeJob ?? this.activeJob),
      isUploading: isUploading ?? this.isUploading,
      uploadError: clearError ? null : (uploadError ?? this.uploadError),
      backendReachable: backendReachable ?? this.backendReachable,
    );
  }
}

class DatasetNotifier extends AsyncNotifier<DatasetState> {
  @override
  Future<DatasetState> build() async {
    try {
      final status = await ref.read(datasetRepositoryProvider).getStatus();
      return DatasetState(status: status, backendReachable: true);
    } catch (_) {
      return const DatasetState(
        status: DatasetStatus.empty(),
        backendReachable: false,
      );
    }
  }

  void clearError() {
    final current = state.value;
    if (current == null || current.uploadError == null) return;
    state = AsyncValue.data(current.copyWith(clearError: true));
  }

  Future<void> refreshStatus() async {
    state = AsyncValue.data(await build());
  }

  Future<DatasetPreviewResult?> previewFileBytes({
    required String filename,
    required Uint8List bytes,
  }) async {
    try {
      return await ref.read(datasetRepositoryProvider).previewFileBytes(
            filename: filename,
            bytes: bytes,
          );
    } catch (_) {
      return null;
    }
  }

  Future<UploadProcessingResult?> confirmDraft({
    required String draftId,
    required String filename,
    String mode = 'replace',
    Map<String, dynamic>? mappingOverrides,
    String? confirmedDomain,
    String? confirmedSubdomain,
  }) async {
    final current = state.value ?? const DatasetState.initial();
    state = AsyncValue.data(
      current.copyWith(
        isUploading: true,
        clearError: true,
        activeJob: IngestionJobStatus(
          jobId: 'pending',
          filename: filename,
          status: 'queued',
          stageIndex: 1,
          stageName: 'Analyzing Confirmed Dataset',
          stageDetail: 'Running NLP & ML pipeline on confirmed mapping...',
          progress: 0.05,
          processedRows: 0,
          totalRows: 0,
          liveSentiment: const {'Positive': 0, 'Negative': 0, 'Neutral': 0},
          elapsedSeconds: 0.0,
        ),
      ),
    );
    try {
      final result = await ref.read(datasetRepositoryProvider).confirmDraftUpload(
            draftId: draftId,
            mode: mode,
            mappingOverrides: mappingOverrides,
            confirmedDomain: confirmedDomain,
            confirmedSubdomain: confirmedSubdomain,
            onProgress: (job) {
              final cur = state.value ?? current;
              state = AsyncValue.data(
                cur.copyWith(
                  isUploading: !job.isCompleted && !job.isFailed,
                  activeJob: job,
                  backendReachable: true,
                ),
              );
            },
          );
      final updatedStatus = DatasetStatus(
        hasDataset: result.dataset.rowCount > 0,
        totalRecords: result.dataset.rowCount,
        dataset: result.dataset,
      );
      state = AsyncValue.data(
        DatasetState(
          status: updatedStatus,
          lastResult: result,
          activeJob: state.value?.activeJob,
          isUploading: false,
          backendReachable: true,
        ),
      );
      _invalidateWorkspaceData();
      return result;
    } catch (err) {
      state = AsyncValue.data(
        (state.value ?? current).copyWith(
          isUploading: false,
          clearActiveJob: true,
          uploadError: err.toString(),
        ),
      );
      return null;
    }
  }

  Future<UploadProcessingResult?> uploadBytes({
    required String filename,
    required Uint8List bytes,
    String mode = 'replace',
  }) async {
    final current = state.value ?? const DatasetState.initial();
    state = AsyncValue.data(
      current.copyWith(
        isUploading: true,
        clearError: true,
        activeJob: IngestionJobStatus(
          jobId: 'pending',
          filename: filename,
          status: 'queued',
          stageIndex: 1,
          stageName: 'Uploading Dataset',
          stageDetail: 'Sending $filename to backend NLP worker...',
          progress: 0.03,
          processedRows: 0,
          totalRows: 0,
          liveSentiment: const {'Positive': 0, 'Negative': 0, 'Neutral': 0},
          elapsedSeconds: 0.0,
        ),
      ),
    );

    try {
      final result = await ref.read(datasetRepositoryProvider).uploadFileBytes(
            filename: filename,
            bytes: bytes,
            mode: mode,
            onProgress: (job) {
              final cur = state.value ?? current;
              state = AsyncValue.data(
                cur.copyWith(
                  isUploading: !job.isCompleted && !job.isFailed,
                  activeJob: job,
                  backendReachable: true,
                ),
              );
            },
          );
      final updatedStatus = DatasetStatus(
        hasDataset: result.dataset.rowCount > 0,
        totalRecords: result.dataset.rowCount,
        dataset: result.dataset,
      );
      state = AsyncValue.data(
        DatasetState(
          status: updatedStatus,
          lastResult: result,
          activeJob: state.value?.activeJob,
          isUploading: false,
          backendReachable: true,
        ),
      );
      _invalidateWorkspaceData();
      return result;
    } catch (err) {
      state = AsyncValue.data(
        (state.value ?? current).copyWith(
          isUploading: false,
          clearActiveJob: true,
          uploadError: err.toString(),
        ),
      );
      return null;
    }
  }

  Future<UploadProcessingResult?> uploadRawText({
    required String filename,
    required String content,
    String mode = 'replace',
  }) async {
    final current = state.value ?? const DatasetState.initial();
    state = AsyncValue.data(
      current.copyWith(
        isUploading: true,
        clearError: true,
        activeJob: IngestionJobStatus(
          jobId: 'pending',
          filename: filename,
          status: 'queued',
          stageIndex: 1,
          stageName: 'Uploading Dataset',
          stageDetail: 'Sending $filename to backend NLP worker...',
          progress: 0.03,
          processedRows: 0,
          totalRows: 0,
          liveSentiment: const {'Positive': 0, 'Negative': 0, 'Neutral': 0},
          elapsedSeconds: 0.0,
        ),
      ),
    );

    try {
      final result = await ref.read(datasetRepositoryProvider).uploadRawText(
            filename: filename,
            content: content,
            mode: mode,
            onProgress: (job) {
              final cur = state.value ?? current;
              state = AsyncValue.data(
                cur.copyWith(
                  isUploading: !job.isCompleted && !job.isFailed,
                  activeJob: job,
                  backendReachable: true,
                ),
              );
            },
          );
      final updatedStatus = DatasetStatus(
        hasDataset: result.dataset.rowCount > 0,
        totalRecords: result.dataset.rowCount,
        dataset: result.dataset,
      );
      state = AsyncValue.data(
        DatasetState(
          status: updatedStatus,
          lastResult: result,
          activeJob: state.value?.activeJob,
          isUploading: false,
          backendReachable: true,
        ),
      );
      _invalidateWorkspaceData();
      return result;
    } catch (err) {
      state = AsyncValue.data(
        (state.value ?? current).copyWith(
          isUploading: false,
          clearActiveJob: true,
          uploadError: err.toString(),
        ),
      );
      return null;
    }
  }

  Future<void> clearDataset() async {
    await ref.read(datasetRepositoryProvider).clearDataset();
    state = const AsyncValue.data(DatasetState.initial());
    _invalidateWorkspaceData();
  }

  void _invalidateWorkspaceData() {
    ref.invalidate(feedbackListProvider);
    ref.invalidate(dashboardOverviewProvider);
    ref.invalidate(aspectAnalyticsProvider);
    ref.invalidate(recommendationsProvider);
    ref.invalidate(reportsListProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(workspaceDatasetsProvider);
    ref.invalidate(mlOverviewProvider);
    ref.invalidate(mlClustersProvider);
    ref.read(feedbackFilterProvider.notifier).clearAll();
    ref.invalidate(assistantChatProvider);
  }
}

final datasetProvider =
    AsyncNotifierProvider<DatasetNotifier, DatasetState>(DatasetNotifier.new);
