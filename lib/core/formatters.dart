import 'package:intl/intl.dart';

/// All dates are shown as dd/MM/yyyy with Latin digits (123), per the spec.
final DateFormat _date = DateFormat('dd/MM/yyyy', 'en');
final DateFormat _dateTime = DateFormat('dd/MM/yyyy - HH:mm', 'en');

String formatDate(DateTime? d) => d == null ? '—' : _date.format(d);

String formatDateTime(DateTime? d) => d == null ? '—' : _dateTime.format(d);

/// Parses dd/MM/yyyy; returns null when invalid.
DateTime? parseDate(String input) {
  final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(input.trim());
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final y = int.parse(m.group(3)!);
  final result = dateOnly(DateTime(y, mo, d));
  if (result.day != d || result.month != mo || result.year != y) return null;
  return result;
}

/// Calendar date with no time part, kept in UTC so it never shifts a day.
DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Adds whole years; 29 Feb falls back to 28 Feb in non-leap years.
DateTime addYears(DateTime d, int years) {
  final y = d.year + years;
  final lastDay = DateTime.utc(y, d.month + 1, 0).day;
  return DateTime.utc(y, d.month, d.day > lastDay ? lastDay : d.day);
}

DateTime today() => dateOnly(DateTime.now());

String yearsLabel(int n) {
  if (n == 1) return 'سنة واحدة';
  if (n == 2) return 'سنتان';
  if (n >= 3 && n <= 10) return '$n سنوات';
  return '$n سنة';
}
