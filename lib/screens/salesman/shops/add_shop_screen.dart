import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/shop_provider.dart';
import '../../../utils/app_colors.dart';
import '../../../utils/app_spacing.dart';
import '../../../utils/app_text_styles.dart';
import '../../../utils/sri_lanka_locations.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_text_field.dart';

/// Form screen allowing salesmen to register a new shop in the shared database
/// with cascading location selection: Province → District → Town.
class AddShopScreen extends StatefulWidget {
  const AddShopScreen({super.key});

  @override
  State<AddShopScreen> createState() => _AddShopScreenState();
}

class _AddShopScreenState extends State<AddShopScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  String _selectedProvince = 'Western';
  String _selectedDistrict = 'Colombo';
  String _selectedTown = 'Maharagama';
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _ownerNameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final shop = await context.read<ShopProvider>().addShop(
            name: _nameController.text.trim(),
            ownerName: _ownerNameController.text.trim(),
            phone: _phoneController.text.trim(),
            province: _selectedProvince,
            district: _selectedDistrict,
            city: _selectedTown,
            address: _addressController.text.trim(),
          );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Shop "${shop.name}" (${shop.displayShopCode}) added successfully!'),
          backgroundColor: AppColors.success,
        ),
      );

      Navigator.pop(context, shop);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to add shop: ${e.toString()}'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final districts = SriLankaLocations.getDistricts(_selectedProvince);
    final towns = SriLankaLocations.getTowns(_selectedDistrict);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add New Shop'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Info banner explaining shared database and auto shop codes
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.infoLight,
                    borderRadius: AppRadius.radiusMd,
                    border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: AppColors.info),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'A unique Shop ID (e.g. SHOP-000001) will be generated automatically. All salesmen can view and sell to this shop.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Form Fields Card
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Shop & Owner Information',
                        style: AppTextStyles.heading3,
                      ),
                      const SizedBox(height: AppSpacing.md),

                      AppTextField(
                        label: 'Shop Name *',
                        hint: 'e.g. ABC Supermarket',
                        controller: _nameController,
                        prefixIcon: const Icon(Icons.storefront_rounded),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Shop name is required';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      AppTextField(
                        label: 'Owner Name *',
                        hint: 'e.g. Nimal Perera',
                        controller: _ownerNameController,
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Owner name is required';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      AppTextField(
                        label: 'Phone Number *',
                        hint: 'e.g. 0771234567',
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        prefixIcon: const Icon(Icons.phone_outlined),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Phone number is required';
                          }
                          if (val.trim().length < 9) {
                            return 'Please enter a valid phone number';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Cascading Location Details Card
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Location (Province → District → Town)',
                        style: AppTextStyles.heading3,
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // 1. Province Dropdown
                      Text(
                        'Province *',
                        style: AppTextStyles.label.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      DropdownButtonFormField<String>(
                        key: ValueKey('prov_$_selectedProvince'),
                        initialValue: _selectedProvince,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.map_outlined),
                        ),
                        items: SriLankaLocations.provinces.map((p) {
                          return DropdownMenuItem(value: p, child: Text(p, overflow: TextOverflow.ellipsis));
                        }).toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _selectedProvince = val;
                            final newDistricts = SriLankaLocations.getDistricts(val);
                            _selectedDistrict = newDistricts.first;
                            final newTowns = SriLankaLocations.getTowns(_selectedDistrict);
                            _selectedTown = newTowns.first;
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // 2. District Dropdown (Cascading from Province)
                      Text(
                        'District *',
                        style: AppTextStyles.label.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      DropdownButtonFormField<String>(
                        key: ValueKey('dist_${_selectedProvince}_$_selectedDistrict'),
                        initialValue: districts.contains(_selectedDistrict)
                            ? _selectedDistrict
                            : districts.first,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.location_city_rounded),
                        ),
                        items: districts.map((d) {
                          return DropdownMenuItem(value: d, child: Text(d, overflow: TextOverflow.ellipsis));
                        }).toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _selectedDistrict = val;
                            final newTowns = SriLankaLocations.getTowns(val);
                            _selectedTown = newTowns.first;
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // 3. Town Dropdown (Cascading from District)
                      Text(
                        'Town / City *',
                        style: AppTextStyles.label.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      DropdownButtonFormField<String>(
                        key: ValueKey('town_${_selectedDistrict}_$_selectedTown'),
                        initialValue: towns.contains(_selectedTown)
                            ? _selectedTown
                            : towns.first,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.pin_drop_outlined),
                        ),
                        items: towns.map((t) {
                          return DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis));
                        }).toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _selectedTown = val;
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),

                      AppTextField(
                        label: 'Street Address *',
                        hint: 'e.g. 124 High Level Road',
                        controller: _addressController,
                        maxLines: 2,
                        prefixIcon: const Icon(Icons.home_outlined),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Address is required';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // Submit Button
                AppButton(
                  text: 'Save Shop to Central Database',
                  icon: Icons.check_circle_rounded,
                  isLoading: _isLoading,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
