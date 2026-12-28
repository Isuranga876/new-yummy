part of 'analytics_screen.dart';

class _Charts extends StatelessWidget {
  final int chart;
  final ValueChanged<int> onSelect;
  const _Charts({
    required this.chart,
    required this.onSelect,
    required this.data,
    required this.grain,
    required this.onChange,
  });
  final ReportRow data;
  final String grain;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) {
    final trend = chart < 2;
    final metric = ['revenue', 'gross', 'units', 'gross'][chart];
    final data = rows(
      this.data[trend ? 'trend' : 'products'],
    ).where((r) => r['units'] > 0).toList();
    if (!trend) data.sort((a, b) => compareMetric(a, b, metric));
    final values = data
        .map((r) => double.tryParse('${r[metric]}'))
        .whereType<double>();
    final max = values.fold<double>(0, (m, n) => n.abs() > m ? n.abs() : m);
    final signed = values.any((v) => v < 0);
    final total = this.data['overview']['units'];
    return ListView.builder(
      padding: _pad,
      itemCount: data.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButton<int>(
                isExpanded: true,
                value: chart,
                onChanged: (n) => onSelect(n!),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Revenue trend')),
                  DropdownMenuItem(value: 1, child: Text('Gross profit trend')),
                  DropdownMenuItem(value: 2, child: Text('Packets by product')),
                  DropdownMenuItem(
                    value: 3,
                    child: Text('Gross profit by product'),
                  ),
                ],
              ),
              if (trend)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final e in const {
                      'day': 'Daily',
                      'month': 'Monthly',
                      'year': 'Yearly',
                    }.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: grain == e.key,
                        onSelected: (_) {
                          if (grain != e.key) onChange(e.key);
                        },
                      ),
                  ],
                ),
              if (trend)
                const Text(
                  'Only periods with sales are shown.',
                  style: _caption,
                ),
              if (metric == 'gross')
                const Text(
                  'Incomplete bars show only known-cost gross profit. Unknown amounts have no bar.',
                  style: _caption,
                ),
              if (signed)
                const Text(
                  'Losses extend left of the center line.',
                  style: _caption,
                ),
              if (data.isEmpty) const Text('No sales in this period.'),
              _gap,
            ],
          );
        }
        final r = data[i - 1];
        final name = trend
            ? (r['date'] as String).substring(
                0,
                {'day': 10, 'month': 7, 'year': 4}[grain]!,
              )
            : _name(r);
        final value = double.tryParse('${r[metric]}');
        final label = metric == 'units'
            ? "${r['units']} packets · ${(100 * r['units'] / total).toStringAsFixed(1)}%"
            : _money(r[metric]);
        final incomplete = metric == 'gross' && r['unknown'] > 0;
        final negative = value != null && value < 0;
        final fraction = value == null || max == 0 ? 0.0 : value.abs() / max;
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                incomplete
                    ? "$label · ${r['unknown']} packets uncosted"
                    : label,
                style: _caption,
              ),
              const SizedBox(height: 5),
              if (value != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: ColoredBox(
                    color: AppColors.primaryLight,
                    child: SizedBox(
                      height: 12,
                      child: Row(
                        children: [
                          if (signed) ...[
                            Expanded(
                              child: _bar(
                                fraction,
                                negative,
                                true,
                                AppColors.error,
                              ),
                            ),
                            Container(width: 1, color: AppColors.textMuted),
                          ],
                          Expanded(
                            child: _bar(
                              fraction,
                              !negative,
                              false,
                              metric == 'gross'
                                  ? AppColors.success
                                  : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _bar(double fraction, bool active, bool left, Color color) =>
      FractionallySizedBox(
        alignment: left ? Alignment.centerRight : Alignment.centerLeft,
        widthFactor: active ? fraction : 0,
        heightFactor: 1,
        child: ColoredBox(color: color),
      );
}
