import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/stock_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import '../../../widgets/summary_card.dart';
import 'add_stock_batch_screen.dart';
import 'batch_details_screen.dart';
import 'batch_search_screen.dart';

/// Screen for Managing Central Stock through batch receiving, inspection, and recall search.
class StockManagementScreen extends StatefulWidget {
  const StockManagementScreen({super.key});

  @override
  State<StockManagementScreen> createState() => _StockManagementScreenState();
}

class _StockManagementScreenState extends State<StockManagementScreen> {
  bool _showActiveOnly = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<StockProvider>().loadBatches();
    });
  }

  @override
  Widget build(BuildContext context) {
    final stockProvider = context.watch<StockProvider>();
    final allBatches = stockProvider.batches;
    final displayBatches = _showActiveOnly
        ? allBatches.where((b) => b.currentQuantity > 0).toList()
        : allBatches;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Central Stock & Batches'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Search & Recall',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BatchSearchScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => stockProvider.loadBatches(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.white,
        icon: const Icon(Icons.add_box_rounded),
        label: const Text('Receive Batch'),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddStockBatchScreen()),
          );
        },
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => stockProvider.loadBatches(),
          color: AppColors.primary,
          child: Column(
            children: [
              // Top Metrics Header
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                color: AppColors.white,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SummaryCard(
                            title: 'Central Stock',
                            value: '${stockProvider.totalCentralStockUnits}',
                            icon: Icons.warehouse_rounded,
                            subtitle: 'Total Units Available',
                            iconColor: AppColors.primary,
                            iconBackgroundColor: AppColors.primaryLight,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: SummaryCard(
                            title: 'Batches',
                            value: '${stockProvider.totalBatchesCount}',
                            icon: Icons.inventory_2_outlined,
                            subtitle: '${stockProvider.activeBatchesCount} Active Batches',
                            iconColor: AppColors.info,
                            iconBackgroundColor: AppColors.infoLight,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Filter Toggle: Active Batches vs All Batches
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Inventory Batches',
                          style: AppTextStyles.heading3,
                        ),
                        Row(
                          children: [
                            ChoiceChip(
                              label: const Text('Active'),
                              selected: _showActiveOnly,
                              onSelected: (_) => setState(() => _showActiveOnly = true),
                              selectedColor: AppColors.primaryLight,
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight: _showActiveOnly ? FontWeight.bold : FontWeight.normal,
                                color: _showActiveOnly ? AppColors.primaryDark : AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            ChoiceChip(
                              label: const Text('All'),
                              selected: !_showActiveOnly,
                              onSelected: (_) => setState(() => _showActiveOnly = false),
                              selectedColor: AppColors.primaryLight,
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight: !_showActiveOnly ? FontWeight.bold : FontWeight.normal,
                                color: !_showActiveOnly ? AppColors.primaryDark : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              // Batch List
              Expanded(
                child: Builder(
                  builder: (context) {
                    if (stockProvider.isLoading) {
                      return const AppLoading(message: 'Loading inventory batches...');
                    }

                    if (stockProvider.errorMessage != null) {
                      return AppErrorState(
                        title: 'Could not load batches',
                        message: stockProvider.errorMessage!,
                        onRetry: () => stockProvider.loadBatches(),
                      );
                    }

                    if (displayBatches.isEmpty) {
                      return AppEmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: 'No batches found',
                        message: _showActiveOnly
                            ? 'No active stock batches available. Click Receive Batch to add inventory.'
                            : 'No batches recorded in the system yet.',
                        actionText: 'Receive Batch',
                        onAction: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AddStockBatchScreen(),
                            ),
                          );
                        },
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        80, // Space for FAB
                      ),
                      itemCount: displayBatches.length,
                      itemBuilder: (context, index) {
                        final batch = displayBatches[index];
                        final utilization = batch.initialQuantity > 0
                            ? (batch.soldQuantity / batch.initialQuantity).clamp(0.0, 1.0)
                            : 0.0;

                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.md),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BatchDetailsScreen(batch: batch),
                              ),
                            );
                          },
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
                                          style: AppTextStyles.heading3,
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
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: batch.isDepleted
                                          ? AppColors.disabledBackground
                                          : AppColors.successLight,
                                      borderRadius: AppRadius.radiusSm,
                                    ),
                                    child: Text(
                                      batch.isDepleted
                                          ? 'Depleted'
                                          : '${batch.currentQuantity} units left',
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

                              const SizedBox(height: AppSpacing.sm),

                              // Progress bar showing sold / remaining
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: 1.0 - utilization,
                                  backgroundColor: const Color(0xFFFFE0B2),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    batch.isDepleted
                                        ? AppColors.disabledText
                                        : AppColors.primary,
                                  ),
                                  minHeight: 6,
                                ),
                              ),

                              const SizedBox(height: AppSpacing.sm),

                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Initial: ${batch.initialQuantity} • Sold: ${batch.soldQuantity}',
                                    style: AppTextStyles.caption,
                                  ),
                                  Text(
                                    'Received: ${batch.receivedAt.day}/${batch.receivedAt.month}/${batch.receivedAt.year}',
                                    style: AppTextStyles.caption,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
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
}
