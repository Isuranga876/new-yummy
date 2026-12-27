import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../../models/product_batch.dart';
import '../../../services/stock_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_loading.dart';
import '../stock/add_stock_batch_screen.dart';
import '../stock/batch_details_screen.dart';
import 'product_form_screen.dart';
import 'product_profit_screen.dart';

/// Screen displaying complete details for a product catalog SKU,
/// including its permanent UUID, price, and associated inventory batches.
class ProductDetailsScreen extends StatefulWidget {
  final ProductModel product;

  const ProductDetailsScreen({
    super.key,
    required this.product,
  });

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final StockService _stockService = StockService();
  List<ProductBatchModel> _productBatches = [];
  bool _isLoading = true;
  String? _errorMessage;

  late ProductModel _currentProduct;

  @override
  void initState() {
    super.initState();
    _currentProduct = widget.product;
    _loadProductBatches();
  }

  Future<void> _loadProductBatches() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final batches = await _stockService.getBatchesForProduct(_currentProduct.id);
      if (mounted) {
        setState(() {
          _productBatches = batches;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  int get _totalAvailableStock =>
      _productBatches.fold(0, (sum, b) => sum + b.currentQuantity);

  Future<void> _handleEditProduct() async {
    final updatedProduct = await Navigator.push<ProductModel?>(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(product: _currentProduct),
      ),
    );
    if (!mounted) return;
    if (updatedProduct != null) {
      setState(() {
        _currentProduct = updatedProduct;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentProduct.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Product',
            onPressed: _handleEditProduct,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadProductBatches,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Product SKU Overview Card
                AppCard(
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
                                  _currentProduct.name,
                                  style: AppTextStyles.heading2,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Pack Size: ${_currentProduct.packSize}',
                                  style: AppTextStyles.bodySmall,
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
                              color: _currentProduct.isActive
                                  ? AppColors.successLight
                                  : AppColors.disabledBackground,
                              borderRadius: AppRadius.radiusSm,
                            ),
                            child: Text(
                              _currentProduct.isActive ? 'Active' : 'Inactive',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _currentProduct.isActive
                                    ? AppColors.success
                                    : AppColors.disabledText,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const Divider(height: AppSpacing.lg),

                      // Metrics: Product Code, Price, Available Stock
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Product Code', style: AppTextStyles.caption),
                              const SizedBox(height: 2),
                              Text(
                                _currentProduct.productCode.isNotEmpty
                                    ? _currentProduct.productCode
                                    : 'N/A',
                                style: AppTextStyles.heading3.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Selling Price', style: AppTextStyles.caption),
                              const SizedBox(height: 2),
                              Text(
                                _currentProduct.formattedPrice,
                                style: AppTextStyles.heading3.copyWith(
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Available Stock', style: AppTextStyles.caption),
                              const SizedBox(height: 2),
                              Text(
                                '$_totalAvailableStock units',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: _totalAvailableStock == 0
                                      ? AppColors.disabledText
                                      : AppColors.success,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const Divider(height: AppSpacing.lg),

                      // System Product UUID (Reference)
                      Text(
                        'Product UUID: ${_currentProduct.id}',
                        style: AppTextStyles.caption.copyWith(fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                OutlinedButton.icon(
                  icon: const Icon(Icons.insights_rounded),
                  label: const Text('Production costs & gross profit'),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => ProductProfitScreen(product: _currentProduct),
                  )),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Receive Stock Batch Action Button
                AppButton(
                  text: 'Receive Stock Batch',
                  icon: Icons.add_box_rounded,
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            AddStockBatchScreen(preselectedProduct: _currentProduct),
                      ),
                    );
                    _loadProductBatches();
                  },
                ),

                const SizedBox(height: AppSpacing.xl),

                // Section: Batches Received for this Product
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Received Batches',
                      style: AppTextStyles.heading3,
                    ),
                    Text(
                      '${_productBatches.length} Batches',
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                if (_isLoading)
                  const AppLoading(message: 'Loading batches...')
                else if (_errorMessage != null)
                  Center(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  )
                else if (_productBatches.isEmpty)
                  AppEmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: 'No stock batches received',
                    message:
                        'This product has no inventory yet. Tap "Receive Stock Batch" to add stock.',
                    actionText: 'Receive Batch',
                    onAction: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              AddStockBatchScreen(preselectedProduct: _currentProduct),
                        ),
                      );
                      _loadProductBatches();
                    },
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _productBatches.length,
                    itemBuilder: (context, index) {
                      final batch = _productBatches[index];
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
                                Icons.qr_code_rounded,
                                color: batch.isDepleted
                                    ? AppColors.disabledText
                                    : AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Batch #${batch.batchNumber}',
                                    style: AppTextStyles.bodyBold,
                                  ),
                                  Text(
                                    'Initial: ${batch.initialQuantity} • Sold: ${batch.soldQuantity}',
                                    style: AppTextStyles.caption,
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${batch.currentQuantity} left',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: batch.isDepleted
                                        ? AppColors.disabledText
                                        : AppColors.success,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Details >',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
