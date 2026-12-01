import 'feedback_item.dart';

/// Models representing uploaded dataset status and NLP/ML pipeline output.
class DatasetInfo {
  const DatasetInfo({
    required this.id,
    required this.filename,
    required this.fileFormat,
    required this.rowCount,
    required this.mlFeatureDims,
    required this.llmReadyCount,
    required this.detectedColumns,
    required this.uploadedAt,
    this.newlyProcessedCount,
    this.workspaceId = 'ws-default',
    this.isActive = true,
    this.detectedDomain = 'General',
    this.detectedSubdomain = 'Customer Feedback',
    this.domainConfidence = 0.0,
    this.ratingScale = const {},
    this.capabilities = const {},
  });

  final String id;
  final String filename;
  final String fileFormat;
  final int rowCount;
  final int mlFeatureDims;
  final int llmReadyCount;
  final Map<String, String> detectedColumns;
  final DateTime uploadedAt;
  final int? newlyProcessedCount;
  final String workspaceId;
  final bool isActive;
  final String detectedDomain;
  final String detectedSubdomain;
  final double domainConfidence;
  final Map<String, dynamic> ratingScale;
  final Map<String, dynamic> capabilities;

  bool get hasValidDates =>
      capabilities['has_valid_dates'] as bool? ?? true;

  factory DatasetInfo.fromJson(Map<String, dynamic> json) {
    final rawCols = json['detected_columns'] as Map<String, dynamic>? ?? const {};
    return DatasetInfo(
      id: json['id'] as String? ?? '',
      filename: json['filename'] as String? ?? 'dataset.csv',
      fileFormat: json['file_format'] as String? ?? 'CSV',
      rowCount: (json['row_count'] as num?)?.toInt() ?? 0,
      mlFeatureDims: (json['ml_feature_dims'] as num?)?.toInt() ?? 0,
      llmReadyCount: (json['llm_ready_count'] as num?)?.toInt() ?? 0,
      detectedColumns: rawCols.map((k, v) => MapEntry(k, v.toString())),
      uploadedAt:
          DateTime.tryParse(json['uploaded_at'] as String? ?? '') ??
              DateTime.now(),
      newlyProcessedCount: (json['newly_processed_count'] as num?)?.toInt(),
      workspaceId: json['workspace_id'] as String? ?? 'ws-default',
      isActive: json['is_active'] as bool? ?? true,
      detectedDomain: json['detected_domain'] as String? ?? 'General',
      detectedSubdomain:
          json['detected_subdomain'] as String? ?? 'Customer Feedback',
      domainConfidence: (json['domain_confidence'] as num?)?.toDouble() ?? 0.0,
      ratingScale: json['rating_scale'] as Map<String, dynamic>? ?? const {},
      capabilities: json['capabilities'] as Map<String, dynamic>? ?? const {},
    );
  }
}

class DatasetStatus {
  const DatasetStatus({
    required this.hasDataset,
    required this.totalRecords,
    this.dataset,
  });

  const DatasetStatus.empty()
      : hasDataset = false,
        totalRecords = 0,
        dataset = null;

  final bool hasDataset;
  final int totalRecords;
  final DatasetInfo? dataset;

  factory DatasetStatus.fromJson(Map<String, dynamic> json) {
    final dsJson = json['dataset'] as Map<String, dynamic>?;
    return DatasetStatus(
      hasDataset: json['has_dataset'] as bool? ?? false,
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      dataset: dsJson == null ? null : DatasetInfo.fromJson(dsJson),
    );
  }
}

class ProcessedSampleItem {
  const ProcessedSampleItem({
    required this.id,
    required this.rawText,
    required this.cleanedText,
    required this.mlTokens,
    required this.sentiment,
    required this.sentimentScore,
    required this.category,
    required this.priority,
    required this.keyPhrases,
    this.aspectSentiments = const [],
  });

  final String id;
  final String rawText;
  final String cleanedText;
  final List<String> mlTokens;
  final String sentiment;
  final double sentimentScore;
  final String category;
  final String priority;
  final List<String> keyPhrases;
  final List<AspectSentimentItem> aspectSentiments;

  factory ProcessedSampleItem.fromJson(Map<String, dynamic> json) {
    return ProcessedSampleItem(
      id: json['id'] as String? ?? '',
      rawText: json['raw_text'] as String? ?? '',
      cleanedText: json['cleaned_text'] as String? ?? '',
      mlTokens: (json['ml_tokens'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      sentiment: json['sentiment'] as String? ?? 'Neutral',
      sentimentScore: (json['sentiment_score'] as num?)?.toDouble() ?? 0.5,
      category: json['category'] as String? ?? 'General Feedback',
      priority: json['priority'] as String? ?? 'Medium',
      keyPhrases: (json['key_phrases'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      aspectSentiments: (json['aspect_sentiments'] as List<dynamic>?)
              ?.map(
                (e) => AspectSentimentItem.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );
  }
}

class UploadProcessingResult {
  const UploadProcessingResult({
    required this.dataset,
    required this.sentimentBreakdown,
    required this.categoryBreakdown,
    required this.sampleProcessed,
  });

  final DatasetInfo dataset;
  final Map<String, int> sentimentBreakdown;
  final Map<String, int> categoryBreakdown;
  final List<ProcessedSampleItem> sampleProcessed;

  factory UploadProcessingResult.fromJson(Map<String, dynamic> json) {
    final sentMap = json['sentiment_breakdown'] as Map<String, dynamic>? ?? {};
    final catMap = json['category_breakdown'] as Map<String, dynamic>? ?? {};
    final samples = json['sample_processed'] as List<dynamic>? ?? [];
    return UploadProcessingResult(
      dataset: DatasetInfo.fromJson(
        json['dataset'] as Map<String, dynamic>? ?? const {},
      ),
      sentimentBreakdown: sentMap.map(
        (k, v) => MapEntry(k, (v as num).toInt()),
      ),
      categoryBreakdown: catMap.map(
        (k, v) => MapEntry(k, (v as num).toInt()),
      ),
      sampleProcessed: samples
          .map((e) => ProcessedSampleItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class IngestionJobStatus {
  const IngestionJobStatus({
    required this.jobId,
    required this.filename,
    required this.status,
    required this.stageIndex,
    required this.stageName,
    required this.stageDetail,
    required this.progress,
    required this.processedRows,
    required this.totalRows,
    required this.liveSentiment,
    required this.elapsedSeconds,
    this.result,
    this.error,
  });

  final String jobId;
  final String filename;
  final String status; // queued | processing | completed | failed
  final int stageIndex; // 0..4
  final String stageName;
  final String stageDetail;
  final double progress;
  final int processedRows;
  final int totalRows;
  final Map<String, int> liveSentiment;
  final double elapsedSeconds;
  final UploadProcessingResult? result;
  final String? error;

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  factory IngestionJobStatus.fromJson(Map<String, dynamic> json) {
    final sentMap = json['live_sentiment'] as Map<String, dynamic>? ?? const {};
    final resultJson = json['result'] as Map<String, dynamic>?;
    return IngestionJobStatus(
      jobId: json['job_id'] as String? ?? '',
      filename: json['filename'] as String? ?? '',
      status: json['status'] as String? ?? 'queued',
      stageIndex: (json['stage_index'] as num?)?.toInt() ?? 0,
      stageName: json['stage_name'] as String? ?? 'Queued',
      stageDetail: json['stage_detail'] as String? ?? '',
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      processedRows: (json['processed_rows'] as num?)?.toInt() ?? 0,
      totalRows: (json['total_rows'] as num?)?.toInt() ?? 0,
      liveSentiment: sentMap.map((k, v) => MapEntry(k, (v as num).toInt())),
      elapsedSeconds: (json['elapsed_seconds'] as num?)?.toDouble() ?? 0.0,
      result: resultJson == null
          ? null
          : UploadProcessingResult.fromJson(resultJson),
      error: json['error'] as String?,
    );
  }
}
