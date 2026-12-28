import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/analytics.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/analytics_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/business_time.dart';
import '../../../widgets/app_card.dart';

part 'analytics_charts.dart';
part 'analytics_products.dart';

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key, this.service = const AnalyticsService()});
  final AnalyticsService service;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final profile = auth.currentProfile;
    if (!auth.isAuthenticated ||
        profile == null ||
        !profile.isActive ||
        !profile.isAdmin) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Active administrator access required.'),
        ),
      );
    }
    return _Report(key: ValueKey(profile.id), service: service);
  }
}

class _Report extends StatefulWidget {
  const _Report({super.key, required this.service});
  final AnalyticsService service;
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  var period = ReportPeriod.today;
  DateTimeRange? custom;
  String grain = 'day';
  int chart = 0;
  late ReportWindow window;
  late Future<ReportRow> request;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    window = ReportWindow.forPeriod(
      period,
      DateTime.now(),
      first: custom?.start,
      last: custom?.end,
    );
    request = widget.service.summary(window, grain);
  }

  Future<void> refresh() async {
    setState(load);
    try {
      await request;
    } catch (_) {
      /* FutureBuilder displays retry */
    }
  }

  Future<void> choose(ReportPeriod? next) async {
    if (next == null) return;
    if (next == ReportPeriod.custom) {
      final now = BusinessTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: today,
        currentDate: today,
        initialDateRange: custom,
      );
      if (!mounted || range == null) return;
      custom = range;
    }
    period = next;
    grain = switch (period) {
      ReportPeriod.year => 'month',
      ReportPeriod.all => 'year',
      _ => 'day',
    };
    await refresh();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 5,
    child: Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Sales & Profit Analytics'),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<ReportPeriod>(
                    value: period,
                    onChanged: choose,
                    items: [
                      for (final p in ReportPeriod.values)
                        DropdownMenuItem(value: p, child: Text(p.label)),
                    ],
                  ),
                  Text(window.label, style: _caption),
                ],
              ),
            ),
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: 'Overview'),
                Tab(text: 'Charts'),
                Tab(text: 'Products'),
                Tab(text: 'Salesmen'),
                Tab(text: 'Shops'),
              ],
            ),
            Expanded(
              child: FutureBuilder<ReportRow>(
                future: request,
                builder: (context, s) {
                  if (s.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (!s.hasData) return _retry(refresh);
                  final data = s.data!;
                  final products = rows(data['products']);
                  final shops = rows(data['shops']);
                  final sellers = rows(data['sellers']);
                  return TabBarView(
                    children: [
                      _overview(data['overview'], refresh),
                      _Charts(
                        chart: chart,
                        onSelect: (i) => setState(() => chart = i),
                        data: data,
                        grain: grain,
                        onChange: (v) {
                          grain = v;
                          refresh();
                        },
                      ),
                      _Products(
                        products: products,
                        service: widget.service,
                        window: window,
                      ),
                      _directory(sellers, false),
                      _directory(shops, true),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _caption = TextStyle(fontSize: 13, color: AppColors.textSecondary);
const _heading = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w700,
  color: AppColors.textPrimary,
);
const _gap = SizedBox(height: 12);
const _pad = EdgeInsets.fromLTRB(14, 14, 14, 32);
Widget _retry(VoidCallback retry) => Center(
  child: SingleChildScrollView(
    padding: _pad,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Unable to load analytics. Check your connection and administrator access.',
          textAlign: TextAlign.center,
        ),
        OutlinedButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ],
    ),
  ),
);
String _money(dynamic v) {
  if (v == null) return 'Unknown';
  final parts = v.toString().split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\d(?=(\d{3})+$)'),
    (m) => '${m[0]},',
  );
  return 'Rs. $whole.${parts.length == 1 ? '00' : parts.last.padRight(2, '0')}';
}

String _name(ReportRow p) => "${p['name']} · ${p['pack']} (${p['code']})";
String _gross(ReportRow r) => r['units'] == 0 ? 'No sales' : _money(r['gross']);
String _margin(ReportRow r) =>
    r['margin'] == null ? 'Unavailable' : "${r['margin']}%";
Widget _line(String label, Object value, {Color? color}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Text(label, style: _caption)),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          '$value',
          textAlign: TextAlign.end,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ),
    ],
  ),
);
Widget _panel(String title, List<Widget> items) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: _heading),
        const SizedBox(height: 6),
        ...items,
      ],
    ),
  ),
);
List<Widget> _profit(ReportRow r) {
  final partial = r['unknown'] > 0;
  final prefix = partial ? 'Known-cost ' : '';
  return [
    if (partial)
      Text(
        "Incomplete · ${r['unknown']} packets have unknown costs. Gross profit and margin cover only costed sales.",
        style: const TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w600,
        ),
      ),
    if (partial) _line('Known-cost revenue', _money(r['known'])),
    _line('${prefix}COGS', r['units'] == 0 ? 'No sales' : _money(r['cost'])),
    _line(
      '${prefix}Gross profit',
      _gross(r),
      color: r['gross'] == null
          ? null
          : cents(r['gross']).isNegative
          ? AppColors.error
          : AppColors.success,
    ),
    _line('${prefix}Gross profit margin', _margin(r)),
  ];
}

Widget _overview(
  ReportRow r,
  Future<void> Function() refresh,
) => RefreshIndicator(
  onRefresh: refresh,
  child: ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: _pad,
    children: [
      if (r['bills'] == 0)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'No invoices in this period. Collections may still apply.',
          ),
        ),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Sales revenue', style: _heading),
            Text(
              _money(r['revenue']),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 26),
            ),
            const SizedBox(height: 6),
            Text(
              "${r['bills']} invoices  ·  ${r['shops']} shops  ·  ${r['units']} packets",
            ),
          ],
        ),
      ),
      _gap,
      _panel('Gross profit', _profit(r)),
      _panel('Payments in this period', [
        _line('Paid at sale', _money(r['immediate'])),
        _line('Credit issued at sale', _money(r['credit'])),
        _line('Outstanding collected', _money(r['collected'])),
        const Divider(),
        _line('Total cash received', _money(r['cash'])),
        const Text(
          'Cash includes payments at sale and later collections. Collections do not increase sales.',
          style: _caption,
        ),
      ]),
      _panel('Current balance', [
        _line('Total outstanding', _money(r['due'])),
        const Text(
          'All unpaid invoices as of the last refresh, across all dates.',
          style: _caption,
        ),
      ]),
    ],
  ),
);
Widget _directory(List<ReportRow> entries, bool shop) {
  if (entries.isEmpty) {
    return Center(
      child: Text(shop ? 'No shops registered.' : 'No salesmen registered.'),
    );
  }
  final top = shop
      ? leaders(entries, 'revenue').map((e) => e['id']).toSet()
      : <dynamic>{};
  return ListView.builder(
    padding: _pad,
    itemCount: entries.length,
    itemBuilder: (context, i) {
      final r = entries[i];
      return _panel(r['name'], [
        if (shop) ...[
          Text("${r['code'] ?? r['id']} · ${r['location']}", style: _caption),
          if (top.contains(r['id']))
            const Text(
              'Highest purchase value',
              style: TextStyle(color: AppColors.primaryDark),
            ),
        ],
        _line(shop ? 'Purchases' : 'Invoices', r['bills']),
        if (!shop) _line('Unique shops', r['shops']),
        _line('Packets', r['units']),
        _line(shop ? 'Purchase value' : 'Sales revenue', _money(r['revenue'])),
        if (shop) ...[
          _line('Payments received', _money(r['cash'])),
          const Divider(),
          _line('Current outstanding', _money(r['due'])),
          _line(
            'Last purchase · all time',
            r['last'] == null
                ? 'Never'
                : BusinessTime.date(DateTime.parse(r['last'])),
          ),
        ] else ...[
          _line('Paid at sale', _money(r['immediate'])),
          _line('Outstanding collected', _money(r['collected'])),
        ],
      ]);
    },
  );
}
