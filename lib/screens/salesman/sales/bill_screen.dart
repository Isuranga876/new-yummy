import 'package:flutter/material.dart';
import '../../../models/sale.dart';
import '../../../services/sale_service.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';

/// Screen rendering the official digital sales invoice/bill receipt,
/// complete with human-readable Shop ID, line items table, paid & due amounts,
/// and payment settlement status.
class BillScreen extends StatefulWidget {
  final String saleId;

  const BillScreen({super.key, required this.saleId});

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  final SaleService _saleService = SaleService();
  SaleModel? _sale;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSale();
  }

  Future<void> _loadSale() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final sale = await _saleService.getSaleById(widget.saleId);
      if (sale == null) {
        throw 'Invoice not found.';
      }
      if (mounted) {
        setState(() {
          _sale = sale;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales Invoice / Bill'),
      ),
      body: SafeArea(
        child: _buildBody(),
      ),
      bottomNavigationBar: _sale != null
          ? Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: const BoxDecoration(
                color: AppColors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: AppButton(
                text: 'Done / Back to Dashboard',
                onPressed: () {
                  Navigator.popUntil(context, (route) => route.isFirst);
                },
              ),
            )
          : null,
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const AppLoading(message: 'Loading official bill...');
    }

    if (_errorMessage != null || _sale == null) {
      return AppErrorState(
        title: 'Error loading invoice',
        message: _errorMessage ?? 'Unable to retrieve invoice data.',
        onRetry: _loadSale,
      );
    }

    final sale = _sale!;
    final shortId = sale.id.length > 8 ? sale.id.substring(0, 8).toUpperCase() : sale.id;
    final dateStr = sale.createdAt != null
        ? '${sale.createdAt!.day}/${sale.createdAt!.month}/${sale.createdAt!.year}  ${sale.createdAt!.hour.toString().padLeft(2, '0')}:${sale.createdAt!.minute.toString().padLeft(2, '0')}'
        : 'N/A';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Bill Container styled like a receipt
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: AppRadius.radiusMd,
              border: Border.all(color: AppColors.border, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.textPrimary.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Company Brand Header
                Center(
                  child: Column(
                    children: [
                      Text(
                        AppConstants.appName.toUpperCase(),
                        style: AppTextStyles.heading1.copyWith(
                          color: AppColors.primary,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppConstants.appTagline,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: AppRadius.radiusSm,
                        ),
                        child: const Text(
                          'OFFICIAL SALES INVOICE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: AppSpacing.xl),

                // Invoice Meta: Reference, Date, Salesman
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('INVOICE NO.', style: AppTextStyles.caption),
                        Text(
                          '#$shortId',
                          style: AppTextStyles.bodyBold.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('DATE & TIME', style: AppTextStyles.caption),
                        Text(
                          dateStr,
                          style: AppTextStyles.bodyBold,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),

                if (sale.salesmanName != null) ...[
                  Row(
                    children: [
                      const Text('SALESMAN: ', style: AppTextStyles.caption),
                      Text(
                        sale.salesmanName!,
                        style: AppTextStyles.bodySmall.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],

                const Divider(height: AppSpacing.md),

                // Customer / Shop Info Box with Shop Code
                if (sale.shop != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'BILL TO / SHOP DETAILS',
                        style: AppTextStyles.caption.copyWith(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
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
                          sale.shop!.displayShopCode,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    sale.shop!.name,
                    style: AppTextStyles.bodyBold.copyWith(fontSize: 16),
                  ),
                  Text(
                    'Owner: ${sale.shop!.ownerName} • Tel: ${sale.shop!.phone}',
                    style: AppTextStyles.bodySmall,
                  ),
                  Text(
                    sale.shop!.fullAddress,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const Divider(height: AppSpacing.lg),
                ],

                // Line Items Table Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lightBackground,
                    borderRadius: AppRadius.radiusSm,
                  ),
                  child: const Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Text(
                          'ITEM',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'QTY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          'PRICE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          'TOTAL',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),

                // Line Items List
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: sale.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = sale.items[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.fullDisplayName,
                                  style: AppTextStyles.bodySmall.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (item.batchNumber != null)
                                  Text(
                                    'Batch #${item.batchNumber}',
                                    style: AppTextStyles.caption.copyWith(
                                      fontSize: 10,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${item.quantity}',
                              style: AppTextStyles.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              item.formattedUnitPrice,
                              style: AppTextStyles.bodySmall,
                              textAlign: TextAlign.right,
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              item.formattedSubtotal,
                              style: AppTextStyles.bodySmall.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const Divider(height: AppSpacing.lg, thickness: 1.5),

                // Financial Breakdown: Total, Paid, Due
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'TOTAL BILL (${sale.totalItemsCount} units)',
                      style: AppTextStyles.bodyBold.copyWith(fontSize: 14),
                    ),
                    Text(
                      sale.formattedTotal,
                      style: AppTextStyles.heading2.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Amount Paid Today:', style: AppTextStyles.bodySmall),
                    Text(
                      sale.formattedPaid,
                      style: AppTextStyles.bodyBold.copyWith(color: AppColors.success),
                    ),
                  ],
                ),
                const SizedBox(height: 2),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Remaining Due:', style: AppTextStyles.bodySmall),
                    Text(
                      sale.formattedDue,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: sale.dueAmount > 0 ? AppColors.warning : AppColors.success,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                // Payment Status Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('PAYMENT SETTLEMENT:', style: AppTextStyles.caption),
                    _buildPaymentBadge(sale.paymentStatus),
                  ],
                ),

                if (sale.notes != null && sale.notes!.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.lightBackground,
                      borderRadius: AppRadius.radiusSm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Notes:', style: AppTextStyles.caption),
                        Text(sale.notes!, style: AppTextStyles.bodySmall),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                const Center(
                  child: Text(
                    'Thank you for your business with New Yummy!',
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentBadge(String status) {
    Color bg;
    Color fg;
    String label;

    if (status.toLowerCase() == 'paid') {
      bg = AppColors.successLight;
      fg = AppColors.success;
      label = 'PAID IN FULL';
    } else if (status.toLowerCase() == 'partial') {
      bg = AppColors.infoLight;
      fg = AppColors.info;
      label = 'PARTIAL PAYMENT';
    } else {
      bg = AppColors.warningLight;
      fg = AppColors.warning;
      label = 'CREDIT / PENDING';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.radiusSm,
        border: Border.all(color: fg),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }
}
