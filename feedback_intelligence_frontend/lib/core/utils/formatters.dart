import 'package:intl/intl.dart';

/// Shared formatting and CSV utility helpers.
class AppFormatters {
  const AppFormatters._();

  static final NumberFormat _integerFormat = NumberFormat('#,##0');
  static final DateFormat _shortDate = DateFormat('MMM d, yyyy');
  static final DateFormat _monthDay = DateFormat('MMM d');
  static final DateFormat _timeFormat = DateFormat('h:mm a');

  static String count(int value) => _integerFormat.format(value);

  static String percentage(double value, {int decimals = 1}) =>
      '${value.toStringAsFixed(decimals)}%';

  static String signedDelta(double value, {int decimals = 1}) {
    final prefix = value > 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(decimals)}%';
  }

  static String shortDate(DateTime date) => _shortDate.format(date);

  static String monthDay(DateTime date) => _monthDay.format(date);

  static String time(DateTime date) => _timeFormat.format(date);

  static String relativeTime(DateTime date, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final diff = reference.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return _shortDate.format(date);
  }

  /// Escapes a field for RFC 4180 CSV output.
  static String escapeCsvField(String value) {
    final needsQuotes =
        value.contains(',') || value.contains('"') || value.contains('\n');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  /// Parses simple CSV text rows supporting quoted commas.
  static List<List<String>> parseCsv(String raw) {
    final lines = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();

    return lines.map(_splitCsvLine).toList();
  }

  static List<String> _splitCsvLine(String line) {
    final fields = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == ',' && !inQuotes) {
        fields.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    fields.add(buffer.toString().trim());
    return fields;
  }
}
