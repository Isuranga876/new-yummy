import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/app_spacing.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_text_field.dart';

/// Screen for Registering or Editing a Product Catalog SKU definition.
/// Stock is received and managed separately through Stock & Batch Management.
class ProductFormScreen extends StatefulWidget {
  final ProductModel? product;

  const ProductFormScreen({
    super.key,
    this.product,
  });

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _packSizeController;
  late TextEditingController _priceController;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.product?.name ?? '');
    _packSizeController = TextEditingController(text: widget.product?.packSize ?? '');
    _priceController = TextEditingController(
      text: widget.product != null ? widget.product!.price.toStringAsFixed(2) : '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _packSizeController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final provider = context.read<ProductProvider>();
    final name = _nameController.text.trim();
    final packSize = _packSizeController.text.trim();
    final price = double.tryParse(_priceController.text.trim()) ?? 0.0;

    bool success;

    if (_isEditing) {
      success = await provider.updateProduct(
        id: widget.product!.id,
        name: name,
        packSize: packSize,
        price: price,
      );
    } else {
      success = await provider.addProduct(
        name: name,
        packSize: packSize,
        price: price,
      );
    }

    if (mounted) {
      if (success) {
        final resultProduct = widget.product?.copyWith(
          name: name,
          packSize: packSize,
          price: price,
        );
        Navigator.pop(context, resultProduct);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Product updated successfully.'
                  : 'Product "$name ($packSize)" registered successfully with 0 stock.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.operationError ?? 'Operation failed.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = context.watch<ProductProvider>().isSaving;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Product' : 'Register New Product'),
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
                  // Product Name
                  AppTextField(
                    label: 'Product Name',
                    hint: 'e.g. Pure Ceylon Tea, Murukku Byte',
                    controller: _nameController,
                    prefixIcon: const Icon(Icons.inventory_2_outlined, size: 20),
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Product name is required';
                      }
                      if (value.trim().length > 100) {
                        return 'Name must be 100 characters or less';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Pack Size
                  AppTextField(
                    label: 'Pack Size / Variant',
                    hint: 'e.g. 50g, 100g, 200g, Byte 1',
                    controller: _packSizeController,
                    prefixIcon: const Icon(Icons.straighten_rounded, size: 20),
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Pack size is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Selling Price
                  AppTextField(
                    label: 'Selling Price (${AppConstants.currency})',
                    hint: 'e.g. 250.00',
                    controller: _priceController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                    textInputAction: TextInputAction.done,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Selling price is required';
                      }
                      final val = double.tryParse(value.trim());
                      if (val == null || val < 0) {
                        return 'Please enter a valid positive price';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  // Register / Update Button
                  AppButton(
                    text: _isEditing ? 'Update Product' : 'Register Product',
                    isLoading: isSaving,
                    onPressed: _handleSave,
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
