import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/feedback_enums.dart';
import '../data/models/report_and_settings_models.dart';
import 'filter_providers.dart';
import 'repository_providers.dart';

class ReportsDateRangeNotifier extends Notifier<DateRangePreset> {
  @override
  DateRangePreset build() => ref.watch(dateRangeProvider);

  void select(DateRangePreset range) => state = range;
}

final reportsDateRangeProvider =
    NotifierProvider<ReportsDateRangeNotifier, DateRangePreset>(
  ReportsDateRangeNotifier.new,
);

final reportsListProvider = FutureProvider<List<ReportSummary>>((ref) async {
  final range = ref.watch(reportsDateRangeProvider);
  return ref.read(reportsRepositoryProvider).fetchReports(range);
});
