import 'package:flutter/material.dart';
import '../models/product.dart';
import '../services/product_service.dart';

enum ProductFilter {
  active,
  all,
  inactive,
}

/// Provider managing Product Catalog definition, search, and category filters.
class ProductProvider extends ChangeNotifier {
  final ProductService _productService;

  List<ProductModel> _products = [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _loadError;
  String? _operationError;

  String _searchQuery = '';
  ProductFilter _filter = ProductFilter.active; // Default to Active

  ProductProvider({ProductService? productService})
      : _productService = productService ?? ProductService();

  // Getters
  List<ProductModel> get products => _products;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _loadError;
  String? get operationError => _operationError;
  String get searchQuery => _searchQuery;
  ProductFilter get filter => _filter;

  /// Returns products matching current search query and selected filter tab
  List<ProductModel> get filteredProducts {
    return _products.where((product) {
      // 1. Search Query Filter (Matches name, pack size, or product code)
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchesName = product.name.toLowerCase().contains(query);
        final matchesPack = product.packSize.toLowerCase().contains(query);
        final matchesCode = product.productCode.toLowerCase().contains(query);
        if (!matchesName && !matchesPack && !matchesCode) return false;
      }

      // 2. Status Filter Tab
      switch (_filter) {
        case ProductFilter.active:
          return product.isActive;
        case ProductFilter.all:
          return true;
        case ProductFilter.inactive:
          return !product.isActive;
      }
    }).toList();
  }

  // Catalog Metrics
  int get totalProductsCount => _products.length;
  int get activeProductsCount => _products.where((p) => p.isActive).length;
  int get inactiveProductsCount => _products.where((p) => !p.isActive).length;

  /// Load or refresh product catalog from Supabase
  Future<void> loadProducts() async {
    _isLoading = true;
    _loadError = null;
    notifyListeners();

    try {
      _products = await _productService.getProducts();
      _loadError = null;
    } catch (e) {
      _loadError = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Update search query and notify list
  void setSearchQuery(String query) {
    _searchQuery = query.trim();
    notifyListeners();
  }

  /// Update filter tab selection
  void setFilter(ProductFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  Future<double?> defaultCost(String id) => _productService.defaultCost(id);
  Future<Map<String,dynamic>> profit(String id) => _productService.profit(id);

  /// Register a new product in the catalog (starts with 0 stock)
  Future<bool> addProduct({
    required String name,
    required String packSize,
    required double price,
    required double defaultCost,
  }) async {
    _isSaving = true;
    _operationError = null;
    notifyListeners();

    try {
      final createdProduct = await _productService.createProduct(
        name: name,
        packSize: packSize,
        price: price,
        defaultCost: defaultCost,
      );

      _products.insert(0, createdProduct);
      _products.sort((a, b) => a.name.compareTo(b.name));
      _isSaving = false;
      notifyListeners();
      return true;
    } catch (e) {
      _operationError = e.toString();
      _isSaving = false;
      notifyListeners();
      return false;
    }
  }

  /// Update existing product metadata
  Future<bool> updateProduct({
    required String id,
    required String name,
    required String packSize,
    required double price,
    required double defaultCost,
  }) async {
    _isSaving = true;
    _operationError = null;
    notifyListeners();

    try {
      final updated = await _productService.updateProduct(
        id: id,
        name: name,
        packSize: packSize,
        price: price,
        defaultCost: defaultCost,
      );

      final index = _products.indexWhere((p) => p.id == id);
      if (index != -1) {
        _products[index] = updated.copyWith(
          stockQuantity: _products[index].stockQuantity,
        );
      }
      _isSaving = false;
      notifyListeners();
      return true;
    } catch (e) {
      _operationError = e.toString();
      _isSaving = false;
      notifyListeners();
      return false;
    }
  }

  /// Toggle product active/deactivated state
  Future<bool> toggleProductStatus(ProductModel product) async {
    _isSaving = true;
    _operationError = null;
    notifyListeners();

    try {
      final newStatus = !product.isActive;
      await _productService.setProductActiveStatus(product.id, newStatus);

      final index = _products.indexWhere((p) => p.id == product.id);
      if (index != -1) {
        _products[index] = _products[index].copyWith(isActive: newStatus);
      }

      _isSaving = false;
      notifyListeners();
      return true;
    } catch (e) {
      _operationError = e.toString();
      _isSaving = false;
      notifyListeners();
      return false;
    }
  }

  /// Permanently delete product safely if no historical records exist
  Future<bool> deleteProductSafely(String id) async {
    _isSaving = true;
    _operationError = null;
    notifyListeners();

    try {
      await _productService.deleteProductSafely(id);
      _products.removeWhere((p) => p.id == id);
      _isSaving = false;
      notifyListeners();
      return true;
    } catch (e) {
      _operationError = e.toString();
      _isSaving = false;
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    _loadError = null;
    _operationError = null;
    notifyListeners();
  }
}
