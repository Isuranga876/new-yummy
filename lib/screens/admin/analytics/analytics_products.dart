part of 'analytics_screen.dart';

class _Products extends StatefulWidget {
  const _Products({
    required this.products,
    required this.service,
    required this.window,
  });
  final List<ReportRow> products;
  final AnalyticsService service;
  final ReportWindow window;
  @override
  State<_Products> createState() => _ProductsState();
}

class _ProductsState extends State<_Products> {
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  String search = '', sort = 'units', filter = 'All products';
  late final groups = <String, List<ReportRow>>{
    'All products': widget.products,
    'Most packets': leaders(widget.products, 'units'),
    'Fewest sold': leaders(widget.products, 'units', lowest: true),
    'Zero sales': widget.products.where((r) => r['units'] == 0).toList(),
    'Top revenue': leaders(widget.products, 'revenue'),
    'Highest gross profit': leaders(widget.products, 'gross'),
    'Lowest gross profit': leaders(widget.products, 'gross', lowest: true),
    'Losses': widget.products
        .where(
          (r) =>
              r['unknown'] == 0 &&
              r['gross'] != null &&
              cents(r['gross']).isNegative,
        )
        .toList(),
    'Incomplete costs': widget.products.where((r) => r['unknown'] > 0).toList(),
  };
  @override
  Widget build(BuildContext context) {
    final list = groups[filter]!
        .where((r) => _name(r).toLowerCase().contains(search))
        .toList();
    list.sort((a, b) {
      final n = sort == 'name' ? 0 : compareMetric(a, b, sort);
      return n != 0 ? n : _name(a).compareTo(_name(b));
    });
    return ListView.builder(
      padding: _pad,
      itemCount: list.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  hintText: 'Name, code or pack size',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) =>
                    setState(() => search = v.trim().toLowerCase()),
              ),
              _gap,
              DropdownButton<String>(
                value: filter,
                isExpanded: true,
                items: [
                  for (final key in groups.keys)
                    DropdownMenuItem(
                      value: key,
                      child: Text('$key (${groups[key]!.length})'),
                    ),
                ],
                onChanged: (v) => setState(() => filter = v!),
              ),
              const Text(
                'Gross profit rankings and losses include only sold products with complete costs. Ties are included.',
                style: _caption,
              ),
              DropdownButton<String>(
                value: sort,
                isExpanded: true,
                items: [
                  for (final e in const {
                    'units': 'Packets sold',
                    'revenue': 'Revenue',
                    'gross': 'Gross profit',
                    'stock': 'Current stock',
                    'name': 'Product name',
                  }.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: Text('Sort by ${e.value}'),
                    ),
                ],
                onChanged: (v) => setState(() => sort = v!),
              ),
              if (list.isEmpty) const Text('No matching products.'),
              _gap,
            ],
          );
        }
        final r = list[i - 1];
        return _panel(_name(r), [
          _line('Packets sold', r['units']),
          _line('Sales revenue', _money(r['revenue'])),
          ..._profit(r),
          _line('Stock now', r['stock']),
          if (r['units'] > 0)
            OutlinedButton.icon(
              onPressed: () {
                final admin = context.read<AuthProvider>().currentProfile!;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _Detail(
                      product: r,
                      owner: admin.id,
                      service: widget.service,
                      window: widget.window,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Sales by day and batch'),
            ),
        ]);
      },
    );
  }
}

class _Detail extends StatefulWidget {
  const _Detail({
    required this.product,
    required this.owner,
    required this.service,
    required this.window,
  });
  final ReportRow product;
  final String owner;
  final AnalyticsService service;
  final ReportWindow window;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  Future<List<ReportRow>> load() =>
      widget.service.breakdown(widget.window, widget.product['id']);
  late Future<List<ReportRow>> result = load();
  void reload() => setState(() => result = load());
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final profile = auth.currentProfile;
    if (!auth.isAuthenticated ||
        profile == null ||
        !profile.isAdmin ||
        !profile.isActive ||
        profile.id != widget.owner) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Active administrator access required.'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Product history'),
        actions: [
          IconButton(
            onPressed: reload,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<ReportRow>>(
          future: result,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!s.hasData) return _retry(reload);
            final data = s.data!;
            return ListView.builder(
              padding: _pad,
              itemCount: data.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return _panel(_name(widget.product), [
                    Text(widget.window.label),
                    if (data.isEmpty) const Text('No sales in this period.'),
                  ]);
                }
                final r = data[i - 1];
                return _panel(
                  "${r['day']} · Batch ${r['batch'] ?? 'unknown'}",
                  [
                    _line('Packets sold', r['units']),
                    _line('Selling price at sale', _money(r['price'])),
                    _line('Batch unit cost', _money(r['unit_cost'])),
                    _line('Revenue', _money(r['revenue'])),
                    _line('COGS', _money(r['cost'])),
                    _line('Gross profit', _money(r['gross'])),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
