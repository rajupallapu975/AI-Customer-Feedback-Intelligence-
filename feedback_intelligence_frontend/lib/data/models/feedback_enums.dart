/// Core domain enums shared across repositories, state, and UI.
enum SentimentType {
  positive('Positive'),
  negative('Negative'),
  neutral('Neutral');

  const SentimentType(this.label);
  final String label;

  static SentimentType fromString(String value) {
    final normalized = value.trim().toLowerCase();
    return switch (normalized) {
      'positive' => SentimentType.positive,
      'negative' => SentimentType.negative,
      _ => SentimentType.neutral,
    };
  }
}

enum FeedbackPriority {
  critical('Critical'),
  high('High'),
  medium('Medium'),
  low('Low');

  const FeedbackPriority(this.label);
  final String label;

  static FeedbackPriority fromString(String value) {
    final normalized = value.trim().toLowerCase();
    return switch (normalized) {
      'critical' => FeedbackPriority.critical,
      'high' => FeedbackPriority.high,
      'low' => FeedbackPriority.low,
      _ => FeedbackPriority.medium,
    };
  }
}

enum DateRangePreset {
  allTime('All dataset', 36500, 'all'),
  last7Days('Last 7 days', 7, '7d'),
  last30Days('Last 30 days', 30, '30d'),
  last90Days('Last 90 days', 90, '90d'),
  yearToDate('Year to date', 365, 'ytd');

  const DateRangePreset(this.label, this.days, this.apiValue);
  final String label;
  final int days;
  final String apiValue;
}
