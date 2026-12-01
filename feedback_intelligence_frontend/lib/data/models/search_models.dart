import 'feedback_item.dart';

/// Represents a ranked TF-IDF / SVD cosine similarity match from the backend.
class SemanticSearchResult {
  const SemanticSearchResult({
    required this.feedback,
    required this.similarityScore,
    required this.matchedConcepts,
    required this.explanation,
  });

  final FeedbackItem feedback;
  final double similarityScore;
  final List<String> matchedConcepts;
  final String explanation;

  factory SemanticSearchResult.fromJson(Map<String, dynamic> json) {
    return SemanticSearchResult(
      feedback: FeedbackItem.fromJson(
        json['feedback'] as Map<String, dynamic>? ?? const {},
      ),
      similarityScore: (json['similarity_score'] as num?)?.toDouble() ?? 0.0,
      matchedConcepts: (json['matched_concepts'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      explanation: json['explanation'] as String? ?? '',
    );
  }
}
