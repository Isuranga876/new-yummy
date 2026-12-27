import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/cart_item.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/sale_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/product_quantity_dialog.dart';
import 'sale_success_screen.dart';
import 'select_shop_screen.dart';

/// Billing screen where a salesman selects items, reviews totals,
/// inputs amount received (Full / Partial / Credit), previews due amount,
/// and commits the sale atomically.
class CreateSaleScreen extends StatefulWidget {
  const CreateSaleScreen({super.key});

  @override
  State<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends State<CreateSaleScreen> {
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _customPaidController = TextEditingController();
  String _paymentMode = 'paid'; // 'paid', 'partial', 'credit'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProductProvider>().loadProducts();
    });
  }

  @override
  void dispose() {
    _notesController.dispose();
    _customPaidController.dispose();
    super.dispose();
  }

  void _showAddProductBottomSheet() {
    context.read<ProductProvider>().loadProducts();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) => _ProductPickerSheet(
        onProductSelected: (product, qty) {
          context.read<SaleProvider>().addToCart(product, quantity: qty);
        },
      ),
    );
  }

  Future<void> _submitSale() async {
    final saleProvider = context.read<SaleProvider>();
    if (saleProvider.selectedShop == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a shop first.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (saleProvider.cartItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one product to the bill.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_paymentMode == 'partial') {
      final input = _customPaidController.text.trim();
      if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(input)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a partial payment with up to two decimal places.')),
        );
        return;
      }
      saleProvider.setCustomPaidAmount(double.parse(input));
    } else {
      saleProvider.setPaymentStatus(_paymentMode);
    }
    saleProvider.setNotes(_notesController.text.trim());

    try {
      final saleId = await saleProvider.submitSale();

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => SaleSuccessScreen(saleId: saleId),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final saleProvider = context.watch<SaleProvider>();
    final shop = saleProvider.selectedShop;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Sale / New Bill'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            140, // Bottom padding for sticky action bar
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Shop Info Card with Shop ID & Outstanding Balance
              AppCard(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: AppRadius.radiusMd,
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: AppColors.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: shop != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.xs + 2,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.lightBackground,
                                        borderRadius: AppRadius.radiusSm,
                                        border: Border.all(color: AppColors.border),
                                      ),
                                      child: Text(
                                        shop.displayShopCode,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        shop.name,
                                        style: AppTextStyles.bodyBold.copyWith(fontSize: 15),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${shop.ownerName} • ${shop.phone}',
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  shop.locationSummary,
                                  style: AppTextStyles.caption.copyWith(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                if (shop.hasOutstandingDue) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Previous Due: ${shop.formattedOutstandingDue}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                ],
                              ],
                            )
                          : const Text(
                              'No Shop Selected',
                              style: AppTextStyles.bodyBold,
                            ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SelectShopScreen(),
                          ),
                        );
                      },
                      child: const Text('Change'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.lg),

              // 2. Bill Line Items Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Bill Items (${saleProvider.cartItems.length})',
                    style: AppTextStyles.heading3,
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                    label: const Text('+ Add Products'),
                    onPressed: _showAddProductBottomSheet,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              if (saleProvider.cartItems.isEmpty)
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: AppRadius.radiusMd,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.shopping_cart_outlined,
                        size: 48,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const Text(
                        'No products added yet',
                        style: AppTextStyles.bodyBold,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        'Tap "+ Add Products" to select items from central stock.',
                        style: AppTextStyles.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add Products'),
                        onPressed: _showAddProductBottomSheet,
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: saleProvider.cartItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final item = saleProvider.cartItems[index];
                    return _buildCartItemCard(item, saleProvider);
                  },
                ),

              const SizedBox(height: AppSpacing.lg),

              // 3. Payment Terms & Amount Received Section
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Payment Terms & Settlement',
                      style: AppTextStyles.heading3,
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Payment Mode Segmented Selector: Full Paid / Partial / Credit
                    Row(
                      children: [
                        Expanded(
                          child: _buildPaymentOptionTile(
                            label: 'Full Paid',
                            icon: Icons.check_circle_outline_rounded,
                            color: AppColors.success,
                            isSelected: _paymentMode == 'paid',
                            onTap: () {
                              setState(() => _paymentMode = 'paid');
                              saleProvider.setPaymentStatus('paid');
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: _buildPaymentOptionTile(
                            label: 'Partial',
                            icon: Icons.pie_chart_outline_rounded,
                            color: AppColors.info,
                            isSelected: _paymentMode == 'partial',
                            onTap: () {
                              setState(() => _paymentMode = 'partial');
                              saleProvider.setCustomPaidAmount(double.tryParse(_customPaidController.text.trim()) ?? 0);
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: _buildPaymentOptionTile(
                            label: 'Full Credit',
                            icon: Icons.access_time_rounded,
                            color: AppColors.warning,
                            isSelected: _paymentMode == 'credit',
                            onTap: () {
                              setState(() => _paymentMode = 'credit');
                              saleProvider.setPaymentStatus('credit');
                            },
                          ),
                        ),
                      ],
                    ),

                    // If Partial Mode: show numeric input for amount received
                    if (_paymentMode == 'partial') ...[
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        label: 'Amount Received Today (Rs.) *',
                        hint: 'e.g. 6000',
                        controller: _customPaidController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        prefixIcon: const Icon(Icons.currency_rupee_rounded),
                        onChanged: (val) {
                          final amt = double.tryParse(val.trim()) ?? 0.0;
                          saleProvider.setCustomPaidAmount(amt);
                        },
                      ),
                    ],

                    const SizedBox(height: AppSpacing.md),

                    // Live Payment Breakdown Summary Box
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.lightBackground,
                        borderRadius: AppRadius.radiusSm,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Bill Amount:', style: AppTextStyles.bodySmall),
                              Text(
                                saleProvider.formattedTotalAmount,
                                style: AppTextStyles.bodyBold,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Paid Today:', style: AppTextStyles.bodySmall),
                              Text(
                                saleProvider.formattedPaidAmount,
                                style: AppTextStyles.bodyBold.copyWith(color: AppColors.success),
                              ),
                            ],
                          ),
                          const Divider(height: AppSpacing.md),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Remaining Due Balance:',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                saleProvider.formattedDueAmount,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: saleProvider.dueAmount > 0 ? AppColors.warning : AppColors.success,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.md),

                    // Optional Notes
                    AppTextField(
                      label: 'Order Notes (Optional)',
                      hint: 'e.g. 2 boxes delivered, balance to be collected next week',
                      controller: _notesController,
                      maxLines: 2,
                      prefixIcon: const Icon(Icons.note_outlined),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),

      // Sticky Bottom Summary and Confirm Bar
      bottomSheet: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.white,
          boxShadow: [
            BoxShadow(
              color: AppColors.textPrimary.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, -4),
            ),
          ],
          border: const Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total (${saleProvider.totalItemsCount} units)',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      Text(
                        saleProvider.formattedTotalAmount,
                        style: AppTextStyles.heading2.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: 190,
                    child: AppButton(
                      text: 'Confirm Sale',
                      icon: Icons.check_rounded,
                      isLoading: saleProvider.isSubmitting,
                      onPressed: saleProvider.cartItems.isEmpty ? null : _submitSale,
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

  Widget _buildCartItemCard(CartItem item, SaleProvider provider) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayName,
                      style: AppTextStyles.bodyBold.copyWith(fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Unit: ${item.formattedUnitPrice} • Available: ${item.availableStock}',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 20),
                tooltip: 'Remove',
                onPressed: () => provider.removeFromCart(item.product.id),
              ),
            ],
          ),
          const Divider(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Quantity Counter Controls with Tap-to-Type support
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: AppRadius.radiusSm,
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      onPressed: () => provider.decrementQuantity(item.product.id),
                    ),
                    InkWell(
                      onTap: () async {
                        final newQty = await ProductQuantityDialog.show(
                          context,
                          product: item.product,
                          initialQuantity: item.quantity,
                          inCartQuantity: item.quantity,
                          isEditingCartItem: true,
                        );
                        if (newQty != null) {
                          provider.updateQuantity(item.product.id, newQty);
                        }
                      },
                      borderRadius: AppRadius.radiusSm,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.lightBackground,
                          borderRadius: AppRadius.radiusSm,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${item.quantity}',
                              style: AppTextStyles.bodyBold.copyWith(
                                color: AppColors.primary,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.edit_rounded,
                              size: 13,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      onPressed: item.quantity < item.availableStock
                          ? () => provider.incrementQuantity(item.product.id)
                          : null,
                    ),
                  ],
                ),
              ),

              // Subtotal
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('Subtotal', style: AppTextStyles.caption),
                  Text(
                    item.formattedSubtotal,
                    style: AppTextStyles.bodyBold.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentOptionTile({
    required String label,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.radiusMd,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.12) : AppColors.lightBackground,
          border: Border.all(
            color: isSelected ? color : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
          borderRadius: AppRadius.radiusMd,
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? color : AppColors.textMuted, size: 20),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? color : AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal bottom sheet allowing product search and stock addition.
class _ProductPickerSheet extends StatefulWidget {
  final Function(ProductModel product, int quantity) onProductSelected;

  const _ProductPickerSheet({required this.onProductSelected});

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = context.watch<ProductProvider>();
    final cartItems = context.watch<SaleProvider>().cartItems;

    var products = productProvider.products
        .where((p) => p.isActive && p.stockQuantity > 0)
        .toList();

    final q = _searchController.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      products = products.where((p) {
        final name = p.name.toLowerCase();
        final pack = p.packSize.toLowerCase();
        return name.contains(q) || pack.contains(q);
      }).toList();
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: AppSpacing.sm),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Select Products', style: AppTextStyles.heading3),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search products by name or pack size...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1),
          Expanded(
            child: products.isEmpty
                ? const Center(
                    child: Text(
                      'No available products with stock found.',
                      style: AppTextStyles.bodySmall,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: products.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      final existingCartItem = cartItems
                          .where((c) => c.product.id == product.id)
                          .firstOrNull;
                      final inCartQty = existingCartItem?.quantity ?? 0;

                      return AppCard(
                        child: InkWell(
                          borderRadius: AppRadius.radiusMd,
                          onTap: () async {
                            final chosenQty = await ProductQuantityDialog.show(
                              context,
                              product: product,
                              initialQuantity: 1,
                              inCartQuantity: inCartQty,
                              isEditingCartItem: false,
                            );
                            if (chosenQty != null && chosenQty > 0) {
                              widget.onProductSelected(product, chosenQty);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Added $chosenQty × ${product.name} (${product.packSize}) to bill'),
                                    duration: const Duration(milliseconds: 1200),
                                  ),
                                );
                              }
                            }
                          },
                          child: Row(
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
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${product.name} — ${product.packSize}',
                                      style: AppTextStyles.bodyBold,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Price: ${product.formattedPrice} • Stock: ${product.stockQuantity}',
                                      style: AppTextStyles.caption.copyWith(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    if (inCartQty > 0)
                                      Text(
                                        'Already in bill: $inCartQty units',
                                        style: AppTextStyles.caption.copyWith(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                    vertical: AppSpacing.xs,
                                  ),
                                  minimumSize: const Size(64, 36),
                                ),
                                onPressed: () async {
                                  final chosenQty = await ProductQuantityDialog.show(
                                    context,
                                    product: product,
                                    initialQuantity: 1,
                                    inCartQuantity: inCartQty,
                                    isEditingCartItem: false,
                                  );
                                  if (chosenQty != null && chosenQty > 0) {
                                    widget.onProductSelected(product, chosenQty);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Added $chosenQty × ${product.name} (${product.packSize}) to bill'),
                                          duration: const Duration(milliseconds: 1200),
                                        ),
                                      );
                                    }
                                  }
                                },
                                child: Text(inCartQty > 0 ? '+ Add More' : '+ Add'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
