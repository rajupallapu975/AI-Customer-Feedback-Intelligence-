import 'feedback_enums.dart';

/// Represents a discovered customer feedback topic/category cluster from the backend.
class TopicCategory {
  const TopicCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.feedbackCount,
    required this.percentageOfTotal,
    required this.positivePercent,
    required this.negativePercent,
    required this.neutralPercent,
    required this.priority,
    required this.trendChangePercent,
    required this.keyPhrases,
    required this.weeklyVolume,
  });

  final String id;
  final String name;
  final String description;
  final int feedbackCount;
  final double percentageOfTotal;
  final double positivePercent;
  final double negativePercent;
  final double neutralPercent;
  final FeedbackPriority priority;
  final double trendChangePercent;
  final List<String> keyPhrases;
  final List<int> weeklyVolume;

  factory TopicCategory.fromJson(Map<String, dynamic> json) {
    return TopicCategory(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'General Feedback',
      description: json['description'] as String? ?? '',
      feedbackCount: (json['feedback_count'] as num?)?.toInt() ?? 0,
      percentageOfTotal: (json['percentage_of_total'] as num?)?.toDouble() ?? 0,
      positivePercent: (json['positive_percent'] as num?)?.toDouble() ?? 0,
      negativePercent: (json['negative_percent'] as num?)?.toDouble() ?? 0,
      neutralPercent: (json['neutral_percent'] as num?)?.toDouble() ?? 0,
      priority: FeedbackPriority.fromString(json['priority'] as String? ?? ''),
      trendChangePercent:
          (json['trend_change_percent'] as num?)?.toDouble() ?? 0,
      keyPhrases: (json['key_phrases'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      weeklyVolume: (json['weekly_volume'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
    );
  }
}
