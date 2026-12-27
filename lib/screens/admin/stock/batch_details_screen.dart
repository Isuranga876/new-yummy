import '../../../utils/business_time.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product_batch.dart';
import '../../../providers/stock_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';

/// Screen displaying complete details for a specific batch,
/// including shop distribution (recall destinations) and stock audit movements.
class BatchDetailsScreen extends StatefulWidget {
  final ProductBatchModel batch;

  const BatchDetailsScreen({
    super.key,
    required this.batch,
  });

  @override
  State<BatchDetailsScreen> createState() => _BatchDetailsScreenState();
}

class _BatchDetailsScreenState extends State<BatchDetailsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<StockProvider>();
      provider.loadBatchDistribution(widget.batch);
      provider.loadMovements(batchId: widget.batch.id);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stockProvider = context.watch<StockProvider>();
    final batch = widget.batch;

    return Scaffold(
      appBar: AppBar(
        title: Text('Batch #${batch.batchNumber}'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Batch Overview Header Card
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                batch.displayName,
                                style: AppTextStyles.heading2,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Batch #${batch.batchNumber}',
                                style: AppTextStyles.bodyBold.copyWith(
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: batch.isDepleted
                                ? AppColors.disabledBackground
                                : AppColors.successLight,
                            borderRadius: AppRadius.radiusSm,
                          ),
                          child: Text(
                            batch.isDepleted ? 'Depleted' : 'Active Stock',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: batch.isDepleted
                                  ? AppColors.disabledText
                                  : AppColors.success,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: AppSpacing.lg),

                    // Stock Metrics Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildMetricCol('Initial', '${batch.initialQuantity} units'),
                        _buildMetricCol('Current', '${batch.currentQuantity} units',
                            isHighlight: true),
                        _buildMetricCol('Sold', '${batch.soldQuantity} units'),
                        _buildMetricCol(
                          'Received',
                          '${batch.receivedAt.day}/${batch.receivedAt.month}/${batch.receivedAt.year}',
                        ),
                      ],
                    ),

                    if (batch.notes != null && batch.notes!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Notes: ${batch.notes}',
                        style: AppTextStyles.bodySmall.copyWith(fontStyle: FontStyle.italic),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Tabs Header
            TabBar(
              controller: _tabController,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              indicatorColor: AppColors.primary,
              tabs: const [
                Tab(
                  icon: Icon(Icons.storefront_rounded, size: 20),
                  text: 'Distributed Shops',
                ),
                Tab(
                  icon: Icon(Icons.history_rounded, size: 20),
                  text: 'Audit Movements',
                ),
              ],
            ),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // 1. Distributed Shops Tab (Batch Recall Traceability)
                  _buildDistributedShopsView(stockProvider),

                  // 2. Stock Movements Tab
                  _buildMovementsView(stockProvider),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCol(String label, String value, {bool isHighlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.caption),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: isHighlight ? AppColors.primaryDark : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildDistributedShopsView(StockProvider provider) {
    if (provider.isLoading) {
      return const AppLoading(message: 'Loading batch distribution...');
    }

    if (provider.errorMessage != null) {
      return AppErrorState(
        title: 'Error loading distribution',
        message: provider.errorMessage!,
        onRetry: () => provider.loadBatchDistribution(widget.batch),
      );
    }

    final distributions = provider.selectedBatchDistributions;

    if (distributions.isEmpty) {
      return const AppEmptyState(
        icon: Icons.local_shipping_outlined,
        title: 'No sales recorded yet',
        message: 'This batch has not been distributed to any shops yet.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: distributions.length,
      itemBuilder: (context, index) {
        final item = distributions[index];
        return AppCard(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      item.shopName,
                      style: AppTextStyles.bodyBold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: AppRadius.radiusSm,
                    ),
                    child: Text(
                      '${item.quantitySupplied} units',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Owner: ${item.ownerName} • Phone: ${item.phone}',
                style: AppTextStyles.bodySmall,
              ),
              Text(
                'Location: ${item.city}, ${item.address}',
                style: AppTextStyles.caption,
              ),
              const Divider(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Salesman: ${item.salesmanName}',
                    style: AppTextStyles.caption,
                  ),
                  Text(
                    BusinessTime.date(item.saleDate),
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMovementsView(StockProvider provider) {
    if (provider.isLoading) {
      return const AppLoading(message: 'Loading audit movements...');
    }

    final movements = provider.movements;

    if (movements.isEmpty) {
      return const AppEmptyState(
        icon: Icons.history_rounded,
        title: 'No audit movements',
        message: 'No stock movements logged for this batch.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: movements.length,
      itemBuilder: (context, index) {
        final mov = movements[index];
        final isPositive = mov.quantityChange > 0;

        return AppCard(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isPositive ? AppColors.successLight : AppColors.errorLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isPositive ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                  color: isPositive ? AppColors.success : AppColors.error,
                  size: 18,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mov.movementType.toUpperCase(),
                      style: AppTextStyles.bodyBold.copyWith(
                        color: isPositive ? AppColors.success : AppColors.error,
                      ),
                    ),
                    if (mov.notes != null)
                      Text(
                        mov.notes!,
                        style: AppTextStyles.bodySmall,
                      ),
                    Text(
                      'By: ${mov.createdByName ?? "System"} • ${mov.createdAt.day}/${mov.createdAt.month}/${mov.createdAt.year}',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              Text(
                '${isPositive ? "+" : ""}${mov.quantityChange} units',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isPositive ? AppColors.success : AppColors.error,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
