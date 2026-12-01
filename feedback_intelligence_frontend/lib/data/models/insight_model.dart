enum InsightSectionType {
  criticalIssue('Critical Issues'),
  emergingTrend('Emerging Trends'),
  opportunity('Opportunities'),
  recommendation('AI Recommendations');

  const InsightSectionType(this.label);
  final String label;

  static InsightSectionType fromString(String value) {
    for (final t in InsightSectionType.values) {
      if (t.label.toLowerCase() == value.trim().toLowerCase()) return t;
    }
    return InsightSectionType.recommendation;
  }
}

class AiInsightItem {
  const AiInsightItem({
    required this.id,
    required this.section,
    required this.title,
    required this.summary,
    required this.impactLabel,
    required this.affectedCount,
    required this.confidencePercent,
    required this.relatedCategory,
    this.isAcknowledged = false,
    this.supportingEvidence = const [],
  });

  final String id;
  final InsightSectionType section;
  final String title;
  final String summary;
  final String impactLabel;
  final int affectedCount;
  final double confidencePercent;
  final String relatedCategory;
  final bool isAcknowledged;
  final List<String> supportingEvidence;

  AiInsightItem copyWith({bool? isAcknowledged}) {
    return AiInsightItem(
      id: id,
      section: section,
      title: title,
      summary: summary,
      impactLabel: impactLabel,
      affectedCount: affectedCount,
      confidencePercent: confidencePercent,
      relatedCategory: relatedCategory,
      isAcknowledged: isAcknowledged ?? this.isAcknowledged,
      supportingEvidence: supportingEvidence,
    );
  }

  factory AiInsightItem.fromJson(Map<String, dynamic> json) {
    return AiInsightItem(
      id: json['id'] as String? ?? '',
      section: InsightSectionType.fromString(json['section'] as String? ?? ''),
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      impactLabel: json['impact_label'] as String? ?? '',
      affectedCount: (json['affected_count'] as num?)?.toInt() ?? 0,
      confidencePercent:
          (json['confidence_percent'] as num?)?.toDouble() ?? 85,
      relatedCategory: json['related_category'] as String? ?? '',
      isAcknowledged: json['is_acknowledged'] as bool? ?? false,
      supportingEvidence: (json['supporting_evidence'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class AiExecutiveSummary {
  const AiExecutiveSummary({
    required this.headline,
    required this.narrative,
    required this.analyzedCount,
    required this.generatedAtLabel,
    required this.keyHighlights,
  });

  final String headline;
  final String narrative;
  final int analyzedCount;
  final String generatedAtLabel;
  final List<String> keyHighlights;

  factory AiExecutiveSummary.fromJson(Map<String, dynamic> json) {
    return AiExecutiveSummary(
      headline: json['headline'] as String? ?? '',
      narrative: json['narrative'] as String? ?? '',
      analyzedCount: (json['analyzed_count'] as num?)?.toInt() ?? 0,
      generatedAtLabel: json['generated_at_label'] as String? ?? '',
      keyHighlights: (json['key_highlights'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class InsightsBundle {
  const InsightsBundle({
    required this.hasData,
    this.summary,
    this.insights = const [],
  });

  const InsightsBundle.empty()
      : hasData = false,
        summary = null,
        insights = const [];

  final bool hasData;
  final AiExecutiveSummary? summary;
  final List<AiInsightItem> insights;

  factory InsightsBundle.fromJson(Map<String, dynamic> json) {
    final summaryJson = json['summary'] as Map<String, dynamic>?;
    final rawInsights = json['insights'] as List<dynamic>? ?? const [];
    return InsightsBundle(
      hasData: json['has_data'] as bool? ?? false,
      summary: summaryJson == null
          ? null
          : AiExecutiveSummary.fromJson(summaryJson),
      insights: rawInsights
          .map((e) => AiInsightItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
