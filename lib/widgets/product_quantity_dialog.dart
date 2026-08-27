import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/product.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';
import '../utils/app_spacing.dart';
import '../utils/app_text_styles.dart';
import 'app_button.dart';

/// Modal dialog enabling salesmen to directly type quantities,
/// use fast quick-add presets (+5, +10, +20, +50, +100, Max), or use +/- steppers
/// with real-time stock validation and subtotal calculation.
class ProductQuantityDialog extends StatefulWidget {
  final ProductModel product;
  final int initialQuantity;
  final int inCartQuantity;
  final bool isEditingCartItem;
  final ValueChanged<int> onConfirm;

  const ProductQuantityDialog({
    super.key,
    required this.product,
    this.initialQuantity = 1,
    this.inCartQuantity = 0,
    this.isEditingCartItem = false,
    required this.onConfirm,
  });

  /// Static helper to show this dialog cleanly anywhere
  static Future<int?> show(
    BuildContext context, {
    required ProductModel product,
    int initialQuantity = 1,
    int inCartQuantity = 0,
    bool isEditingCartItem = false,
  }) {
    return showDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ProductQuantityDialog(
        product: product,
        initialQuantity: initialQuantity,
        inCartQuantity: inCartQuantity,
        isEditingCartItem: isEditingCartItem,
        onConfirm: (qty) => Navigator.of(ctx).pop(qty),
      ),
    );
  }

  @override
  State<ProductQuantityDialog> createState() => _ProductQuantityDialogState();
}

class _ProductQuantityDialogState extends State<ProductQuantityDialog> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  int _currentQuantity = 1;
  String? _errorMessage;

  int get maxStock => widget.product.stockQuantity;

  @override
  void initState() {
    super.initState();
    _currentQuantity = widget.initialQuantity > 0 ? widget.initialQuantity : 1;
    if (_currentQuantity > maxStock && maxStock > 0) {
      _currentQuantity = maxStock;
    }
    _controller = TextEditingController(text: _currentQuantity.toString());
    _focusNode = FocusNode();

    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );

    _validateQuantity(_currentQuantity);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _validateQuantity(int val) {
    setState(() {
      if (val <= 0) {
        _errorMessage = 'Quantity must be at least 1';
      } else if (val > maxStock) {
        _errorMessage = 'Stock exceeded (Max: $maxStock)';
      } else {
        _errorMessage = null;
      }
    });
  }

  void _updateQuantity(int newQty) {
    int clamped = newQty;
    if (clamped < 1) clamped = 1;
    if (clamped > maxStock && maxStock > 0) clamped = maxStock;

    setState(() {
      _currentQuantity = clamped;
      _controller.text = clamped.toString();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
    _validateQuantity(clamped);
  }

  void _increment() {
    if (_currentQuantity < maxStock) {
      _updateQuantity(_currentQuantity + 1);
    }
  }

  void _decrement() {
    if (_currentQuantity > 1) {
      _updateQuantity(_currentQuantity - 1);
    }
  }

  void _addPreset(int amount) {
    _updateQuantity(_currentQuantity + amount);
  }

  void _setExact(int amount) {
    _updateQuantity(amount);
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = widget.product.price * _currentQuantity;
    final isConfirmDisabled = _errorMessage != null || _currentQuantity <= 0 || _currentQuantity > maxStock;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusLg),
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.lg),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Header: Product Info & Close
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: AppRadius.radiusMd,
                    ),
                    child: const Icon(
                      Icons.inventory_2_rounded,
                      color: AppColors.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.product.name} — ${widget.product.packSize}',
                          style: AppTextStyles.heading3,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Unit Price: ${widget.product.formattedPrice}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.inventory_rounded,
                              size: 13,
                              color: maxStock > 10 ? AppColors.success : AppColors.warning,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Available Stock: $maxStock units',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: maxStock > 10 ? AppColors.success : AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                        if (widget.inCartQuantity > 0 && !widget.isEditingCartItem) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Already in bill: ${widget.inCartQuantity} units',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.lg),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.lg),

              // 2. Quantity Input with +/- Stepper
              Center(
                child: Text(
                  'Enter Quantity',
                  style: AppTextStyles.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Minus Button
                  InkWell(
                    onTap: _currentQuantity > 1 ? _decrement : null,
                    borderRadius: AppRadius.radiusMd,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _currentQuantity > 1 ? AppColors.lightBackground : AppColors.disabledBackground,
                        borderRadius: AppRadius.radiusMd,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Icon(
                        Icons.remove_rounded,
                        color: _currentQuantity > 1 ? AppColors.textPrimary : AppColors.disabledText,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),

                  // Large Numeric Input Field
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      autofocus: true,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                          horizontal: AppSpacing.xs,
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.white,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.radiusMd,
                          borderSide: BorderSide(
                            color: _errorMessage != null ? AppColors.error : AppColors.primary,
                            width: 1.5,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.radiusMd,
                          borderSide: BorderSide(
                            color: _errorMessage != null ? AppColors.error : AppColors.primary,
                            width: 2.0,
                          ),
                        ),
                      ),
                      onChanged: (val) {
                        final parsed = int.tryParse(val.trim()) ?? 0;
                        setState(() {
                          _currentQuantity = parsed;
                        });
                        _validateQuantity(parsed);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),

                  // Plus Button
                  InkWell(
                    onTap: _currentQuantity < maxStock ? _increment : null,
                    borderRadius: AppRadius.radiusMd,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _currentQuantity < maxStock ? AppColors.primary : AppColors.disabledBackground,
                        borderRadius: AppRadius.radiusMd,
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: _currentQuantity < maxStock ? AppColors.white : AppColors.disabledText,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: AppSpacing.md),

              // 3. Quick Presets / Shortcuts
              Text(
                'Quick Add Presets:',
                style: AppTextStyles.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildPresetChip('+5', () => _addPreset(5)),
                  _buildPresetChip('+10', () => _addPreset(10)),
                  _buildPresetChip('+20', () => _addPreset(20)),
                  _buildPresetChip('+50', () => _addPreset(50)),
                  _buildPresetChip('+100', () => _addPreset(100)),
                  _buildPresetChip(
                    'Max ($maxStock)',
                    () => _setExact(maxStock),
                    isHighlight: true,
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.lg),

              // 4. Real-time Calculation Card
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.mdSm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.lightBackground,
                  borderRadius: AppRadius.radiusMd,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Calculated Subtotal',
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                        Text(
                          '$_currentQuantity × ${widget.product.formattedPrice}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${AppConstants.currency} ${subtotal.toStringAsFixed(2)}',
                      style: AppTextStyles.heading3.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.lg),

              // 5. Action Buttons: Cancel / Add to Bill
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: AppSpacing.mdSm),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.radiusMd,
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      text: widget.isEditingCartItem ? 'Update Quantity' : 'Add to Bill',
                      icon: widget.isEditingCartItem ? Icons.check_rounded : Icons.add_shopping_cart_rounded,
                      onPressed: isConfirmDisabled ? null : () => widget.onConfirm(_currentQuantity),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPresetChip(String label, VoidCallback onTap, {bool isHighlight = false}) {
    return ActionChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: isHighlight ? AppColors.primaryDark : AppColors.textSecondary,
        ),
      ),
      backgroundColor: isHighlight ? AppColors.primaryLight : AppColors.lightBackground,
      side: BorderSide(
        color: isHighlight ? AppColors.primary : AppColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusSm),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      onPressed: onTap,
    );
  }
}
