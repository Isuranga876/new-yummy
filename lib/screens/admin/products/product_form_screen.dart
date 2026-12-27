import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_colors.dart';
import 'package:flutter/services.dart';

import 'unit_cost_field.dart';
import '../../../utils/app_spacing.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_text_field.dart';

/// Screen for Registering or Editing a Product Catalog SKU definition.
/// Stock is received and managed separately through Stock & Batch Management.
class ProductFormScreen extends StatefulWidget {
  final ProductModel? product;

  const ProductFormScreen({super.key, this.product});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _packSizeController;
  late TextEditingController _priceController;

  final _cost = TextEditingController();
  static const _packs = ['50g', '100g', '1000g', 'Custom grams'];
  late String _pack;
  bool _loadingCost = false;
  bool _costFailed = false;

  Future<void> _loadCost() async {
    setState(() {
      _loadingCost = true;
      _costFailed = false;
    });
    try {
      final value = await context.read<ProductProvider>().defaultCost(
        widget.product!.id,
      );
      if (mounted) _cost.text = value?.toStringAsFixed(2) ?? '';
    } catch (_) {
      if (mounted) setState(() => _costFailed = true);
    } finally {
      if (mounted) setState(() => _loadingCost = false);
    }
  }

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.product?.name ?? '');
    final old =
        widget.product?.packSize.toLowerCase().replaceAll(' ', '') ?? '50g';
    final pack = old == '1kg' ? '1000g' : old;
    _pack = _packs.contains(pack) ? pack : _packs.last;
    _packSizeController = TextEditingController(
      text: _pack == _packs.last && RegExp(r'^[1-9][0-9]*g$').hasMatch(pack)
          ? pack.substring(0, pack.length - 1)
          : '',
    );
    final price = widget.product?.price;
    _priceController = TextEditingController(
      text: price != null && price == price.truncate()
          ? price.toStringAsFixed(0)
          : '',
    );
    if (_isEditing) _loadCost();
  }

  @override
  void dispose() {
    _cost.dispose();
    _nameController.dispose();
    _packSizeController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final provider = context.read<ProductProvider>();
    final name = _nameController.text.trim();
    final packSize = _pack == _packs.last
        ? '${_packSizeController.text}g'
        : _pack;
    final defaultCost = double.parse(_cost.text.trim());
    final price = double.tryParse(_priceController.text.trim()) ?? 0.0;

    bool success;

    if (_isEditing) {
      success = await provider.updateProduct(
        id: widget.product!.id,
        name: name,
        packSize: packSize,
        price: price,
        defaultCost: defaultCost,
      );
    } else {
      success = await provider.addProduct(
        name: name,
        packSize: packSize,
        price: price,
        defaultCost: defaultCost,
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
                    prefixIcon: const Icon(
                      Icons.inventory_2_outlined,
                      size: 20,
                    ),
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

                  DropdownButtonFormField<String>(
                    initialValue: _pack,
                    decoration: const InputDecoration(
                      labelText: 'Pack size',
                      prefixIcon: Icon(Icons.straighten_rounded),
                    ),
                    items: _packs
                        .map(
                          (size) =>
                              DropdownMenuItem(value: size, child: Text(size)),
                        )
                        .toList(),
                    onChanged: (size) => setState(() => _pack = size!),
                  ),
                  if (_pack == _packs.last) ...[
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'Custom weight (grams)',
                      controller: _packSizeController,
                      hint: widget.product == null
                          ? 'e.g. 250'
                          : 'Previous pack: ${widget.product!.packSize}',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        TextInputFormatter.withFunction(
                          (old, next) =>
                              RegExp(r'^[0-9]{0,8}$').hasMatch(next.text)
                              ? next
                              : old,
                        ),
                      ],
                      validator: (v) =>
                          RegExp(r'^[1-9][0-9]{0,7}$').hasMatch(v ?? '')
                          ? null
                          : 'Enter positive whole grams',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Selling price',
                    hint: _isEditing
                        ? 'Previous price: ${widget.product!.formattedPrice}'
                        : '250',
                    controller: _priceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      TextInputFormatter.withFunction(
                        (old, next) => RegExp(r'^\d{0,8}$').hasMatch(next.text)
                            ? next
                            : old,
                      ),
                    ],
                    prefixIcon: const Center(
                      widthFactor: 1,
                      child: Text('Rs.'),
                    ),
                    suffixIcon: const Center(
                      widthFactor: 1,
                      child: Text('.00'),
                    ),
                    textInputAction: TextInputAction.next,
                    validator: (v) => RegExp(r'^\d{1,8}$').hasMatch(v ?? '')
                        ? null
                        : 'Enter a whole-rupee price',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_costFailed)
                    TextButton(
                      onPressed: _loadCost,
                      child: const Text(
                        'Could not load production cost. Retry',
                      ),
                    )
                  else
                    UnitCostField(
                      controller: _cost,
                      label: 'Default production cost per packet',
                      loading: _loadingCost,
                    ),
                  const SizedBox(height: AppSpacing.xl),

                  // Register / Update Button
                  AppButton(
                    text: _isEditing ? 'Update Product' : 'Register Product',
                    isLoading: isSaving,
                    onPressed: _loadingCost || _costFailed || isSaving
                        ? null
                        : _handleSave,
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
