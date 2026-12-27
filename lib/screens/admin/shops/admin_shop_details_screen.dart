import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../models/shop_payment.dart';
import '../../../services/shop_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_loading.dart';
import '../../salesman/sales/bill_screen.dart';

/// Admin view for a specific shop: complete profile, visiting salesmen,
/// sales revenue, outstanding due balance, and tabbed invoice/payment ledger.
class AdminShopDetailsScreen extends StatefulWidget {
  final ShopModel shop;

  const AdminShopDetailsScreen({super.key, required this.shop});

  @override
  State<AdminShopDetailsScreen> createState() => _AdminShopDetailsScreenState();
}

class _AdminShopDetailsScreenState extends State<AdminShopDetailsScreen>
    with SingleTickerProviderStateMixin {
  final ShopService _shopService = ShopService();

  late TabController _tabController;
  late ShopModel _currentShop;
  List<SaleModel> _shopSales = [];
  List<ShopPaymentModel> _shopPayments = [];
  String? _loadError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _currentShop = widget.shop;
    _tabController = TabController(length: 2, vsync: this);
    _loadDetails();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDetails() async {
    setState(() => _isLoading = true);
    try {
      final updatedShop = await _shopService.getShopById(_currentShop.id);
      if (updatedShop == null) throw StateError("Shop unavailable");
      final sales = await _shopService.getShopSales(_currentShop.id);
      final payments = await _shopService.getShopPayments(_currentShop.id);

      if (mounted) {
        setState(() {
          _loadError = null;
          _currentShop = updatedShop;
          _shopSales = sales;
          _shopPayments = payments;
          _isLoading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() { _isLoading = false; _loadError = error.toString(); });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = _currentShop;
    final totalSalesAmount = _shopSales.fold<double>(0.0, (s, e) => s + e.totalAmount);
    final totalPaymentsAmount = _shopPayments.fold<double>(0.0, (s, e) => s + e.amount);

    // Visiting salesmen set
    final visitingSalesmen = _shopSales
        .map((s) => s.salesmanName)
        .where((name) => name != null && name.isNotEmpty)
        .toSet()
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(shop.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadDetails,
          ),
        ],
      ),
      body: _loadError != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_loadError!), TextButton(onPressed: _isLoading ? null : _loadDetails, child: const Text("Retry"))])) : SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Shop Profile Overview Card
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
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
                                    size: 32,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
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
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.textSecondary,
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
                                        style: AppTextStyles.body.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: AppSpacing.lg),

                            _buildInfoRow(
                              icon: Icons.phone_rounded,
                              label: 'Contact',
                              value: shop.phone,
                              trailing: IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: shop.phone));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Phone copied')),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),

                            _buildInfoRow(
                              icon: Icons.map_rounded,
                              label: 'Location',
                              value: '${shop.city}, ${shop.district} (${shop.province})',
                            ),
                            const SizedBox(height: AppSpacing.sm),

                            _buildInfoRow(
                              icon: Icons.location_on_rounded,
                              label: 'Street Address',
                              value: shop.address,
                            ),
                            const SizedBox(height: AppSpacing.sm),

                            if (shop.creatorName != null)
                              _buildInfoRow(
                                icon: Icons.person_add_outlined,
                                label: 'Registered By Salesman',
                                value: shop.creatorName!,
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: AppSpacing.md),

                      // Financial Summary Matrix Card
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Account Financial Summary',
                              style: AppTextStyles.bodyBold,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildMetricTile(
                                    label: 'Total Sales',
                                    value: '${AppConstants.currency} ${totalSalesAmount.toStringAsFixed(2)}',
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: _buildMetricTile(
                                    label: 'Total Paid',
                                    value: '${AppConstants.currency} ${totalPaymentsAmount.toStringAsFixed(2)}',
                                    color: AppColors.success,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: _buildMetricTile(
                                    label: 'Outstanding',
                                    value: shop.formattedOutstandingDue,
                                    color: shop.hasOutstandingDue ? AppColors.warning : AppColors.success,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Visiting Salesmen Section
                      if (visitingSalesmen.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.people_outline_rounded, size: 20, color: AppColors.primary),
                                  const SizedBox(width: AppSpacing.sm),
                                  Text(
                                    'Visiting Salesmen (${visitingSalesmen.length})',
                                    style: AppTextStyles.bodyBold,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: visitingSalesmen.map((name) {
                                  return Chip(
                                    avatar: const CircleAvatar(
                                      backgroundColor: AppColors.primary,
                                      child: Icon(Icons.person, size: 14, color: AppColors.white),
                                    ),
                                    label: Text(name!),
                                    backgroundColor: AppColors.lightBackground,
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Tab Header
              SliverPersistentHeader(
                pinned: true,
                delegate: _AdminSliverAppBarDelegate(
                  TabBar(
                    controller: _tabController,
                    labelColor: AppColors.primary,
                    unselectedLabelColor: AppColors.textMuted,
                    indicatorColor: AppColors.primary,
                    indicatorWeight: 3,
                    tabs: [
                      Tab(text: 'Invoices (${_shopSales.length})'),
                      Tab(text: 'Payments (${_shopPayments.length})'),
                    ],
                  ),
                ),
              ),
            ];
          },
          body: TabBarView(
            controller: _tabController,
            children: [
              _buildSalesTab(),
              _buildPaymentsTab(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSalesTab() {
    if (_isLoading) {
      return const AppLoading(message: 'Loading invoices...');
    }

    if (_shopSales.isEmpty) {
      return const Center(
        child: Text('No sales recorded for this shop.', style: AppTextStyles.bodySmall),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _shopSales.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final sale = _shopSales[index];
        final shortInvoiceId = sale.id.length > 8 ? sale.id.substring(0, 8).toUpperCase() : sale.id;
        final dateStr = sale.createdAt != null
            ? '${sale.createdAt!.day}/${sale.createdAt!.month}/${sale.createdAt!.year}  ${sale.createdAt!.hour.toString().padLeft(2, '0')}:${sale.createdAt!.minute.toString().padLeft(2, '0')}'
            : 'Recent';

        return AppCard(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BillScreen(saleId: sale.id),
              ),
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
                    style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.bold),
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
                          color: sale.dueAmount > 0 ? AppColors.warning : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text('${sale.totalItemsCount} items', style: AppTextStyles.caption),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                    ],
                  ),
                ],
              ),
              if (sale.salesmanName != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Salesman: ${sale.salesmanName}',
                  style: AppTextStyles.caption.copyWith(color: AppColors.textMuted, fontSize: 11),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaymentsTab() {
    if (_isLoading) {
      return const AppLoading(message: 'Loading payments...');
    }

    if (_shopPayments.isEmpty) {
      return const Center(
        child: Text('No payments recorded for this shop.', style: AppTextStyles.bodySmall),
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
                  color: payment.isSalePayment ? AppColors.infoLight : AppColors.successLight,
                  borderRadius: AppRadius.radiusMd,
                ),
                child: Icon(
                  payment.isSalePayment ? Icons.receipt_rounded : Icons.payments_rounded,
                  color: payment.isSalePayment ? AppColors.info : AppColors.success,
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
                        Text(payment.displayPaymentType, style: AppTextStyles.bodyBold.copyWith(fontSize: 14)),
                        Text(payment.formattedAmount, style: AppTextStyles.bodyBold.copyWith(color: AppColors.success)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(dateStr, style: AppTextStyles.caption.copyWith(color: AppColors.textMuted)),
                    if (payment.salesmanName != null)
                      Text(
                        'Salesman: ${payment.salesmanName}',
                        style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary, fontSize: 11),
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

  Widget _buildMetricTile({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: AppRadius.radiusSm,
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentBadge(String status) {
    Color bg = AppColors.successLight;
    Color fg = AppColors.success;
    String label = 'PAID';

    if (status.toLowerCase() == 'partial') {
      bg = AppColors.infoLight;
      fg = AppColors.info;
      label = 'PARTIAL';
    } else if (status.toLowerCase() == 'credit') {
      bg = AppColors.warningLight;
      fg = AppColors.warning;
      label = 'CREDIT';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.radiusSm),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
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
              Text(label, style: AppTextStyles.caption.copyWith(color: AppColors.textMuted)),
              Text(value, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _AdminSliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  _AdminSliverAppBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: AppColors.background, child: tabBar);
  }

  @override
  bool shouldRebuild(_AdminSliverAppBarDelegate oldDelegate) => true;
}
