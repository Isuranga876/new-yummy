import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/stock_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_loading.dart';
import 'batch_details_screen.dart';

/// Screen for searching batches across the catalog (Batch Recall / Traceability tool).
/// Supports searching by Product Name, Pack Size, or Batch Number.
class BatchSearchScreen extends StatefulWidget {
  const BatchSearchScreen({super.key});

  @override
  State<BatchSearchScreen> createState() => _BatchSearchScreenState();
}

class _BatchSearchScreenState extends State<BatchSearchScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stockProvider = context.watch<StockProvider>();
    final results = stockProvider.searchResults;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Batch Search & Recall'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search Input Header
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              color: AppColors.white,
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (query) => stockProvider.searchBatches(query),
                decoration: InputDecoration(
                  hintText: 'Search by product name, pack size, or batch #...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            stockProvider.searchBatches('');
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),

            const Divider(height: 1),

            // Search Results
            Expanded(
              child: Builder(
                builder: (context) {
                  if (stockProvider.isLoading) {
                    return const AppLoading(message: 'Searching batches...');
                  }

                  if (_searchController.text.trim().isEmpty) {
                    return const AppEmptyState(
                      icon: Icons.qr_code_scanner_rounded,
                      title: 'Batch Traceability Search',
                      message:
                          'Type a product name (e.g. Tea), pack size (e.g. 50 g), or batch number (e.g. 1) to inspect batch distribution.',
                    );
                  }

                  if (results.isEmpty) {
                    return AppEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No matching batches',
                      message:
                          'No batch found matching "${_searchController.text.trim()}".',
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final batch = results[index];
                      return AppCard(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BatchDetailsScreen(batch: batch),
                            ),
                          );
                        },
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: batch.isDepleted
                                    ? AppColors.disabledBackground
                                    : AppColors.primaryLight,
                                borderRadius: AppRadius.radiusSm,
                              ),
                              child: Icon(
                                Icons.inventory_rounded,
                                color: batch.isDepleted
                                    ? AppColors.disabledText
                                    : AppColors.primary,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    batch.displayName,
                                    style: AppTextStyles.bodyBold,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Batch #${batch.batchNumber}',
                                    style: AppTextStyles.bodySmall.copyWith(
                                      color: AppColors.primaryDark,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    'Received: ${batch.receivedAt.day}/${batch.receivedAt.month}/${batch.receivedAt.year}',
                                    style: AppTextStyles.caption,
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${batch.currentQuantity} units',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: batch.isDepleted
                                        ? AppColors.disabledText
                                        : AppColors.primaryDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Row(
                                  children: [
                                    Text('Recall Report',
                                        style: TextStyle(
                                            fontSize: 11, color: AppColors.primary)),
                                    Icon(Icons.chevron_right_rounded,
                                        size: 14, color: AppColors.primary),
                                  ],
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
    );
  }
}
