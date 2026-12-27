import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/shop.dart';
import '../../../providers/shop_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../utils/sri_lanka_locations.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_error_state.dart';
import '../../../widgets/app_loading.dart';
import 'admin_shop_details_screen.dart';

/// Admin screen to view and manage all shops in the New Yummy network,
/// search by Shop ID/Name, and filter by cascading locations.
class AdminShopsScreen extends StatefulWidget {
  const AdminShopsScreen({super.key});

  @override
  State<AdminShopsScreen> createState() => _AdminShopsScreenState();
}

class _AdminShopsScreenState extends State<AdminShopsScreen> {
  final _filters = ShopFilters();

  void _filtersChanged() => setState(() {});

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filters.addListener(_filtersChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ShopProvider>().loadShops(activeOnly: false);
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
    final districts = SriLankaLocations.getDistricts(_filters.selectedProvince);
    final towns = SriLankaLocations.getTowns(_filters.selectedDistrict);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shops Directory'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => shopProvider.loadShops(activeOnly: false),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search and Cascading Location Filters
            Container(
              color: AppColors.white,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => _filters.setSearchQuery(val),
                    decoration: InputDecoration(
                      hintText: 'Search by Shop ID (SHOP-000001), name, town, phone...',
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

                  // Cascading Location Filters
                  Row(
                    children: [
                      // Province
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('admin_prov_${_filters.selectedProvince}'),
                          initialValue: _filters.selectedProvince,
                          isExpanded: true,
                          isDense: true,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 6,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.radiusSm,
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: AppRadius.radiusSm,
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text(
                                'All Provinces',
                                style: TextStyle(fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...SriLankaLocations.provinces.map((p) => DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    p,
                                    style: const TextStyle(fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )),
                          ],
                          onChanged: (val) => _filters.setProvinceFilter(val),
                        ),
                      ),
                      const SizedBox(width: 4),

                      // District
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('admin_dist_${_filters.selectedProvince}_${_filters.selectedDistrict}'),
                          initialValue: districts.contains(_filters.selectedDistrict)
                              ? _filters.selectedDistrict
                              : null,
                          isExpanded: true,
                          isDense: true,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 6,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.radiusSm,
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: AppRadius.radiusSm,
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text(
                                'All Districts',
                                style: TextStyle(fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...districts.map((d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(
                                    d,
                                    style: const TextStyle(fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )),
                          ],
                          onChanged: (val) => _filters.setDistrictFilter(val),
                        ),
                      ),
                      const SizedBox(width: 4),

                      // Town
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('admin_town_${_filters.selectedDistrict}_${_filters.selectedTown}'),
                          initialValue: towns.contains(_filters.selectedTown)
                              ? _filters.selectedTown
                              : null,
                          isExpanded: true,
                          isDense: true,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 6,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.radiusSm,
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: AppRadius.radiusSm,
                              borderSide: const BorderSide(color: AppColors.border),
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text(
                                'All Towns',
                                style: TextStyle(fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...towns.map((t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    t,
                                    style: const TextStyle(fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )),
                          ],
                          onChanged: (val) => _filters.setTownFilter(val),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Shops List
            Expanded(
              child: _buildShopList(shopProvider),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShopList(ShopProvider provider) {
    if (provider.isLoading && provider.shops.isEmpty) {
      return const AppLoading(message: 'Loading shop network...');
    }

    if (provider.errorMessage != null) {
      return AppErrorState(
        title: 'Failed to load shops',
        message: provider.errorMessage!,
        onRetry: () => provider.loadShops(activeOnly: false),
      );
    }

    final shops = _filters.apply(provider.shops);

    if (shops.isEmpty) {
      return const AppEmptyState(
        icon: Icons.storefront_outlined,
        title: 'No shops found',
        message: 'No shops match your search or location filter criteria.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadShops(activeOnly: false),
      color: AppColors.primary,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: shops.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final shop = shops[index];
          return _buildAdminShopCard(shop);
        },
      ),
    );
  }

  Widget _buildAdminShopCard(ShopModel shop) {
    return AppCard(
      key: ValueKey(shop.id),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AdminShopDetailsScreen(shop: shop),
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                Text(
                  '${shop.city}, ${shop.district} (${shop.province})',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: shop.hasOutstandingDue ? AppColors.warningLight : AppColors.successLight,
                    borderRadius: AppRadius.radiusSm,
                  ),
                  child: Text(
                    shop.hasOutstandingDue
                        ? 'Outstanding: ${shop.formattedOutstandingDue}'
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
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}
