import 'package:flutter/material.dart';
import '../models/cart_item.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/shop.dart';
import '../services/sale_service.dart';
import '../utils/app_constants.dart';

/// Provider managing active billing cart, partial/full payment input,
/// sale submission, and today's work metrics.
class SaleProvider extends ChangeNotifier {
  final SaleService _saleService;

  // Active Billing State
  ShopModel? _selectedShop;
  final List<CartItem> _cartItems = [];
  String _paymentStatus = 'paid'; // 'paid', 'partial', 'credit'
  double? _customPaidAmount;
  String _notes = '';
  bool _isSubmitting = false;
  String? _submitError;

  // Today's Work State
  List<SaleModel> _todaySales = [];
  bool _isLoadingToday = false;
  String? _todayError;
  int _request = 0;
  String? _loadedFor;

  SaleProvider({SaleService? saleService})
    : _saleService = saleService ?? SaleService();

  // Getters - Active Billing
  ShopModel? get selectedShop => _selectedShop;
  List<CartItem> get cartItems => List.unmodifiable(_cartItems);
  String get paymentStatus => _paymentStatus;
  String get notes => _notes;
  bool get isSubmitting => _isSubmitting;
  String? get submitError => _submitError;
  bool get hasItems => _cartItems.isNotEmpty;

  // Getters - Today's Work
  List<SaleModel> get todaySales => List.unmodifiable(_todaySales);
  bool get isLoadingToday => _isLoadingToday;
  String? get todayError => _todayError;

  int get todayBillsCount => _todaySales.length;

  double get todayRevenue =>
      _todaySales.fold<double>(0.0, (sum, s) => sum + s.totalAmount);

  String get formattedTodayRevenue =>
      '${AppConstants.currency} ${todayRevenue.toStringAsFixed(2)}';

  int get todayShopsCount {
    final uniqueShopIds = _todaySales.map((s) => s.shopId).toSet();
    return uniqueShopIds.length;
  }

  double get todayPaidRevenue => _todaySales.fold<double>(
    0.0,
    (sum, s) => sum + (s.immediatePayment ?? s.paidAmount),
  );

  double get todayCreditRevenue =>
      _todaySales.fold<double>(0.0, (sum, s) => sum + s.dueAmount);

  double get totalAmount => SaleService.invoiceTotal(_cartItems);

  String get formattedTotalAmount =>
      '${AppConstants.currency} ${totalAmount.toStringAsFixed(2)}';

  /// Effective amount received from customer for this bill
  double get effectivePaidAmount {
    if (_paymentStatus == 'paid') {
      return totalAmount;
    } else if (_paymentStatus == 'credit') {
      return 0.0;
    } else {
      // Partial payment
      return _customPaidAmount ?? 0.0;
    }
  }

  String get formattedPaidAmount =>
      '${AppConstants.currency} ${effectivePaidAmount.toStringAsFixed(2)}';

  /// Remaining due balance from this bill
  double get dueAmount {
    final diff = totalAmount - effectivePaidAmount;
    return diff > 0 ? diff : 0.0;
  }

  String get formattedDueAmount =>
      '${AppConstants.currency} ${dueAmount.toStringAsFixed(2)}';

  int get totalItemsCount =>
      _cartItems.fold<int>(0, (sum, item) => sum + item.quantity);

  void selectShop(ShopModel shop) {
    _selectedShop = shop;
    notifyListeners();
  }

  void setPaymentStatus(String status) {
    _paymentStatus = status;
    if (status == 'paid') {
      _customPaidAmount = totalAmount;
    } else if (status == 'credit') {
      _customPaidAmount = 0.0;
    }
    notifyListeners();
  }

  void setCustomPaidAmount(double amount) {
    _customPaidAmount = amount;
    _paymentStatus = 'partial';
    notifyListeners();
  }

  void setNotes(String notes) {
    _notes = notes;
    notifyListeners();
  }

  /// Add product to billing cart or increment quantity if already exists.
  void addToCart(ProductModel product, {int quantity = 1}) {
    if (quantity <= 0) return;

    final existingIndex = _cartItems.indexWhere(
      (item) => item.product.id == product.id,
    );

    if (existingIndex >= 0) {
      final currentItem = _cartItems[existingIndex];
      final newQuantity = currentItem.quantity + quantity;
      if (newQuantity <= product.stockQuantity) {
        currentItem.quantity = newQuantity;
      } else {
        currentItem.quantity = product.stockQuantity;
      }
    } else {
      final effectiveQuantity = quantity > product.stockQuantity
          ? product.stockQuantity
          : quantity;
      _cartItems.add(CartItem(product: product, quantity: effectiveQuantity));
    }
    notifyListeners();
  }

  /// Update item quantity directly.
  void updateQuantity(String productId, int newQuantity) {
    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      if (newQuantity <= 0) {
        _cartItems.removeAt(index);
      } else {
        final maxStock = _cartItems[index].availableStock;
        _cartItems[index].quantity = newQuantity > maxStock
            ? maxStock
            : newQuantity;
      }
      notifyListeners();
    }
  }

  /// Increment item quantity by 1 if stock allows.
  void incrementQuantity(String productId) {
    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      final item = _cartItems[index];
      if (item.quantity < item.availableStock) {
        item.quantity++;
        notifyListeners();
      }
    }
  }

  /// Decrement item quantity by 1, removing if drops to 0.
  void decrementQuantity(String productId) {
    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      if (_cartItems[index].quantity > 1) {
        _cartItems[index].quantity--;
      } else {
        _cartItems.removeAt(index);
      }
      notifyListeners();
    }
  }

  /// Remove specific product from cart.
  void removeFromCart(String productId) {
    _cartItems.removeWhere((item) => item.product.id == productId);
    notifyListeners();
  }

  /// Reset billing cart and active form.
  void clearCart() {
    _cartItems.clear();
    _selectedShop = null;
    _paymentStatus = 'paid';
    _customPaidAmount = null;
    _notes = '';
    _submitError = null;
    notifyListeners();
  }

  /// Submit sale atomically to Supabase via RPC with paid amount.
  Future<String> submitSale() async {
    if (_selectedShop == null) {
      throw 'Please select a shop to make a sale.';
    }
    if (_cartItems.isEmpty) {
      throw 'Cannot submit an empty bill. Please add products.';
    }

    if (_isSubmitting) throw 'Sale already in progress.';
    SaleService.validatePayment(
      _paymentStatus,
      effectivePaidAmount,
      totalAmount,
    );
    _isSubmitting = true;
    _submitError = null;
    notifyListeners();

    try {
      final saleId = await _saleService.createSale(
        shopId: _selectedShop!.id,
        paymentStatus: _paymentStatus,
        items: _cartItems,
        paidAmount: effectivePaidAmount,
        notes: _notes.trim().isNotEmpty ? _notes.trim() : null,
      );

      // Successfully processed: clear active cart
      _cartItems.clear();
      _selectedShop = null;
      _paymentStatus = 'paid';
      _customPaidAmount = null;
      _notes = '';

      final actor = _saleService.currentSalesmanId;
      if (actor != null) await loadTodaySales(actor);
      return saleId;
    } catch (e) {
      _submitError = e.toString();
      rethrow;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  /// Load today's sales for the authenticated salesman.
  Future<void> loadTodaySales(String salesmanId) async {
    final request = ++_request;
    if (_loadedFor != salesmanId) _todaySales = [];
    _loadedFor = salesmanId;
    _isLoadingToday = true;
    _todayError = null;
    notifyListeners();

    try {
      final rows = await _saleService.getTodaySales(salesmanId: salesmanId);
      if (request == _request) _todaySales = rows;
    } catch (e) {
      if (request == _request) {
        _todaySales = [];
        _todayError = e.toString();
      }
    } finally {
      if (request == _request) {
        _isLoadingToday = false;
        notifyListeners();
      }
    }
  }
}
