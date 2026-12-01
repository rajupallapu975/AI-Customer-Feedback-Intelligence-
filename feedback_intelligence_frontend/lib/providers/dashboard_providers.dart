import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/analytics_models.dart';
import 'filter_providers.dart';
import 'repository_providers.dart';

final dashboardOverviewProvider = FutureProvider<DashboardOverview>((ref) async {
  final range = ref.watch(dateRangeProvider);
  return ref
      .read(analyticsRepositoryProvider)
      .fetchDashboardOverview(range: range);
});

final aspectAnalyticsProvider =
    FutureProvider<AspectSentimentAnalytics>((ref) async {
  final range = ref.watch(dateRangeProvider);
  return ref
      .read(analyticsRepositoryProvider)
      .fetchAspectAnalytics(range: range);
});

class IssueInvestigationQuery {
  const IssueInvestigationQuery({
    required this.name,
    this.kind = 'category',
  });

  final String name;
  final String kind;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IssueInvestigationQuery &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          kind == other.kind;

  @override
  int get hashCode => Object.hash(name, kind);
}

final issueInvestigationProvider =
    FutureProvider.family<IssueInvestigationData, IssueInvestigationQuery>(
        (ref, query) async {
  final range = ref.watch(dateRangeProvider);
  return ref.read(analyticsRepositoryProvider).fetchIssueInvestigation(
        issueName: query.name,
        kind: query.kind,
        range: range,
      );
});

final recommendationsProvider =
    FutureProvider<BusinessRecommendationsData>((ref) async {
  final range = ref.watch(dateRangeProvider);
  return ref
      .read(analyticsRepositoryProvider)
      .fetchRecommendations(range: range);
});
