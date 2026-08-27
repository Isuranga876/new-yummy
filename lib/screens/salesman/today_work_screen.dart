import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/sale_provider.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_constants.dart';
import '../../utils/app_spacing.dart';
import '../../utils/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_empty_state.dart';
import '../../widgets/app_error_state.dart';
import '../../widgets/app_loading.dart';
import '../../widgets/summary_card.dart';
import 'sales/bill_screen.dart';
import 'sales/select_shop_screen.dart';

/// Screen displaying the logged-in Salesman's daily productivity, bills, and visited shops.
class TodayWorkScreen extends StatefulWidget {
  const TodayWorkScreen({super.key});

  @override
  State<TodayWorkScreen> createState() => _TodayWorkScreenState();
}

class _TodayWorkScreenState extends State<TodayWorkScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        context.read<SaleProvider>().loadTodaySales(user.id);
      }
    });
  }

  Future<void> _refresh() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user != null) {
      await context.read<SaleProvider>().loadTodaySales(user.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saleProvider = context.watch<SaleProvider>();
    final authProvider = context.watch<AuthProvider>();
    final profile = authProvider.currentProfile;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Today's Work Summary"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _refresh,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: AppColors.primary,
          child: _buildBody(saleProvider, profile?.fullName ?? 'Salesman'),
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: const BoxDecoration(
          color: AppColors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: ElevatedButton.icon(
          icon: const Icon(Icons.add_shopping_cart_rounded),
          label: const Text('Make New Sale'),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SelectShopScreen()),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(SaleProvider provider, String salesmanName) {
    if (provider.isLoadingToday && provider.todaySales.isEmpty) {
      return const AppLoading(message: "Loading today's sales data...");
    }

    if (provider.todayError != null && provider.todaySales.isEmpty) {
      return AppErrorState(
        title: "Failed to load today's work",
        message: provider.todayError!,
        onRetry: _refresh,
      );
    }

    final sales = provider.todaySales;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Salesman Greeting Card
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
                    Icons.trending_up_rounded,
                    color: AppColors.primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Great work today, $salesmanName!',
                        style: AppTextStyles.bodyBold.copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Track your daily bills, sales revenue, and shops visited below.',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Daily KPI Grid
          Row(
            children: [
              Expanded(
                child: SummaryCard(
                  title: "Today's Bills",
                  value: '${provider.todayBillsCount}',
                  icon: Icons.receipt_long_rounded,
                  subtitle: 'Completed bills',
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: SummaryCard(
                  title: "Today's Sales",
                  value: provider.formattedTodayRevenue,
                  icon: Icons.monetization_on_rounded,
                  subtitle: 'Total revenue',
                  iconColor: AppColors.success,
                  iconBackgroundColor: AppColors.successLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          Row(
            children: [
              Expanded(
                child: SummaryCard(
                  title: 'Shops Visited',
                  value: '${provider.todayShopsCount}',
                  icon: Icons.storefront_rounded,
                  subtitle: 'Unique shops',
                  iconColor: AppColors.info,
                  iconBackgroundColor: AppColors.infoLight,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: SummaryCard(
                  title: 'Paid vs Credit',
                  value: '${AppConstants.currency} ${provider.todayPaidRevenue.toStringAsFixed(0)}',
                  icon: Icons.payments_rounded,
                  subtitle: 'Credit: ${AppConstants.currency} ${provider.todayCreditRevenue.toStringAsFixed(0)}',
                  iconColor: AppColors.warning,
                  iconBackgroundColor: AppColors.warningLight,
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.xl),

          // Section Header: Chronological Sales Log
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Today's Sales Orders",
                style: AppTextStyles.heading3,
              ),
              Text(
                '${sales.length} orders',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          if (sales.isEmpty)
            AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No sales made today yet',
              message: 'Get started by creating your first sale of the day.',
              actionText: '+ Make a Sale',
              onAction: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SelectShopScreen()),
                );
              },
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: sales.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final sale = sales[index];
                return _buildSaleLogRow(context, sale);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSaleLogRow(BuildContext context, sale) {
    final timeStr = sale.createdAt != null
        ? '${sale.createdAt!.hour.toString().padLeft(2, '0')}:${sale.createdAt!.minute.toString().padLeft(2, '0')}'
        : '--:--';

    return AppCard(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BillScreen(saleId: sale.id),
          ),
        );
      },
      child: Row(
        children: [
          // Time badge
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.lightBackground,
              borderRadius: AppRadius.radiusSm,
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              timeStr,
              style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),

          // Shop name & items count
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sale.shop?.name ?? 'Shop Order',
                  style: AppTextStyles.bodyBold,
                ),
                const SizedBox(height: 2),
                Text(
                  '${sale.totalItemsCount} items • ${sale.shop?.city ?? 'Location'}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),

          // Amount & Payment badge
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                sale.formattedTotal,
                style: AppTextStyles.bodyBold.copyWith(
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs + 2,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: sale.isPaid ? AppColors.successLight : AppColors.warningLight,
                  borderRadius: AppRadius.radiusSm,
                ),
                child: Text(
                  sale.paymentStatus.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: sale.isPaid ? AppColors.success : AppColors.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.xs),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
        ],
      ),
    );
  }
}
