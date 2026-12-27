import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/shop.dart';
import '../../../providers/sale_provider.dart';
import '../../../providers/shop_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../utils/sri_lanka_locations.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import '../shops/add_shop_screen.dart';
import 'create_sale_screen.dart';

/// Screen allowing a salesman to select an existing shop to begin creating a bill.
class SelectShopScreen extends StatefulWidget {
  const SelectShopScreen({super.key});

  @override
  State<SelectShopScreen> createState() => _SelectShopScreenState();
}

class _SelectShopScreenState extends State<SelectShopScreen> {
  final _filters = ShopFilters();

  void _filtersChanged() => setState(() {});

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filters.addListener(_filtersChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ShopProvider>().loadShops();
    });
  }

  @override
  void dispose() {
    _filters.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shopProvider = context.watch<ShopProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Shop for Sale'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_business_rounded),
            tooltip: 'Add Shop',
            onPressed: () => _navigateToAddShop(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search and Province Filter Header
            Container(
              color: AppColors.white,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => _filters.setSearchQuery(val),
                    decoration: InputDecoration(
                      hintText: 'Search Shop ID (SHOP-000001), name, city...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                _filters.setSearchQuery('');
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('All Provinces', null, _filters),
                        ...SriLankaLocations.provinces.map((p) {
                          return Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.sm),
                            child: _buildFilterChip(p, p, _filters),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Shop Selection List
            Expanded(
              child: _buildShopList(shopProvider),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String? value, ShopFilters provider) {
    final isSelected = provider.selectedProvince == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          provider.setProvinceFilter(value);
        }
      },
      selectedColor: AppColors.primaryLight,
      labelStyle: TextStyle(
        color: isSelected ? AppColors.primaryDark : AppColors.textSecondary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.border,
      ),
    );
  }

  Widget _buildShopList(ShopProvider provider) {
    if (provider.isLoading && provider.shops.isEmpty) {
      return const AppLoading(message: 'Loading shops...');
    }

    if (provider.errorMessage != null) {
      return AppErrorState(
        title: 'Failed to load shops',
        message: provider.errorMessage!,
        onRetry: () => provider.loadShops(),
      );
    }

    final shops = _filters.apply(provider.shops);

    if (shops.isEmpty) {
      return AppEmptyState(
        icon: Icons.storefront_outlined,
        title: 'No shops available',
        message: 'No shops match your criteria. Add a new shop to continue.',
        actionText: '+ Add Shop',
        onAction: () => _navigateToAddShop(context),
      );
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadShops(),
      color: AppColors.primary,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: shops.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final shop = shops[index];
          return _buildSelectableShopCard(shop);
        },
      ),
    );
  }

  Widget _buildSelectableShopCard(ShopModel shop) {
    return AppCard(
      key: ValueKey(shop.id),
      onTap: () {
        context.read<SaleProvider>().clearCart();
        context.read<SaleProvider>().selectShop(shop);
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const CreateSaleScreen()),
        );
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
              Icons.storefront_rounded,
              color: AppColors.primary,
              size: 28,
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
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${shop.city}, ${shop.district}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: shop.hasOutstandingDue ? AppColors.warningLight : AppColors.successLight,
                    borderRadius: AppRadius.radiusSm,
                  ),
                  child: Text(
                    shop.hasOutstandingDue
                        ? 'Current Outstanding: ${shop.formattedOutstandingDue}'
                        : 'Outstanding: Rs. 0.00',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: shop.hasOutstandingDue ? AppColors.warning : AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  void _navigateToAddShop(BuildContext context) async {
    final saleProvider = context.read<SaleProvider>();
    final nav = Navigator.of(context);
    final newShop = await nav.push<ShopModel>(
      MaterialPageRoute(builder: (_) => const AddShopScreen()),
    );
    if (newShop != null && mounted) {
      saleProvider.clearCart();
      saleProvider.selectShop(newShop);
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const CreateSaleScreen()),
      );
    }
  }
}
