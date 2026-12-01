/// Models for multi-seller workspaces, business knowledge playbook, and ML evaluation/clusters.
class SellerWorkspace {
  const SellerWorkspace({
    required this.id,
    required this.name,
    required this.slug,
    required this.defaultDomain,
    required this.defaultSubdomain,
    this.datasetCount = 0,
    this.totalRecords = 0,
    this.activeDatasetId,
    this.activeDatasetName,
    this.hasKnowledge = false,
  });

  final String id;
  final String name;
  final String slug;
  final String defaultDomain;
  final String defaultSubdomain;
  final int datasetCount;
  final int totalRecords;
  final String? activeDatasetId;
  final String? activeDatasetName;
  final bool hasKnowledge;

  factory SellerWorkspace.fromJson(Map<String, dynamic> json) {
    return SellerWorkspace(
      id: json['id'] as String? ?? 'ws-default',
      name: json['name'] as String? ?? 'Default Workspace',
      slug: json['slug'] as String? ?? 'default-workspace',
      defaultDomain: json['default_domain'] as String? ?? 'General',
      defaultSubdomain:
          json['default_subdomain'] as String? ?? 'Customer Feedback',
      datasetCount: (json['dataset_count'] as num?)?.toInt() ?? 0,
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      activeDatasetId: json['active_dataset_id'] as String?,
      activeDatasetName: json['active_dataset_name'] as String?,
      hasKnowledge: json['has_knowledge'] as bool? ?? false,
    );
  }
}

class LearnedKnowledgeRule {
  const LearnedKnowledgeRule({
    required this.id,
    required this.kind,
    required this.text,
    this.addedAt = '',
  });

  final String id;
  final String kind;
  final String text;
  final String addedAt;

  factory LearnedKnowledgeRule.fromJson(Map<String, dynamic> json) {
    return LearnedKnowledgeRule(
      id: json['id'] as String? ?? '',
      kind: json['kind'] as String? ?? 'constraints',
      text: json['text'] as String? ?? '',
      addedAt: json['added_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'text': text,
        'added_at': addedAt,
      };
}

class WorkspaceKnowledgePlaybook {
  const WorkspaceKnowledgePlaybook({
    required this.workspaceId,
    this.goals = const [],
    this.policies = const [],
    this.constraints = const [],
    this.focusTopics = const [],
    this.excludedTopics = const [],
    this.guidelines = '',
    this.learnedRules = const [],
  });

  final String workspaceId;
  final List<String> goals;
  final List<String> policies;
  final List<String> constraints;
  final List<String> focusTopics;
  final List<String> excludedTopics;
  final String guidelines;
  final List<LearnedKnowledgeRule> learnedRules;

  factory WorkspaceKnowledgePlaybook.fromJson(Map<String, dynamic> json) {
    return WorkspaceKnowledgePlaybook(
      workspaceId: json['workspace_id'] as String? ?? 'ws-default',
      goals: (json['goals'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      policies: (json['policies'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      constraints: (json['constraints'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      focusTopics: (json['focus_topics'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      excludedTopics: (json['excluded_topics'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      guidelines: json['guidelines'] as String? ?? '',
      learnedRules: (json['learned_rules'] as List<dynamic>? ?? const [])
          .map((e) => LearnedKnowledgeRule.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'goals': goals,
        'policies': policies,
        'constraints': constraints,
        'focus_topics': focusTopics,
        'excluded_topics': excludedTopics,
        'guidelines': guidelines,
        'learned_rules': learnedRules.map((e) => e.toJson()).toList(),
      };
}

class DatasetPreviewResult {
  const DatasetPreviewResult({
    required this.draftId,
    required this.workspaceId,
    required this.filename,
    required this.fileFormat,
    required this.rowCount,
    required this.columns,
    required this.detectedColumns,
    required this.textColumns,
    required this.combineSplitFields,
    required this.ratingScale,
    required this.capabilities,
    required this.detectedDomain,
    required this.detectedSubdomain,
    required this.domainConfidence,
    required this.confidenceLevel,
    required this.domainCandidates,
    required this.sampleRows,
  });

  final String draftId;
  final String workspaceId;
  final String filename;
  final String fileFormat;
  final int rowCount;
  final List<String> columns;
  final Map<String, String> detectedColumns;
  final List<String> textColumns;
  final bool combineSplitFields;
  final Map<String, dynamic> ratingScale;
  final Map<String, dynamic> capabilities;
  final String detectedDomain;
  final String detectedSubdomain;
  final double domainConfidence;
  final String confidenceLevel;
  final List<Map<String, dynamic>> domainCandidates;
  final List<Map<String, dynamic>> sampleRows;

  factory DatasetPreviewResult.fromJson(Map<String, dynamic> json) {
    final domain = json['domain_detection'] as Map<String, dynamic>? ?? const {};
    final detCols =
        json['detected_columns'] as Map<String, dynamic>? ?? const {};
    return DatasetPreviewResult(
      draftId: json['draft_id'] as String? ?? '',
      workspaceId: json['workspace_id'] as String? ?? 'ws-default',
      filename: json['filename'] as String? ?? 'dataset',
      fileFormat: json['file_format'] as String? ?? 'CSV',
      rowCount: (json['row_count'] as num?)?.toInt() ?? 0,
      columns: (json['columns'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      detectedColumns: detCols.map((k, v) => MapEntry(k, v.toString())),
      textColumns: (json['text_columns'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      combineSplitFields: json['combine_split_fields'] as bool? ?? false,
      ratingScale: json['rating_scale'] as Map<String, dynamic>? ?? const {},
      capabilities: json['capabilities'] as Map<String, dynamic>? ?? const {},
      detectedDomain: domain['detected_domain'] as String? ?? 'General',
      detectedSubdomain:
          domain['detected_subdomain'] as String? ?? 'Customer Feedback',
      domainConfidence: (domain['confidence'] as num?)?.toDouble() ?? 0.0,
      confidenceLevel: domain['confidence_level'] as String? ?? 'Low',
      domainCandidates: (domain['candidates'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      sampleRows: (json['sample_rows'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

class FeedbackClusterItem {
  const FeedbackClusterItem({
    required this.clusterId,
    required this.label,
    required this.count,
    required this.sharePercent,
    required this.negativeCount,
    required this.negativeRate,
    required this.positiveCount,
    required this.neutralCount,
    this.keywords = const [],
    this.topAspects = const [],
    this.sampleQuotes = const [],
  });

  final int clusterId;
  final String label;
  final int count;
  final double sharePercent;
  final int negativeCount;
  final double negativeRate;
  final int positiveCount;
  final int neutralCount;
  final List<String> keywords;
  final List<String> topAspects;
  final List<Map<String, dynamic>> sampleQuotes;

  factory FeedbackClusterItem.fromJson(Map<String, dynamic> json) {
    return FeedbackClusterItem(
      clusterId: (json['cluster_id'] as num?)?.toInt() ?? 0,
      label: json['label'] as String? ?? 'Cluster',
      count: (json['count'] as num?)?.toInt() ?? 0,
      sharePercent: (json['share_percent'] as num?)?.toDouble() ?? 0.0,
      negativeCount: (json['negative_count'] as num?)?.toInt() ?? 0,
      negativeRate: (json['negative_rate'] as num?)?.toDouble() ?? 0.0,
      positiveCount: (json['positive_count'] as num?)?.toInt() ?? 0,
      neutralCount: (json['neutral_count'] as num?)?.toInt() ?? 0,
      keywords: (json['keywords'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      topAspects: (json['top_aspects'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      sampleQuotes: (json['sample_quotes'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

class MlModelVersionItem {
  const MlModelVersionItem({
    required this.versionId,
    required this.workspaceId,
    required this.taskName,
    required this.algorithm,
    required this.encoderType,
    required this.trainingSource,
    required this.evalSource,
    required this.trainCount,
    required this.evalCount,
    required this.metrics,
    required this.isActive,
    required this.createdAt,
  });

  final String versionId;
  final String workspaceId;
  final String taskName;
  final String algorithm;
  final String encoderType;
  final String trainingSource;
  final String evalSource;
  final int trainCount;
  final int evalCount;
  final Map<String, dynamic> metrics;
  final bool isActive;
  final String createdAt;

  factory MlModelVersionItem.fromJson(Map<String, dynamic> json) {
    return MlModelVersionItem(
      versionId: json['version_id'] as String? ?? '',
      workspaceId: json['workspace_id'] as String? ?? 'ws-default',
      taskName: json['task_name'] as String? ?? '',
      algorithm: json['algorithm'] as String? ?? '',
      encoderType: json['encoder_type'] as String? ?? '',
      trainingSource: json['training_source'] as String? ?? '',
      evalSource: json['eval_source'] as String? ?? '',
      trainCount: (json['train_count'] as num?)?.toInt() ?? 0,
      evalCount: (json['eval_count'] as num?)?.toInt() ?? 0,
      metrics: json['metrics'] as Map<String, dynamic>? ?? const {},
      isActive: json['is_active'] as bool? ?? false,
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}
