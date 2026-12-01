import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/feedback_enums.dart';

class DateRangeNotifier extends Notifier<DateRangePreset> {
  @override
  DateRangePreset build() => DateRangePreset.allTime;

  void select(DateRangePreset preset) => state = preset;
}

final dateRangeProvider =
    NotifierProvider<DateRangeNotifier, DateRangePreset>(
  DateRangeNotifier.new,
);
