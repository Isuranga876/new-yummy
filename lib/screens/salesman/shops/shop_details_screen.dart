import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../models/shop_payment.dart';
import '../../../providers/sale_provider.dart';
import '../../../providers/shop_provider.dart';
import '../../../services/shop_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_loading.dart';
import '../../../widgets/app_text_field.dart';
import '../sales/bill_screen.dart';
import '../sales/create_sale_screen.dart';

/// Comprehensive Shop Details Screen with Shop Code, Outstanding Due Tracking,
/// Due Collection action modal, and Dual History (Sales Orders & Payments/Collections).
class ShopDetailsScreen extends StatefulWidget {
  final ShopModel shop;

  const ShopDetailsScreen({super.key, required this.shop});

  @override
  State<ShopDetailsScreen> createState() => _ShopDetailsScreenState();
}

class _ShopDetailsScreenState extends State<ShopDetailsScreen>
    with SingleTickerProviderStateMixin {
  final ShopService _shopService = ShopService();

  late TabController _tabController;
  late ShopModel _currentShop;

  List<SaleModel> _shopSales = [];
  List<ShopPaymentModel> _shopPayments = [];
  Map<String, dynamic>? _pendingCollection;
  String? _loadError;
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _currentShop = widget.shop;
    _tabController = TabController(length: 2, vsync: this);
    _loadShopData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadShopData() async {
    setState(() => _isLoadingHistory = true);
    try {
      final pending = await _shopService.pendingCollection(_currentShop.id);
      final updatedShop = await _shopService.getShopById(_currentShop.id);
      if (updatedShop == null) throw StateError("Shop unavailable");
      final sales = await _shopService.getShopSales(_currentShop.id);
      final payments = await _shopService.getShopPayments(_currentShop.id);

      if (mounted) {
        setState(() {
          _pendingCollection = pending;
          _loadError = null;
          _currentShop = updatedShop;
          _shopSales = sales;
          _shopPayments = payments;
          _isLoadingHistory = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoadingHistory = false;
          _loadError = error.toString();
        });
      }
    }
  }

  void _showCollectDueDialog() {
    final pending = _pendingCollection;
    final amountController = TextEditingController(
      text: pending?["p_amount"]?.toString(),
    );
    final notesController = TextEditingController(
      text: pending?["p_notes"] as String?,
    );
    final formKey = GlobalKey<FormState>();
    bool isCollecting = false;
    final retryError = pending == null
        ? null
        : "Unconfirmed payment. Retry to complete it or retrieve its receipt.";
    final requestId =
        pending?["p_request_id"] as String? ?? ShopService.newRequestId();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setModalState) {
          return PopScope(
            canPop: !isCollecting,
            child: AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.payments_rounded, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  const Text('Collect Due Payment'),
                ],
              ),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Shop: ${_currentShop.name} (${_currentShop.displayShopCode})',
                        style: AppTextStyles.bodyBold,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Current Outstanding: ${_currentShop.formattedOutstandingDue}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.warning,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      if (retryError != null)
                        Text(
                          retryError,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      AppTextField(
                        readOnly: pending != null || isCollecting,
                        label: 'Payment Amount (Rs.) *',
                        hint: 'e.g. 2000',
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        prefixIcon: const Icon(Icons.currency_rupee_rounded),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Enter payment amount';
                          }
                          final amt = double.tryParse(val.trim());
                          if (amt == null || !ShopService.validAmount(amt)) {
                            return 'Enter a valid positive amount';
                          }
                          if (pending == null &&
                              amt > _currentShop.outstandingDue) {
                            return 'Cannot exceed outstanding due (${_currentShop.formattedOutstandingDue})';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      AppTextField(
                        readOnly: pending != null || isCollecting,
                        label: 'Collection Notes (Optional)',
                        hint: 'e.g. Paid in cash by shop owner',
                        controller: notesController,
                        prefixIcon: const Icon(Icons.note_outlined),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isCollecting
                      ? null
                      : () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isCollecting
                      ? null
                      : () async {
                          if (isCollecting ||
                              !formKey.currentState!.validate()) {
                            return;
                          }
                          setModalState(() => isCollecting = true);

                          final amt = double.parse(
                            amountController.text.trim(),
                          );
                          final notes = notesController.text.trim();
                          final scaffoldMessenger = ScaffoldMessenger.of(
                            context,
                          );
                          final shopProv = context.read<ShopProvider>();
                          final navigator = Navigator.of(dialogCtx);

                          try {
                            final remaining = await shopProv.collectDue(
                              requestId: requestId,
                              shopId: _currentShop.id,
                              amount: amt,
                              notes: notes.isNotEmpty ? notes : null,
                            );

                            if (!mounted || !dialogCtx.mounted) return;
                            _currentShop = _currentShop.copyWith(
                              outstandingDue: remaining,
                            );
                            navigator.pop();
                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Successfully collected Rs. ${amt.toStringAsFixed(2)}!',
                                ),
                                backgroundColor: AppColors.success,
                              ),
                            );
                            if (mounted) {
                              _loadShopData();
                            }
                          } catch (e) {
                            if (!dialogCtx.mounted) return;
                            navigator.pop();
                            if (mounted) _loadShopData();
                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  '$e Check payment history before retrying.',
                                ),
                                backgroundColor: AppColors.error,
                              ),
                            );
                          }
                        },
                  child: isCollecting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.white,
                          ),
                        )
                      : const Text('Confirm Payment'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = _currentShop;

    return Scaffold(
      appBar: AppBar(
        title: Text(shop.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadShopData,
          ),
        ],
      ),
      body: _loadError != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_loadError!),
                  TextButton(
                    onPressed: _isLoadingHistory ? null : _loadShopData,
                    child: const Text("Retry"),
                  ),
                ],
              ),
            )
          : SafeArea(
              child: NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Shop Header Card with Shop Code
                            AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(
                                          AppSpacing.md,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryLight,
                                          borderRadius: AppRadius.radiusMd,
                                        ),
                                        child: const Icon(
                                          Icons.storefront_rounded,
                                          color: AppColors.primary,
                                          size: 32,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal:
                                                        AppSpacing.xs + 2,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    AppColors.lightBackground,
                                                borderRadius:
                                                    AppRadius.radiusSm,
                                                border: Border.all(
                                                  color: AppColors.border,
                                                ),
                                              ),
                                              child: Text(
                                                shop.displayShopCode,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              shop.name,
                                              style: AppTextStyles.heading2,
                                            ),
                                            Text(
                                              'Owner: ${shop.ownerName}',
                                              style: AppTextStyles.body
                                                  .copyWith(
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: AppSpacing.lg),

                                  // Phone & Copy
                                  _buildInfoRow(
                                    icon: Icons.phone_rounded,
                                    label: 'Contact Number',
                                    value: shop.phone,
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 18,
                                      ),
                                      tooltip: 'Copy Phone',
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: shop.phone),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Phone copied to clipboard',
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),

                                  // Region
                                  _buildInfoRow(
                                    icon: Icons.map_rounded,
                                    label: 'Location',
                                    value:
                                        '${shop.city}, ${shop.district} (${shop.province} Province)',
                                  ),
                                  const SizedBox(height: AppSpacing.sm),

                                  // Address
                                  _buildInfoRow(
                                    icon: Icons.location_on_rounded,
                                    label: 'Street Address',
                                    value: shop.address,
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: AppSpacing.md),

                            // Outstanding Due Balance Card
                            AppCard(
                              color: shop.hasOutstandingDue
                                  ? AppColors.warningLight
                                  : AppColors.successLight,
                              borderColor:
                                  (shop.hasOutstandingDue
                                          ? AppColors.warning
                                          : AppColors.success)
                                      .withValues(alpha: 0.3),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.md,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (shop.hasOutstandingDue
                                                  ? AppColors.warning
                                                  : AppColors.success)
                                              .withValues(alpha: 0.2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      shop.hasOutstandingDue
                                          ? Icons.warning_amber_rounded
                                          : Icons.check_circle_outline_rounded,
                                      color: shop.hasOutstandingDue
                                          ? AppColors.warning
                                          : AppColors.success,
                                      size: 28,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Outstanding Balance',
                                          style: AppTextStyles.caption.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: shop.hasOutstandingDue
                                                ? AppColors.warning
                                                : AppColors.success,
                                          ),
                                        ),
                                        Text(
                                          shop.formattedOutstandingDue,
                                          style: AppTextStyles.heading2
                                              .copyWith(
                                                color: shop.hasOutstandingDue
                                                    ? AppColors.warning
                                                    : AppColors.success,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (shop.hasOutstandingDue ||
                                      _pendingCollection != null)
                                    ElevatedButton.icon(
                                      icon: const Icon(
                                        Icons.payment_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        _pendingCollection == null
                                            ? 'Collect Due'
                                            : 'Retry Payment',
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.warning,
                                        foregroundColor: AppColors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.md,
                                          vertical: AppSpacing.xs,
                                        ),
                                      ),
                                      onPressed: _isLoadingHistory
                                          ? null
                                          : _showCollectDueDialog,
                                    ),
                                ],
                              ),
                            ),

                            const SizedBox(height: AppSpacing.md),

                            // Action Button: Create Sale
                            AppButton(
                              text: 'Create Sale for ${shop.name}',
                              icon: Icons.add_shopping_cart_rounded,
                              onPressed: () {
                                context.read<SaleProvider>().clearCart();
                                context.read<SaleProvider>().selectShop(shop);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const CreateSaleScreen(),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Tab Bar Header
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SliverAppBarDelegate(
                        TabBar(
                          controller: _tabController,
                          labelColor: AppColors.primary,
                          unselectedLabelColor: AppColors.textMuted,
                          indicatorColor: AppColors.primary,
                          indicatorWeight: 3,
                          tabs: [
                            Tab(text: 'Sales Invoices (${_shopSales.length})'),
                            Tab(
                              text: 'Payment Ledger (${_shopPayments.length})',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ];
                },
                body: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Sales Invoices
                    _buildSalesTab(),

                    // Tab 2: Payments & Collections History
                    _buildPaymentsTab(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSalesTab() {
    if (_isLoadingHistory) {
      return const AppLoading(message: 'Loading sales history...');
    }

    if (_shopSales.isEmpty) {
      return const Center(
        child: Text(
          'No sales invoices recorded for this shop yet.',
          style: AppTextStyles.bodySmall,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _shopSales.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final sale = _shopSales[index];
        final shortInvoiceId = sale.id.length > 8
            ? sale.id.substring(0, 8).toUpperCase()
            : sale.id;
        final dateStr = sale.createdAt != null
            ? '${sale.createdAt!.day}/${sale.createdAt!.month}/${sale.createdAt!.year} at ${sale.createdAt!.hour.toString().padLeft(2, '0')}:${sale.createdAt!.minute.toString().padLeft(2, '0')}'
            : 'Recent';

        return AppCard(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => BillScreen(saleId: sale.id)),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '#$shortInvoiceId • $dateStr',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  _buildPaymentBadge(sale.paymentStatus),
                ],
              ),
              const Divider(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total: ${sale.formattedTotal}',
                        style: AppTextStyles.bodyBold,
                      ),
                      Text(
                        'Paid: ${sale.formattedPaid}  •  Due: ${sale.formattedDue}',
                        style: AppTextStyles.caption.copyWith(
                          color: sale.dueAmount > 0
                              ? AppColors.warning
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        '${sale.totalItemsCount} items',
                        style: AppTextStyles.caption,
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ],
              ),
              if (sale.salesmanName != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Salesman: ${sale.salesmanName}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaymentsTab() {
    if (_isLoadingHistory) {
      return const AppLoading(message: 'Loading payment ledger...');
    }

    if (_shopPayments.isEmpty) {
      return const Center(
        child: Text(
          'No payment collections recorded for this shop yet.',
          style: AppTextStyles.bodySmall,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _shopPayments.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final payment = _shopPayments[index];
        final dateStr = payment.createdAt != null
            ? '${payment.createdAt!.day}/${payment.createdAt!.month}/${payment.createdAt!.year}  ${payment.createdAt!.hour.toString().padLeft(2, '0')}:${payment.createdAt!.minute.toString().padLeft(2, '0')}'
            : 'Recent';

        return AppCard(
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: payment.isSalePayment
                      ? AppColors.infoLight
                      : AppColors.successLight,
                  borderRadius: AppRadius.radiusMd,
                ),
                child: Icon(
                  payment.isSalePayment
                      ? Icons.receipt_rounded
                      : Icons.payments_rounded,
                  color: payment.isSalePayment
                      ? AppColors.info
                      : AppColors.success,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          payment.displayPaymentType,
                          style: AppTextStyles.bodyBold.copyWith(fontSize: 14),
                        ),
                        Text(
                          payment.formattedAmount,
                          style: AppTextStyles.bodyBold.copyWith(
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateStr,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    if (payment.salesmanName != null)
                      Text(
                        'Collected by: ${payment.salesmanName}',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    if (payment.notes != null && payment.notes!.isNotEmpty)
                      Text(
                        'Note: ${payment.notes}',
                        style: AppTextStyles.caption.copyWith(
                          fontStyle: FontStyle.italic,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaymentBadge(String status) {
    Color bg;
    Color fg;
    String label;

    if (status.toLowerCase() == 'paid') {
      bg = AppColors.successLight;
      fg = AppColors.success;
      label = 'PAID';
    } else if (status.toLowerCase() == 'partial') {
      bg = AppColors.infoLight;
      fg = AppColors.info;
      label = 'PARTIAL';
    } else {
      bg = AppColors.warningLight;
      fg = AppColors.warning;
      label = 'CREDIT';
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.radiusSm),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _SliverAppBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: AppColors.background, child: tabBar);
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return true;
  }
}
