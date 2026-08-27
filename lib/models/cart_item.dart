import '../utils/app_constants.dart';
import 'product.dart';

/// In-memory shopping cart line item for the New Sale / Billing flow.
class CartItem {
  final ProductModel product;
  int quantity;

  CartItem({
    required this.product,
    this.quantity = 1,
  });

  /// Real-time available stock from central catalog
  int get availableStock => product.stockQuantity;

  /// Line subtotal = Unit Price * Quantity
  double get subtotal => product.price * quantity;

  String get formattedSubtotal =>
      '${AppConstants.currency} ${subtotal.toStringAsFixed(2)}';

  String get formattedUnitPrice => product.formattedPrice;

  /// Distinct Product Name + Pack Size identity
  String get displayName => '${product.name} — ${product.packSize}';

  CartItem copyWith({
    ProductModel? product,
    int? quantity,
  }) {
    return CartItem(
      product: product ?? this.product,
      quantity: quantity ?? this.quantity,
    );
  }
}
