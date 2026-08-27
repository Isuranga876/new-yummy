import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/stock_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_text_field.dart';

/// Screen for Receiving a new Factory Stock Batch for a product.
/// Batch numbers are strictly auto-generated per product.
class AddStockBatchScreen extends StatefulWidget {
  final ProductModel? preselectedProduct;

  const AddStockBatchScreen({
    super.key,
    this.preselectedProduct,
  });

  @override
  State<AddStockBatchScreen> createState() => _AddStockBatchScreenState();
}

class _AddStockBatchScreenState extends State<AddStockBatchScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _notesController = TextEditingController();

  ProductModel? _selectedProduct;
  int? _nextBatchNumber;
  bool _isLoadingBatchNum = false;

  @override
  void initState() {
    super.initState();
    _selectedProduct = widget.preselectedProduct;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<ProductProvider>().products.isEmpty) {
        context.read<ProductProvider>().loadProducts();
      }
      if (_selectedProduct != null) {
        _fetchNextBatchNumber(_selectedProduct!.id);
      }
    });
  }

  Future<void> _fetchNextBatchNumber(String productId) async {
    setState(() {
      _isLoadingBatchNum = true;
    });

    final nextNum = await context.read<StockProvider>().getNextBatchNumber(productId);

    if (mounted) {
      setState(() {
        _nextBatchNumber = nextNum;
        _isLoadingBatchNum = false;
      });
    }
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a product.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final stockProvider = context.read<StockProvider>();
    final quantity = int.tryParse(_quantityController.text.trim()) ?? 0;
    final notes = _notesController.text.trim();
    final batchNum = _nextBatchNumber ?? 1;

    final success = await stockProvider.addStockBatch(
      productId: _selectedProduct!.id,
      quantity: quantity,
      notes: notes.isEmpty ? null : notes,
    );

    if (mounted) {
      if (success) {
        // Also refresh product catalog to update cached stock aggregates
        context.read<ProductProvider>().loadProducts();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Batch #$batchNum received successfully.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(stockProvider.errorMessage ?? 'Failed to receive batch.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = context.watch<ProductProvider>().products.where((p) => p.isActive).toList();
    final isSaving = context.watch<StockProvider>().isSaving;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receive Stock Batch'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Form(
            key: _formKey,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Batch Stock Receiving',
                    style: AppTextStyles.heading2,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Incoming stock is automatically assigned to the next sequential batch for that specific product SKU.',
                    style: AppTextStyles.bodySmall,
                  ),
                  const Divider(height: AppSpacing.lg),

                  // Product Selector Dropdown
                  DropdownButtonFormField<ProductModel>(
                    initialValue: _selectedProduct,
                    decoration: InputDecoration(
                      labelText: 'Select Product',
                      prefixIcon: const Icon(Icons.inventory_2_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: AppRadius.radiusMd),
                    ),
                    items: products.map((product) {
                      return DropdownMenuItem<ProductModel>(
                        value: product,
                        child: Text('${product.name} — ${product.packSize}'),
                      );
                    }).toList(),
                    onChanged: (product) {
                      setState(() {
                        _selectedProduct = product;
                      });
                      if (product != null) {
                        _fetchNextBatchNumber(product.id);
                      }
                    },
                    validator: (val) => val == null ? 'Please select a product' : null,
                  ),

                  const SizedBox(height: AppSpacing.md),

                  // Read-Only Next Batch Number Card
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: AppRadius.radiusMd,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.tag_rounded, color: AppColors.primary, size: 22),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Next Batch Number',
                                style: AppTextStyles.caption,
                              ),
                              const SizedBox(height: 2),
                              if (_isLoadingBatchNum)
                                const SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else
                                Text(
                                  _selectedProduct != null
                                      ? '#${_nextBatchNumber ?? 1}'
                                      : 'Select a product',
                                  style: AppTextStyles.heading3.copyWith(
                                    color: _selectedProduct != null
                                        ? AppColors.primaryDark
                                        : AppColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: AppRadius.radiusSm,
                          ),
                          child: const Text(
                            'AUTO',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.md),

                  // Quantity Received
                  AppTextField(
                    label: 'Quantity Received (Units)',
                    hint: 'e.g. 1000',
                    controller: _quantityController,
                    keyboardType: TextInputType.number,
                    prefixIcon: const Icon(Icons.add_box_outlined, size: 20),
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Quantity is required';
                      }
                      final val = int.tryParse(value.trim());
                      if (val == null || val <= 0) {
                        return 'Please enter a positive integer';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: AppSpacing.md),

                  // Notes
                  AppTextField(
                    label: 'Batch Notes / Production Info (Optional)',
                    hint: 'e.g. Factory Batch Run 01',
                    controller: _notesController,
                    maxLines: 2,
                    prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                    textInputAction: TextInputAction.done,
                  ),

                  if (_selectedProduct != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.infoLight,
                        borderRadius: AppRadius.radiusSm,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.info),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              'New Batch #${_nextBatchNumber ?? 1} will be created for ${_selectedProduct!.name} — ${_selectedProduct!.packSize}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.info,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.xl),

                  // Submit Button
                  AppButton(
                    text: 'Receive & Add Stock',
                    isLoading: isSaving,
                    onPressed: _handleSubmit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
