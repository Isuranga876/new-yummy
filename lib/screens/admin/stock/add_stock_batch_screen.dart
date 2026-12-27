import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product.dart';

import '../products/unit_cost_field.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/stock_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_text_field.dart';

/// Screen for Receiving a new Factory Stock Batch for a product.
class AddStockBatchScreen extends StatefulWidget {
  final ProductModel? preselectedProduct;

  const AddStockBatchScreen({super.key, this.preselectedProduct});

  @override
  State<AddStockBatchScreen> createState() => _AddStockBatchScreenState();
}

class _AddStockBatchScreenState extends State<AddStockBatchScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _cost = TextEditingController();
  int _selection = 0;
  final _notesController = TextEditingController();

  ProductModel? _selectedProduct;
  final _batch = TextEditingController();
  bool _loadingCost = false;

  @override
  void initState() {
    super.initState();
    _selectedProduct = widget.preselectedProduct;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<ProductProvider>().products.isEmpty) {
        context.read<ProductProvider>().loadProducts();
      }
      if (_selectedProduct != null) {
        _loadDefaultCost(_selectedProduct!.id);
      }
    });
  }

  Future<void> _loadDefaultCost(String productId) async {
    final selection = ++_selection;
    _cost.clear();
    setState(() {
      _loadingCost = true;
    });

    try {
      final suggestion = await context.read<ProductProvider>().defaultCost(
        productId,
      );
      if (mounted && selection == _selection) {
        _cost.text = suggestion?.toStringAsFixed(2) ?? '';
      }
    } catch (_) {
      if (mounted && selection == _selection) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Default cost unavailable. Enter the actual cost manually.',
            ),
          ),
        );
      }
    }
    if (mounted && selection == _selection) {
      setState(() {
        _loadingCost = false;
      });
    }
  }

  @override
  void dispose() {
    _batch.dispose();
    _cost.dispose();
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
    if (stockProvider.isSaving) return;
    final batchNum = _batch.text.trim();

    final success = await stockProvider.addStockBatch(
      productId: _selectedProduct!.id,
      batchNumber: batchNum,
      quantity: quantity,
      unitCost: double.parse(_cost.text.trim()),
      notes: notes.isEmpty ? null : notes,
    );

    if (mounted) {
      if (success) {
        // Also refresh product catalog to update cached stock aggregates
        context.read<ProductProvider>().loadProducts();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Batch #$batchNum received successfully.'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              stockProvider.errorMessage ?? 'Failed to receive batch.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = context
        .watch<ProductProvider>()
        .products
        .where((p) => p.isActive)
        .toList();
    final isSaving = context.watch<StockProvider>().isSaving;

    return Scaffold(
      appBar: AppBar(title: const Text('Receive Stock Batch')),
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
                    'Enter the batch number printed on the packets and confirm the production cost.',
                    style: AppTextStyles.bodySmall,
                  ),
                  const Divider(height: AppSpacing.lg),

                  // Product Selector Dropdown
                  DropdownButtonFormField<String>(
                    initialValue:
                        products.any((p) => p.id == _selectedProduct?.id)
                        ? _selectedProduct?.id
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Select Product',
                      prefixIcon: const Icon(
                        Icons.inventory_2_outlined,
                        size: 20,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.radiusMd,
                      ),
                    ),
                    items: products.map((product) {
                      return DropdownMenuItem<String>(
                        value: product.id,
                        child: Text('${product.name} — ${product.packSize}'),
                      );
                    }).toList(),
                    onChanged: (id) {
                      final product = id == null
                          ? null
                          : products.firstWhere((p) => p.id == id);
                      setState(() {
                        _selectedProduct = product;
                      });
                      if (product != null) {
                        _loadDefaultCost(product.id);
                      }
                    },
                    validator: (val) =>
                        val == null ? 'Please select a product' : null,
                  ),

                  const SizedBox(height: AppSpacing.md),

                  AppTextField(
                    label: 'Batch number',
                    controller: _batch,
                    hint: 'e.g. TEA-001',
                    prefixIcon: const Icon(Icons.tag_rounded),
                    textInputAction: TextInputAction.next,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter the production batch number'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  // Quantity Received
                  AppTextField(
                    label: 'Produced quantity (packets)',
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

                  UnitCostField(
                    controller: _cost,
                    label: 'Actual production cost per packet',
                    loading: _loadingCost,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  // Notes
                  AppTextField(
                    label: 'Batch Notes / Production Info (Optional)',
                    hint: 'Shared notes. Keep costs out of this field.',
                    controller: _notesController,
                    maxLines: 2,
                    prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                    textInputAction: TextInputAction.done,
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  // Submit Button
                  AppButton(
                    text: 'Receive & Add Stock',
                    isLoading: isSaving,
                    onPressed: isSaving || _loadingCost ? null : _handleSubmit,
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
