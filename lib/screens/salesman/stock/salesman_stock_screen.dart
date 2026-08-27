import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import '../sales/select_shop_screen.dart';

/// Screen displaying the shared Central Stock Catalog for Salesmen.
/// Emphasizes distinct product identity: Name + Pack Size, along with current available stock.
class SalesmanStockScreen extends StatefulWidget {
  const SalesmanStockScreen({super.key});

  @override
  State<SalesmanStockScreen> createState() => _SalesmanStockScreenState();
}

class _SalesmanStockScreenState extends State<SalesmanStockScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedStockFilter = 'all'; // 'all', 'in_stock', 'out_of_stock'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProductProvider>().loadProducts();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = context.watch<ProductProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Central Available Stock'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Stock',
            onPressed: () => productProvider.loadProducts(),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search and Filter Bar
            Container(
              color: AppColors.white,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search product or pack size...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('All Products', 'all'),
                        const SizedBox(width: AppSpacing.sm),
                        _buildFilterChip('In Stock Only', 'in_stock'),
                        const SizedBox(width: AppSpacing.sm),
                        _buildFilterChip('Out of Stock', 'out_of_stock'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Content Area
            Expanded(
              child: _buildContent(productProvider),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: const BoxDecoration(
          color: AppColors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: ElevatedButton.icon(
          icon: const Icon(Icons.point_of_sale_rounded),
          label: const Text('Make Sale / Create Bill'),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SelectShopScreen()),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedStockFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedStockFilter = value;
          });
        }
      },
      selectedColor: AppColors.primaryLight,
      labelStyle: TextStyle(
        color: isSelected ? AppColors.primaryDark : AppColors.textSecondary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.border,
      ),
    );
  }

  Widget _buildContent(ProductProvider provider) {
    if (provider.isLoading && provider.products.isEmpty) {
      return const AppLoading(message: 'Loading live central stock...');
    }

    if (provider.errorMessage != null && provider.products.isEmpty) {
      return AppErrorState(
        title: 'Failed to load stock',
        message: provider.errorMessage!,
        onRetry: () => provider.loadProducts(),
      );
    }

    // Filter only active products (salesmen should only see active products)
    var items = provider.products.where((p) => p.isActive).toList();

    // Apply Search
    final q = _searchController.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items.where((p) {
        final name = p.name.toLowerCase();
        final pack = p.packSize.toLowerCase();
        final code = p.productCode.toLowerCase();
        return name.contains(q) || pack.contains(q) || code.contains(q);
      }).toList();
    }

    // Apply Stock Filter
    if (_selectedStockFilter == 'in_stock') {
      items = items.where((p) => p.stockQuantity > 0).toList();
    } else if (_selectedStockFilter == 'out_of_stock') {
      items = items.where((p) => p.stockQuantity <= 0).toList();
    }

    if (items.isEmpty) {
      return const AppEmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No products found',
        message: 'No active products matching your filter criteria.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadProducts(),
      color: AppColors.primary,
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final product = items[index];
          return _buildProductStockCard(product);
        },
      ),
    );
  }

  Widget _buildProductStockCard(ProductModel product) {
    final hasStock = product.stockQuantity > 0;
    final isLowStock = product.stockQuantity > 0 && product.stockQuantity <= 20;

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stock Visual Indicator Icon
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: hasStock
                  ? (isLowStock ? AppColors.warningLight : AppColors.primaryLight)
                  : AppColors.errorLight,
              borderRadius: AppRadius.radiusMd,
            ),
            child: Icon(
              Icons.inventory_2_rounded,
              color: hasStock
                  ? (isLowStock ? AppColors.warning : AppColors.primary)
                  : AppColors.error,
              size: 28,
            ),
          ),
          const SizedBox(width: AppSpacing.md),

          // Product Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Product Name + Pack Size Distinct Identity
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        style: AppTextStyles.bodyBold.copyWith(fontSize: 16),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: AppRadius.radiusSm,
                      ),
                      child: Text(
                        product.packSize,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),

                // SKU Code and Price
                Row(
                  children: [
                    Text(
                      product.productCode,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(
                      '${AppConstants.currency} ${product.price.toStringAsFixed(2)}',
                      style: AppTextStyles.bodyBold.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),

                // Live Available Stock Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: hasStock
                        ? (isLowStock ? AppColors.warningLight : AppColors.successLight)
                        : AppColors.errorLight,
                    borderRadius: AppRadius.radiusSm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasStock
                            ? (isLowStock
                                ? Icons.warning_amber_rounded
                                : Icons.check_circle_rounded)
                            : Icons.cancel_rounded,
                        size: 16,
                        color: hasStock
                            ? (isLowStock ? AppColors.warning : AppColors.success)
                            : AppColors.error,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        hasStock
                            ? 'Available: ${product.stockQuantity} units'
                            : 'Out of Stock (0 units)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: hasStock
                              ? (isLowStock ? AppColors.warning : AppColors.success)
                              : AppColors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
