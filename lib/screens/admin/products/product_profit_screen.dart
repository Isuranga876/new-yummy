import 'package:flutter/material.dart';
import '../../../models/product.dart';
import 'package:provider/provider.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';

/// Financial results stay local to this Admin route.
class ProductProfitScreen extends StatefulWidget {
  final ProductModel product;
  const ProductProfitScreen({super.key, required this.product});

  @override
  State<ProductProfitScreen> createState() => _ProductProfitScreenState();
}

class _ProductProfitScreenState extends State<ProductProfitScreen> {
  late Future<Map<String, dynamic>> _report = _load();
  Future<Map<String, dynamic>> _load() =>
      context.read<ProductProvider>().profit(widget.product.id);
  void _reload() => setState(() => _report = _load());
  String _money(dynamic value) => value == null ? 'Unknown' : 'Rs. $value';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Gross profit'),
      actions: [
        IconButton(
          onPressed: _reload,
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<Map<String, dynamic>>(
        future: _report,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: _reload,
                child: const Text('Could not load profit. Retry'),
              ),
            );
          }
          final report = snapshot.requireData;
          final rows = report['rows'] as List;
          final unknown = report['unknown_units'] as num;
          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.lg),
            itemCount: rows.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              if (index == 0) {
                return AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.product.name} ? ${widget.product.packSize}',
                        style: AppTextStyles.heading2,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const Text(
                        'All-time gross profit on sales with known costs',
                      ),
                      Text(
                        report['gross_profit'] == null
                            ? 'No costed sales'
                            : _money(report['gross_profit']),
                        style: AppTextStyles.heading2,
                      ),
                      if (unknown > 0)
                        Text(
                          'Excluded $unknown units with unknown production costs.',
                          style: AppTextStyles.bodySmall,
                        ),
                      if (rows.isEmpty) const Text('No batches or sales yet.'),
                    ],
                  ),
                );
              }
              final row = rows[index - 1] as Map;
              final batch = row['batch'];
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      batch == null ? 'Unrecorded batch' : 'Batch #$batch',
                      style: AppTextStyles.bodyBold,
                    ),
                    Text('Actual unit cost  ${_money(row['unit_cost'])}'),
                    if (row['units'] == 0)
                      const Text('No sales yet')
                    else ...[
                      Text(
                        "${row['units']} units sold at ${_money(row['selling_price'])} each",
                      ),
                      Text(
                        "Gross profit  ${_money(row['profit'])}",
                        style: AppTextStyles.bodyBold,
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
