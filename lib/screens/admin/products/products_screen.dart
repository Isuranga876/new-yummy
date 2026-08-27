import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import '../../../widgets/product_card.dart';
import 'product_details_screen.dart';
import 'product_form_screen.dart';

/// Screen displaying the complete list of registered products in the catalog,
/// search filters, and management actions (Edit, Deactivate, Safe Delete).
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();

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

  void _showToggleConfirmDialog(BuildContext context, ProductModel product) {
    final willDeactivate = product.isActive;
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: Text(willDeactivate ? 'Deactivate Product?' : 'Activate Product?'),
          content: Text(
            willDeactivate
                ? 'Deactivating "${product.name} ${product.packSize}" will hide it from new sales, but preserve historical sales and batch records.'
                : 'Activating "${product.name} ${product.packSize}" will make it available for new sales transactions.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: willDeactivate ? AppColors.warning : AppColors.success,
              ),
              onPressed: () {
                Navigator.pop(dialogCtx);
                context.read<ProductProvider>().toggleProductStatus(product);
              },
              child: Text(willDeactivate ? 'Deactivate' : 'Activate'),
            ),
          ],
        );
      },
    );
  }

  void _showDeleteConfirmDialog(BuildContext context, ProductModel product) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Delete Product?'),
          content: Text(
            'Are you sure you want to permanently delete ${product.name} ${product.packSize}?\nThis action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.error,
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                final messenger = ScaffoldMessenger.of(context);
                final provider = context.read<ProductProvider>();
                final success = await provider.deleteProductSafely(product.id);

                if (success) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Product "${product.name}" deleted permanently.'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                } else {
                  final err = provider.operationError ?? '';
                  if (err.contains('PRODUCT_HAS_HISTORY') ||
                      err.contains('transaction history') ||
                      err.contains('foreign key') ||
                      err.contains('23503')) {
                    if (context.mounted) {
                      showDialog(
                        context: context,
                        builder: (errCtx) => AlertDialog(
                          title: const Text('Cannot Delete Product'),
                          content: const Text(
                            'This product has existing sales or stock history, so it cannot be permanently deleted.\n\nYou can deactivate the product instead.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(errCtx),
                              child: const Text('OK'),
                            ),
                          ],
                        ),
                      );
                    }
                  } else {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Could not delete product. Please try again.'),
                        backgroundColor: AppColors.error,
                      ),
                    );
                  }
                }
              },
              child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = context.watch<ProductProvider>();
    final products = productProvider.filteredProducts;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Product Catalog'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => productProvider.loadProducts(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Register Product'),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ProductFormScreen(),
            ),
          );
        },
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search and Filter Bar
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              color: AppColors.white,
              child: Column(
                children: [
                  // Search Field
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => productProvider.setSearchQuery(val),
                    decoration: InputDecoration(
                      hintText: 'Search products by name, pack size, or code...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                productProvider.setSearchQuery('');
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  // Filter Chips: [Active] (default), [All], [Inactive]
                  Row(
                    children: [
                      _buildFilterChip(
                        label: 'Active (${productProvider.activeProductsCount})',
                        filter: ProductFilter.active,
                        current: productProvider.filter,
                        onSelected: () => productProvider.setFilter(ProductFilter.active),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _buildFilterChip(
                        label: 'All (${productProvider.totalProductsCount})',
                        filter: ProductFilter.all,
                        current: productProvider.filter,
                        onSelected: () => productProvider.setFilter(ProductFilter.all),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _buildFilterChip(
                        label: 'Inactive (${productProvider.inactiveProductsCount})',
                        filter: ProductFilter.inactive,
                        current: productProvider.filter,
                        onSelected: () => productProvider.setFilter(ProductFilter.inactive),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // Content List
            Expanded(
              child: Builder(
                builder: (context) {
                  if (productProvider.isLoading) {
                    return const AppLoading(message: 'Loading product catalog...');
                  }

                  if (productProvider.errorMessage != null) {
                    return AppErrorState(
                      title: 'Could not load products',
                      message: productProvider.errorMessage!,
                      onRetry: () => productProvider.loadProducts(),
                    );
                  }

                  if (products.isEmpty) {
                    return AppEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No products found',
                      message: _searchController.text.isNotEmpty
                          ? 'No products match "${_searchController.text}".'
                          : 'No products registered under this filter.',
                      actionText: 'Register Product',
                      onAction: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ProductFormScreen(),
                          ),
                        );
                      },
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () => productProvider.loadProducts(),
                    color: AppColors.primary,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        80, // Space for FAB
                      ),
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final product = products[index];
                        return ProductCard(
                          product: product,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ProductDetailsScreen(product: product),
                              ),
                            );
                          },
                          onEdit: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ProductFormScreen(product: product),
                              ),
                            );
                          },
                          onToggleStatus: () => _showToggleConfirmDialog(context, product),
                          onDelete: () => _showDeleteConfirmDialog(context, product),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required ProductFilter filter,
    required ProductFilter current,
    required VoidCallback onSelected,
  }) {
    final isSelected = filter == current;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onSelected(),
      selectedColor: AppColors.primaryLight,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected ? AppColors.primaryDark : AppColors.textSecondary,
      ),
      backgroundColor: AppColors.white,
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.border,
      ),
    );
  }
}
