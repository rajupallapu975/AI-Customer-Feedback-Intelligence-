import 'dart:typed_data';

import '../../core/constants/api_config.dart';
import '../models/dataset_models.dart';
import '../models/workspace_models.dart';
import 'api_client.dart';

typedef JobProgressCallback = void Function(IngestionJobStatus status);

abstract interface class DatasetRepository {
  Future<DatasetStatus> getStatus();

  Future<DatasetPreviewResult?> previewFileBytes({
    required String filename,
    required Uint8List bytes,
  });

  Future<UploadProcessingResult> confirmDraftUpload({
    required String draftId,
    String mode = 'replace',
    Map<String, dynamic>? mappingOverrides,
    String? confirmedDomain,
    String? confirmedSubdomain,
    JobProgressCallback? onProgress,
  });

  Future<UploadProcessingResult> uploadFileBytes({
    required String filename,
    required Uint8List bytes,
    String mode = 'replace',
    JobProgressCallback? onProgress,
  });

  Future<UploadProcessingResult> uploadRawText({
    required String filename,
    required String content,
    String mode = 'replace',
    JobProgressCallback? onProgress,
  });

  Future<void> clearDataset();

  Future<String> downloadProcessedCsv();

  Future<String> downloadLlmJsonl();
}

class ApiDatasetRepository implements DatasetRepository {
  const ApiDatasetRepository(this._client);

  final ApiClient _client;

  @override
  Future<DatasetStatus> getStatus() async {
    final json = await _client.getJson(ApiConfig.datasetStatusEndpoint);
    return DatasetStatus.fromJson(json);
  }

  @override
  Future<DatasetPreviewResult?> previewFileBytes({
    required String filename,
    required Uint8List bytes,
  }) async {
    final json = await _client.uploadMultipartFile(
      ApiConfig.datasetPreviewEndpoint,
      filename: filename,
      bytes: bytes,
    );
    final draftId = json['draft_id'] as String? ?? '';
    if (draftId.isEmpty) return null;
    return DatasetPreviewResult.fromJson(json);
  }

  @override
  Future<UploadProcessingResult> confirmDraftUpload({
    required String draftId,
    String mode = 'replace',
    Map<String, dynamic>? mappingOverrides,
    String? confirmedDomain,
    String? confirmedSubdomain,
    JobProgressCallback? onProgress,
  }) async {
    final json = await _client.postJson(
      ApiConfig.datasetConfirmEndpoint,
      body: {
        'draft_id': draftId,
        'mode': mode,
        'mapping_overrides': ?mappingOverrides,
        'confirmed_domain': ?confirmedDomain,
        'confirmed_subdomain': ?confirmedSubdomain,
        'domain_confirmed': true,
      },
    );
    return _resolveUploadResponse(json, onProgress: onProgress);
  }

  @override
  Future<UploadProcessingResult> uploadFileBytes({
    required String filename,
    required Uint8List bytes,
    String mode = 'replace',
    JobProgressCallback? onProgress,
  }) async {
    final json = await _client.uploadMultipartFile(
      ApiConfig.datasetUploadEndpoint,
      filename: filename,
      bytes: bytes,
      mode: mode,
    );
    return _resolveUploadResponse(json, onProgress: onProgress);
  }

  @override
  Future<UploadProcessingResult> uploadRawText({
    required String filename,
    required String content,
    String mode = 'replace',
    JobProgressCallback? onProgress,
  }) async {
    final json = await _client.postJson(
      ApiConfig.datasetUploadTextEndpoint,
      body: {
        'filename': filename,
        'content': content,
        'mode': mode,
      },
    );
    return _resolveUploadResponse(json, onProgress: onProgress);
  }

  Future<UploadProcessingResult> _resolveUploadResponse(
    Map<String, dynamic> initialJson, {
    JobProgressCallback? onProgress,
  }) async {
    // Support both async job_id polling and immediate synchronous responses.
    if (initialJson.containsKey('dataset') && !initialJson.containsKey('job_id')) {
      return UploadProcessingResult.fromJson(initialJson);
    }

    var job = IngestionJobStatus.fromJson(initialJson);
    onProgress?.call(job);

    var pollCount = 0;
    while (!job.isCompleted && !job.isFailed) {
      final delayMs = pollCount < 15 ? 220 : 750;
      await Future<void>.delayed(Duration(milliseconds: delayMs));
      pollCount += 1;
      final jobJson = await _client.getJson(
        '${ApiConfig.datasetJobsEndpoint}/${job.jobId}',
      );
      job = IngestionJobStatus.fromJson(jobJson);
      onProgress?.call(job);
    }

    if (job.isFailed) {
      throw ApiException(job.error ?? 'Dataset processing failed.');
    }
    if (job.result == null) {
      throw const ApiException('Backend finished without a dataset summary.');
    }
    return job.result!;
  }

  @override
  Future<void> clearDataset() async {
    await _client.deleteJson(ApiConfig.datasetClearEndpoint);
  }

  @override
  Future<String> downloadProcessedCsv() {
    return _client.getText(ApiConfig.datasetExportCsvEndpoint);
  }

  @override
  Future<String> downloadLlmJsonl() {
    return _client.getText(ApiConfig.datasetExportLlmJsonlEndpoint);
  }
}
