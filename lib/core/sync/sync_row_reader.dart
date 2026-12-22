import 'package:decimal/decimal.dart';

/// Formats a calendar [date] as `YYYY-MM-DD`.
String formatCalendarDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a `YYYY-MM-DD` calendar date into UTC midnight.
DateTime parseCalendarDate(String raw) {
  final parts = raw.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid calendar date: $raw');
  }
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) {
    throw FormatException('Invalid calendar date: $raw');
  }
  return DateTime.utc(year, month, day);
}

/// Reads a required non-null string field from a sync JSON [row].
String readRequiredString(Map<String, dynamic> row, String key) {
  if (!row.containsKey(key) || row[key] == null) {
    throw FormatException('Missing required field "$key".');
  }
  final raw = row[key];
  if (raw is! String) {
    throw FormatException('Expected string for "$key".');
  }
  return raw;
}

/// Reads an optional nullable string field from a sync JSON [row].
String? readOptionalString(Map<String, dynamic> row, String key) {
  final raw = row[key];
  if (raw == null) return null;
  if (raw is! String) {
    throw FormatException('Expected string or null for "$key".');
  }
  return raw;
}

/// Reads an optional nullable boolean field from a sync JSON [row].
bool? readOptionalBool(Map<String, dynamic> row, String key) {
  final raw = row[key];
  if (raw == null) return null;
  if (raw is! bool) {
    throw FormatException('Expected bool or null for "$key".');
  }
  return raw;
}

/// Reads a required decimal text field from a sync JSON [row].
Decimal readRequiredDecimal(Map<String, dynamic> row, String key) {
  return Decimal.parse(readRequiredString(row, key));
}

/// Reads an optional nullable decimal text field from a sync JSON [row].
Decimal? readOptionalDecimal(Map<String, dynamic> row, String key) {
  final raw = readOptionalString(row, key);
  return raw == null ? null : Decimal.parse(raw);
}

/// Reads a required `YYYY-MM-DD` calendar date string from a sync JSON [row].
String readRequiredIsoDate(Map<String, dynamic> row, String key) {
  return formatCalendarDate(parseCalendarDate(readRequiredString(row, key)));
}

/// Reads an optional nullable `YYYY-MM-DD` calendar date string from a sync JSON [row].
String? readOptionalIsoDate(Map<String, dynamic> row, String key) {
  final raw = readOptionalString(row, key);
  return raw == null ? null : formatCalendarDate(parseCalendarDate(raw));
}

/// Reads a required ISO-8601 UTC timestamp from a sync JSON [row].
DateTime readRequiredTimestamp(Map<String, dynamic> row, String key) {
  return DateTime.parse(readRequiredString(row, key)).toUtc();
}

/// Reads an optional nullable ISO-8601 UTC timestamp from a sync JSON [row].
DateTime? readOptionalTimestamp(Map<String, dynamic> row, String key) {
  final raw = readOptionalString(row, key);
  return raw == null ? null : DateTime.parse(raw).toUtc();
}
