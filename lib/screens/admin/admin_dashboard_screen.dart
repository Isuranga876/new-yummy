import '../../utils/business_time.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/shop_provider.dart';
import '../../providers/stock_provider.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_constants.dart';
import '../../utils/app_spacing.dart';
import '../../utils/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/summary_card.dart';
import 'analytics/analytics_screen.dart';
import 'dues/admin_outstanding_dues_screen.dart';
import 'products/products_screen.dart';
import 'sales/admin_sales_history_screen.dart';
import 'shops/admin_shops_screen.dart';
import 'stock/batch_search_screen.dart';
import 'stock/stock_management_screen.dart';

/// Admin Dashboard screen showcasing live business metrics,
/// separated Product Catalog vs Batch Central Stock, Shop network,
/// Sales Ledger, and Outstanding Dues tracking.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProductProvider>().loadProducts();
      context.read<StockProvider>().loadBatches();
      context.read<ShopProvider>().loadShops(activeOnly: false);
    });
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      context.read<ProductProvider>().loadProducts(),
      context.read<StockProvider>().loadBatches(),
      context.read<ShopProvider>().loadShops(activeOnly: false),
    ]);
  }

  String _getGreeting() {
    final hour = BusinessTime.now().hour;
    if (hour < 12) {
      return 'Good Morning';
    } else if (hour < 17) {
      return 'Good Afternoon';
    } else {
      return 'Good Evening';
    }
  }

  String _getGreetingEmoji() {
    final hour = BusinessTime.now().hour;
    if (hour < 12) {
      return '☀️';
    } else if (hour < 17) {
      return '🌤️';
    } else {
      return '🌙';
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final productProvider = context.watch<ProductProvider>();
    final stockProvider = context.watch<StockProvider>();
    final shopProvider = context.watch<ShopProvider>();
    final shopStatus = shopProvider.errorMessage != null ? 'Load failed' : shopProvider.isLoading ? 'Loading' : null;
    final profile = authProvider.currentProfile;

    return Scaffold(
      appBar: AppBar(
        title: const Text('${AppConstants.appName} Admin'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Logout',
            onPressed: () => context.read<AuthProvider>().logout(),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Sleek Compact Greeting Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: AppRadius.radiusMd,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                        ),
                        child: const Icon(
                          Icons.admin_panel_settings_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_getGreeting()}, ${_getGreetingEmoji()}',
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              profile?.fullName ?? 'Administrator',
                              style: AppTextStyles.bodyBold.copyWith(
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: AppRadius.radiusFull,
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              'Admin',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Section Header: Business Overview
                const Text(
                  'Company Overview & Metrics',
                  style: AppTextStyles.heading3,
                ),
                const SizedBox(height: AppSpacing.md),

                // Metric Cards Grid
                Row(
                  children: [
                    Expanded(
                      child: SummaryCard(
                        title: 'Total Shops',
                        value: shopStatus ?? '${shopProvider.shops.length}',
                        icon: Icons.storefront_rounded,
                        subtitle: shopStatus ?? '${shopProvider.shopsWithDues.length} with Dues',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const AdminShopsScreen()),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: SummaryCard(
                        title: 'Outstanding Dues',
                        value: shopStatus ?? '${AppConstants.currency} ${shopProvider.totalOutstandingDues.toStringAsFixed(0)}',
                        icon: Icons.account_balance_wallet_rounded,
                        subtitle: shopStatus ?? '${shopProvider.shopsWithDues.length} Debtor Shops',
                        iconColor: AppColors.warning,
                        iconBackgroundColor: AppColors.warningLight,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const AdminOutstandingDuesScreen()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                Row(
                  children: [
                    Expanded(
                      child: SummaryCard(
                        title: 'Central Stock',
                        value: '${stockProvider.totalCentralStockUnits}',
                        icon: Icons.warehouse_rounded,
                        subtitle: 'Across ${stockProvider.activeBatchesCount} Batches',
                        iconColor: AppColors.info,
                        iconBackgroundColor: AppColors.infoLight,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const StockManagementScreen()),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: SummaryCard(
                        title: 'Product Catalog',
                        value: '${productProvider.activeProductsCount}',
                        icon: Icons.category_rounded,
                        subtitle: '${productProvider.totalProductsCount} Total SKUs',
                        iconColor: AppColors.success,
                        iconBackgroundColor: AppColors.successLight,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ProductsScreen()),
                          );
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.xl),

                // Management Navigation Actions
                const Text(
                  'Core Management Modules',
                  style: AppTextStyles.heading3,
                ),
                const SizedBox(height: AppSpacing.md),

                // 1. Shop Network Management
                _buildActionCard(
                  title: 'Shops Directory',
                  subtitle: 'Inspect central shops, search by Shop ID, and location filters',
                  icon: Icons.storefront_rounded,
                  color: AppColors.primary,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AdminShopsScreen()),
                    );
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                if (authProvider.isAuthenticated && authProvider.isAdmin && profile?.isActive == true) ...[
                  _buildActionCard(
                    title: 'Sales & Profit Analytics',
                    subtitle: 'Review sales, gross profit, cash and customer activity',
                    icon: Icons.insights_rounded,
                    color: AppColors.primary,
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => const AnalyticsScreen(),
                    )),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                // 2. Master Sales Ledger
                _buildActionCard(
                  title: 'Sales & Invoice Ledger',
                  subtitle: 'Inspect all sales bills, payment statuses (Paid/Partial/Credit)',
                  icon: Icons.receipt_long_rounded,
                  color: AppColors.success,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AdminSalesHistoryScreen()),
                    );
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                // 3. Outstanding Dues Tracking
                _buildActionCard(
                  title: 'Outstanding Dues & Balances',
                  subtitle: 'Monitor debtor accounts, due collections, and pending balances',
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.warning,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AdminOutstandingDuesScreen()),
                    );
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                // 4. Product Catalog
                _buildActionCard(
                  title: 'Product Catalog',
                  subtitle: 'Register sellable SKUs, pack sizes, and prices',
                  icon: Icons.inventory_2_outlined,
                  color: AppColors.primary,
                  onTap: () {
                    productProvider.setFilter(ProductFilter.all);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProductsScreen()),
                    );
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                // 5. Stock & Batch Management
                _buildActionCard(
                  title: 'Stock & Batch Management',
                  subtitle: 'Receive factory batches, inspect batch stock & movements',
                  icon: Icons.warehouse_rounded,
                  color: AppColors.info,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StockManagementScreen()),
                    );
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                // 6. Batch Search & Recall
                _buildActionCard(
                  title: 'Batch Search & Recall Tool',
                  subtitle: 'Lookup batch distribution to find all affected shops',
                  icon: Icons.find_in_page_rounded,
                  color: AppColors.error,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BatchSearchScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: AppRadius.radiusMd,
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyBold),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTextStyles.bodySmall),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}
