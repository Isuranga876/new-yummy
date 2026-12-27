import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/shop.dart';
import '../../../providers/shop_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_constants.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import '../shops/admin_shop_details_screen.dart';

/// Admin screen tracking all shops with active outstanding due balances,
/// with summary statistics and deep links to shop transaction histories.
class AdminOutstandingDuesScreen extends StatefulWidget {
  const AdminOutstandingDuesScreen({super.key});

  @override
  State<AdminOutstandingDuesScreen> createState() => _AdminOutstandingDuesScreenState();
}

class _AdminOutstandingDuesScreenState extends State<AdminOutstandingDuesScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ShopProvider>().loadShops(activeOnly: false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shopProvider = context.watch<ShopProvider>();
    final dueShops = shopProvider.shopsWithDues;
    final totalDue = shopProvider.totalOutstandingDues;

    final q = _searchController.text.trim().toLowerCase();
    final filtered = dueShops.where((s) {
      if (q.isEmpty) return true;
      return s.shopCode.toLowerCase().contains(q) ||
          s.name.toLowerCase().contains(q) ||
          s.ownerName.toLowerCase().contains(q) ||
          s.city.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Outstanding Dues Tracking'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => shopProvider.loadShops(activeOnly: false),
          ),
        ],
      ),
      body: shopProvider.errorMessage != null || shopProvider.isLoading ? _buildDebtorList(shopProvider, filtered) : SafeArea(
        child: Column(
          children: [
            // Top Balance Summary Hero Banner
            Container(
              margin: const EdgeInsets.all(AppSpacing.md),
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.warning, Color(0xFFD97706)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: AppRadius.radiusLg,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.warning.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: AppColors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Total Company Outstanding Dues',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${AppConstants.currency} ${totalDue.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Across ${dueShops.length} debtor shops',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Search Box
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search debtor by Shop ID, name, town...',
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
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),

            // Debtor Shops List
            Expanded(
              child: _buildDebtorList(shopProvider, filtered),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDebtorList(ShopProvider provider, List<ShopModel> shops) {
    if (provider.isLoading) {
      return const AppLoading(message: 'Calculating outstanding dues...');
    }

    if (provider.errorMessage != null) {
      return AppErrorState(
        title: 'Failed to calculate dues',
        message: provider.errorMessage!,
        onRetry: () => provider.loadShops(activeOnly: false),
      );
    }

    if (shops.isEmpty) {
      return const AppEmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: 'Zero Outstanding Balance',
        message: 'No shops currently have pending due balances. All accounts are settled!',
      );
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadShops(activeOnly: false),
      color: AppColors.primary,
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: shops.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final shop = shops[index];
          return AppCard(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AdminShopDetailsScreen(shop: shop),
                ),
              );
            },
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.warningLight,
                    borderRadius: AppRadius.radiusMd,
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: AppColors.warning,
                    size: 26,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.lightBackground,
                              borderRadius: AppRadius.radiusSm,
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              shop.displayShopCode,
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              shop.name,
                              style: AppTextStyles.bodyBold,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${shop.ownerName} • ${shop.phone}',
                        style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
                      ),
                      Text(
                        '${shop.city}, ${shop.district}',
                        style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Due Balance', style: AppTextStyles.caption),
                    Text(
                      shop.formattedOutstandingDue,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.warning,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: AppSpacing.xs),
                const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
              ],
            ),
          );
        },
      ),
    );
  }
}
