import '../../../utils/business_time.dart';
import 'package:flutter/material.dart';
import '../../../models/sale.dart';
import '../../../services/sale_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import '../../salesman/sales/bill_screen.dart';

/// Screen displaying the master sales ledger for administrators with
/// multi-criteria filtering: Payment Status, Search (Shop ID, Name, Salesman), and Date range.
class AdminSalesHistoryScreen extends StatefulWidget {
  const AdminSalesHistoryScreen({super.key});

  @override
  State<AdminSalesHistoryScreen> createState() => _AdminSalesHistoryScreenState();
}

class _AdminSalesHistoryScreenState extends State<AdminSalesHistoryScreen> {
  final SaleService _saleService = SaleService();
  final TextEditingController _searchController = TextEditingController();

  List<SaleModel> _allSales = [];
  bool _isLoading = true;
  String? _errorMessage;

  bool _todayOnly = false;
  int _request = 0;
  String _selectedStatus = 'all'; // 'all', 'paid', 'partial', 'credit'

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSales() async {
    final request = ++_request;
    setState(() {
      _allSales = [];
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final sales = _todayOnly
          ? await _saleService.getBusinessDaySales(DateTime.now())
          : await _saleService.getSales();
      if (mounted && request == _request) {
        setState(() {
          _allSales = sales;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && request == _request) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  List<SaleModel> get _filteredSales {
    return _allSales.where((sale) {
      if (_selectedStatus != 'all' &&
          sale.paymentStatus.toLowerCase() != _selectedStatus.toLowerCase()) {
        return false;
      }
      final query = _searchController.text.trim().toLowerCase();
      if (query.isNotEmpty) {
        final shopName = sale.shop?.name.toLowerCase() ?? '';
        final shopCode = sale.shop?.shopCode.toLowerCase() ?? '';
        final salesman = sale.salesmanName?.toLowerCase() ?? '';
        final invoiceId = sale.id.toLowerCase();
        if (!shopName.contains(query) &&
            !shopCode.contains(query) &&
            !salesman.contains(query) &&
            !invoiceId.contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSales;
    final totalRevenue = filtered.fold<double>(0.0, (sum, s) => sum + s.totalAmount);
    final totalCollected = filtered.fold<double>(0.0, (sum, s) => sum + (s.immediatePayment ?? s.paidAmount));
    final totalDue = filtered.fold<double>(0.0, (sum, s) => sum + s.dueAmount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Sales Ledger'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadSales,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search and Status Filters
            Container(
              color: AppColors.white,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search by Shop ID, Shop Name, Salesman...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  // Filter Chips: All, Paid, Partial, Credit
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('Today (Sri Lanka)'),
                          selected: _todayOnly,
                          onSelected: (selected) {
                            _todayOnly = selected;
                            _loadSales();
                          },
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _buildStatusChip('All Invoices', 'all'),
                        const SizedBox(width: AppSpacing.xs),
                        _buildStatusChip('Paid Only', 'paid'),
                        const SizedBox(width: AppSpacing.xs),
                        _buildStatusChip('Partial Dues', 'partial'),
                        const SizedBox(width: AppSpacing.xs),
                        _buildStatusChip('Full Credit', 'credit'),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Summary Metrics Bar
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              color: AppColors.lightBackground,
              child: Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceAround,
                children: [
                  _buildMetricText('Invoices', '${filtered.length}'),
                  _buildMetricText('Total', '${AppConstants.currency} ${totalRevenue.toStringAsFixed(2)}'),
                  _buildMetricText('Paid at sale', '${AppConstants.currency} ${totalCollected.toStringAsFixed(2)}', color: AppColors.success),
                  _buildMetricText('Outstanding', '${AppConstants.currency} ${totalDue.toStringAsFixed(2)}', color: totalDue > 0 ? AppColors.warning : AppColors.textSecondary),
                ],
              ),
            ),
            const Divider(height: 1),

            // Sales Ledger List
            Expanded(
              child: _buildSalesList(filtered),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip(String label, String value) {
    final isSelected = _selectedStatus == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) setState(() => _selectedStatus = value);
      },
      selectedColor: AppColors.primaryLight,
      labelStyle: TextStyle(
        color: isSelected ? AppColors.primaryDark : AppColors.textSecondary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.border,
      ),
    );
  }

  Widget _buildMetricText(String label, String val, {Color? color}) {
    return Column(
      children: [
        Text(label, style: AppTextStyles.caption.copyWith(fontSize: 10)),
        Text(
          val,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildSalesList(List<SaleModel> sales) {
    if (_isLoading) {
      return const AppLoading(message: 'Loading sales ledger...');
    }

    if (_errorMessage != null) {
      return AppErrorState(
        title: 'Failed to load sales',
        message: _errorMessage!,
        onRetry: _loadSales,
      );
    }

    if (sales.isEmpty) {
      return const AppEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No sales found',
        message: 'No sales match your current search or filter criteria.',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSales,
      color: AppColors.primary,
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: sales.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final sale = sales[index];
          final shortId = sale.id.length > 8 ? sale.id.substring(0, 8).toUpperCase() : sale.id;
          final dateStr = sale.createdAt != null
              ? BusinessTime.stamp(sale.createdAt!)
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
                // Header: Shop Code + Name + Payment Status Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          if (sale.shop != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.lightBackground,
                                borderRadius: AppRadius.radiusSm,
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                sale.shop!.displayShopCode,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                          ],
                          Expanded(
                            child: Text(
                              sale.shop?.name ?? 'Unknown Shop',
                              style: AppTextStyles.bodyBold.copyWith(fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildPaymentBadge(sale.paymentStatus),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Invoice #$shortId • $dateStr',
                  style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
                ),
                const Divider(height: AppSpacing.md),

                // Financial Breakdown
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total: ${sale.formattedTotal}', style: AppTextStyles.bodyBold),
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
                    style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary, fontSize: 11),
                  ),
                ],
              ],
            ),
          );
        },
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
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }
}
