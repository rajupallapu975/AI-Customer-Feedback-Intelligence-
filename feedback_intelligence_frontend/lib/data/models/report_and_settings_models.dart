enum ReportCategory {
  summary('Feedback Summary'),
  sentiment('Sentiment Analysis'),
  topics('Topic Analysis');

  const ReportCategory(this.label);
  final String label;

  static ReportCategory fromString(String value) {
    for (final c in ReportCategory.values) {
      if (c.label.toLowerCase() == value.trim().toLowerCase()) return c;
    }
    return ReportCategory.summary;
  }
}

class ReportMetric {
  const ReportMetric({required this.label, required this.value});

  final String label;
  final String value;

  factory ReportMetric.fromJson(Map<String, dynamic> json) {
    return ReportMetric(
      label: json['label'] as String? ?? '',
      value: json['value'] as String? ?? '',
    );
  }
}

class ReportSummary {
  const ReportSummary({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.generatedAtLabel,
    required this.recordCount,
    required this.metrics,
    required this.highlights,
  });

  final String id;
  final String title;
  final ReportCategory category;
  final String description;
  final String generatedAtLabel;
  final int recordCount;
  final List<ReportMetric> metrics;
  final List<String> highlights;

  factory ReportSummary.fromJson(Map<String, dynamic> json) {
    final rawMetrics = json['metrics'] as List<dynamic>? ?? const [];
    return ReportSummary(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      category: ReportCategory.fromString(json['category'] as String? ?? ''),
      description: json['description'] as String? ?? '',
      generatedAtLabel: json['generated_at_label'] as String? ?? '',
      recordCount: (json['record_count'] as num?)?.toInt() ?? 0,
      metrics: rawMetrics
          .map((e) => ReportMetric.fromJson(e as Map<String, dynamic>))
          .toList(),
      highlights: (json['highlights'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.description,
    required this.timeLabel,
    required this.isUnread,
    required this.severity,
  });

  final String id;
  final String title;
  final String description;
  final String timeLabel;
  final bool isUnread;
  final String severity;

  AppNotificationItem copyWith({bool? isUnread}) {
    return AppNotificationItem(
      id: id,
      title: title,
      description: description,
      timeLabel: timeLabel,
      isUnread: isUnread ?? this.isUnread,
      severity: severity,
    );
  }

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) {
    return AppNotificationItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      timeLabel: json['time_label'] as String? ?? '',
      isUnread: json['is_unread'] as bool? ?? false,
      severity: json['severity'] as String? ?? 'info',
    );
  }
}

class AppSettingsData {
  const AppSettingsData({
    required this.profileName,
    required this.profileEmail,
    required this.profileRole,
    required this.workspaceName,
    required this.workspaceIndustry,
    required this.timezone,
    required this.apiBaseUrl,
    required this.criticalSpikeAlerts,
    required this.weeklyDigest,
    required this.slackAlerts,
    required this.spikeThresholdPercent,
    required this.isDarkMode,
    required this.compactDensity,
    required this.collapseSidebarByDefault,
    required this.autoDeduplicateCsv,
    required this.retentionDays,
  });

  final String profileName;
  final String profileEmail;
  final String profileRole;
  final String workspaceName;
  final String workspaceIndustry;
  final String timezone;
  final String apiBaseUrl;
  final bool criticalSpikeAlerts;
  final bool weeklyDigest;
  final bool slackAlerts;
  final int spikeThresholdPercent;
  final bool isDarkMode;
  final bool compactDensity;
  final bool collapseSidebarByDefault;
  final bool autoDeduplicateCsv;
  final int retentionDays;

  AppSettingsData copyWith({
    String? profileName,
    String? profileEmail,
    String? profileRole,
    String? workspaceName,
    String? workspaceIndustry,
    String? timezone,
    String? apiBaseUrl,
    bool? criticalSpikeAlerts,
    bool? weeklyDigest,
    bool? slackAlerts,
    int? spikeThresholdPercent,
    bool? isDarkMode,
    bool? compactDensity,
    bool? collapseSidebarByDefault,
    bool? autoDeduplicateCsv,
    int? retentionDays,
  }) {
    return AppSettingsData(
      profileName: profileName ?? this.profileName,
      profileEmail: profileEmail ?? this.profileEmail,
      profileRole: profileRole ?? this.profileRole,
      workspaceName: workspaceName ?? this.workspaceName,
      workspaceIndustry: workspaceIndustry ?? this.workspaceIndustry,
      timezone: timezone ?? this.timezone,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      criticalSpikeAlerts: criticalSpikeAlerts ?? this.criticalSpikeAlerts,
      weeklyDigest: weeklyDigest ?? this.weeklyDigest,
      slackAlerts: slackAlerts ?? this.slackAlerts,
      spikeThresholdPercent:
          spikeThresholdPercent ?? this.spikeThresholdPercent,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      compactDensity: compactDensity ?? this.compactDensity,
      collapseSidebarByDefault:
          collapseSidebarByDefault ?? this.collapseSidebarByDefault,
      autoDeduplicateCsv: autoDeduplicateCsv ?? this.autoDeduplicateCsv,
      retentionDays: retentionDays ?? this.retentionDays,
    );
  }
}
