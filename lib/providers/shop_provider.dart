import 'package:flutter/material.dart';
import '../models/shop.dart';
import '../services/shop_service.dart';

/// Provider managing shop listings, cascading location filters, search,
/// and due collections across both Salesman and Admin workflows.
class ShopProvider extends ChangeNotifier {
  final ShopService _shopService;

  List<ShopModel> _shops = [];
  bool _isLoading = false;
  String? _errorMessage;

  int _loadVersion = 0;
  bool _registering = false;

  ShopProvider({ShopService? shopService})
    : _shopService = shopService ?? ShopService();

  List<ShopModel> get shops => _shops;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Shops with positive outstanding balances
  List<ShopModel> get shopsWithDues =>
      _shops.where((s) => s.hasOutstandingDue).toList();

  /// Total sum of all outstanding balances
  double get totalOutstandingDues =>
      _shops.fold<double>(0.0, (sum, s) => sum + s.outstandingDue);

  /// Load shops from Supabase with safe due calculations
  Future<void> loadShops({bool activeOnly = true}) async {
    final version = ++_loadVersion;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final rows = await _shopService.getShops(activeOnly: activeOnly);
      if (version == _loadVersion) {
        _shops = {for (final shop in rows) shop.id: shop}.values.toList();
      }
    } catch (e) {
      if (version == _loadVersion) _errorMessage = e.toString();
    } finally {
      if (version == _loadVersion) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Add a new shop and refresh the shared list
  Future<ShopModel> addShop({
    required String name,
    required String ownerName,
    required String phone,
    required String province,
    required String district,
    required String city,
    required String address,
  }) async {
    if (_registering) throw StateError('Registration already in progress.');
    _registering = true;
    try {
      final newShop = await _shopService.createShop(
        name: name,
        ownerName: ownerName,
        phone: phone,
        province: province,
        district: district,
        city: city,
        address: address,
      );

      _shops = [newShop, ..._shops.where((s) => s.id != newShop.id)];
      await loadShops();
      return newShop;
    } finally {
      _registering = false;
    }
  }

  final _collecting = <String>{};

  /// Collect due payment from a shop via atomic RPC and update local state
  Future<double> collectDue({
    required String shopId,
    required double amount,
    String? notes,
    String? requestId,
  }) async {
    if (!_collecting.add(shopId)) {
      throw StateError('Collection already in progress.');
    }
    try {
      final remaining = await _shopService.collectDue(
        shopId: shopId,
        amount: amount,
        notes: notes,
        requestId: requestId,
      );

      // Update shop's outstanding due locally
      final index = _shops.indexWhere((s) => s.id == shopId);
      if (index >= 0) {
        _shops[index] = _shops[index].copyWith(outstandingDue: remaining);
      }

      return remaining;
    } finally {
      _collecting.remove(shopId);
      notifyListeners();
    }
  }
}

/// Each route owns its filters. Only shop data is shared.
class ShopFilters extends ChangeNotifier {
  // Filter States
  String _searchQuery = '';
  String? _selectedProvince;
  String? _selectedDistrict;
  String? _selectedTown;

  String get searchQuery => _searchQuery;
  String? get selectedProvince => _selectedProvince;
  String? get selectedDistrict => _selectedDistrict;
  String? get selectedTown => _selectedTown;

  /// Filtered shops list based on search and cascading location filters
  List<ShopModel> apply(List<ShopModel> shops) {
    return shops.where((shop) {
      if (_selectedProvince != null &&
          _selectedProvince != 'All' &&
          shop.province.toLowerCase() != _selectedProvince!.toLowerCase()) {
        return false;
      }
      if (_selectedDistrict != null &&
          _selectedDistrict != 'All' &&
          shop.district.toLowerCase() != _selectedDistrict!.toLowerCase()) {
        return false;
      }
      if (_selectedTown != null &&
          _selectedTown != 'All' &&
          shop.city.toLowerCase() != _selectedTown!.toLowerCase()) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final match =
            shop.displayShopCode.toLowerCase().contains(q) ||
            shop.name.toLowerCase().contains(q) ||
            shop.ownerName.toLowerCase().contains(q) ||
            shop.phone.toLowerCase().contains(q) ||
            shop.city.toLowerCase().contains(q) ||
            shop.district.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setProvinceFilter(String? province) {
    _selectedProvince = province;
    _selectedDistrict = null;
    _selectedTown = null;
    notifyListeners();
  }

  void setDistrictFilter(String? district) {
    _selectedDistrict = district;
    _selectedTown = null;
    notifyListeners();
  }

  void setTownFilter(String? town) {
    _selectedTown = town;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _selectedProvince = null;
    _selectedDistrict = null;
    _selectedTown = null;
    notifyListeners();
  }
}
