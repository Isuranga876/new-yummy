import '../utils/business_time.dart';

typedef ReportRow = Map<String, dynamic>;

enum ReportPeriod {
  today('Today'),
  month('This Month'),
  year('This Year'),
  custom('Custom Date Range'),
  all('All Time');

  const ReportPeriod(this.label);
  final String label;
}

class ReportWindow {
  final DateTime? start, end;
  const ReportWindow._(this.start, this.end);
  factory ReportWindow.forPeriod(
    ReportPeriod period,
    DateTime instant, {
    DateTime? first,
    DateTime? last,
  }) {
    final d = BusinessTime.local(instant);
    DateTime midnight(int y, int m, int day) =>
        BusinessTime.midnightUtc(y, m, day);
    switch (period) {
      case ReportPeriod.all:
        return const ReportWindow._(null, null);
      case ReportPeriod.today:
        final day = BusinessTime.dayUtc(instant);
        return ReportWindow._(day.start, day.end);
      case ReportPeriod.month:
        return ReportWindow._(
          midnight(d.year, d.month, 1),
          midnight(d.year, d.month + 1, 1),
        );
      case ReportPeriod.year:
        return ReportWindow._(
          midnight(d.year, 1, 1),
          midnight(d.year + 1, 1, 1),
        );
      case ReportPeriod.custom:
        if (first == null || last == null) {
          throw ArgumentError('Select both dates');
        }
        // Date picker fields are calendar dates, irrespective of the device zone.
        final a = midnight(first.year, first.month, first.day),
            b = midnight(last.year, last.month, last.day + 1);
        if (!a.isBefore(b)) throw ArgumentError('Invalid range');
        return ReportWindow._(a, b);
    }
  }
  ReportRow get params => {
    'p_start': start?.toIso8601String(),
    'p_end': end?.toIso8601String(),
  };
  String get label {
    if (start == null) return 'All recorded dates';
    final a = BusinessTime.date(start!),
        b = BusinessTime.date(end!.subtract(const Duration(microseconds: 1)));
    return a == b ? a : '$a – $b';
  }
}

List<ReportRow> rows(dynamic value) => (value as List).cast<ReportRow>();

// Compare decimal text without losing cents to floating point conversion.
BigInt cents(dynamic value) {
  final parts = value.toString().split('.');
  final decimals = parts.length == 1 ? '00' : parts.last.padRight(2, '0');
  return BigInt.parse('${parts.first}$decimals');
}

int compareMetric(ReportRow a, ReportRow b, String key) {
  if (a[key] == null) return b[key] == null ? 0 : 1;
  if (b[key] == null) return -1;
  return cents(b[key]).compareTo(cents(a[key]));
}

List<ReportRow> leaders(
  List<ReportRow> data,
  String metric, {
  bool lowest = false,
}) {
  final best = <ReportRow>[];
  for (final r in data) {
    if (r[metric] == null ||
        (r['units'] ?? 0) == 0 ||
        (metric == 'gross' && r['unknown'] != 0)) {
      continue;
    }
    final order = best.isEmpty ? 0 : compareMetric(r, best.first, metric);
    if (lowest ? order > 0 : order < 0) best.clear();
    if (best.isEmpty || order == 0) best.add(r);
  }
  return best;
}
