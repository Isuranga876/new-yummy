import '../utils/app_constants.dart';

/// Model representing a payment transaction record in public.shop_payments.
/// Captures both initial sale payments and subsequent due collections.
class ShopPaymentModel {
  final String id;
  final String shopId;
  final String? saleId;
  final String salesmanId;
  final double amount;
  final String paymentType; // 'sale_payment' or 'due_collection'
  final String? notes;
  final DateTime? createdAt;

  // Joined metadata
  final String? shopName;
  final String? shopCode;
  final String? salesmanName;

  const ShopPaymentModel({
    required this.id,
    required this.shopId,
    this.saleId,
    required this.salesmanId,
    required this.amount,
    required this.paymentType,
    this.notes,
    this.createdAt,
    this.shopName,
    this.shopCode,
    this.salesmanName,
  });

  bool get isSalePayment => paymentType == 'sale_payment';
  bool get isDueCollection => paymentType == 'due_collection';

  String get displayPaymentType {
    if (isSalePayment) return 'Sale Payment';
    if (isDueCollection) return 'Due Collection';
    return paymentType.toUpperCase();
  }

  String get formattedAmount =>
      '${AppConstants.currency} ${amount.toStringAsFixed(2)}';

  factory ShopPaymentModel.fromJson(Map<String, dynamic> json) {
    // Nested shop relation
    String? shopName;
    String? shopCode;
    if (json['shops'] != null && json['shops'] is Map<String, dynamic>) {
      shopName = json['shops']['name'] as String?;
      shopCode = json['shops']['shop_code'] as String?;
    }

    // Nested salesman profile relation
    String? salesmanName;
    if (json['profiles'] != null && json['profiles'] is Map<String, dynamic>) {
      salesmanName = json['profiles']['full_name'] as String?;
    }

    return ShopPaymentModel(
      id: json['id'] as String,
      shopId: json['shop_id'] as String,
      saleId: json['sale_id'] as String?,
      salesmanId: json['salesman_id'] as String,
      amount: _toDouble(json['amount']),
      paymentType: json['payment_type'] as String? ?? 'sale_payment',
      notes: json['notes'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      shopName: shopName,
      shopCode: shopCode,
      salesmanName: salesmanName,
    );
  }

  static double _toDouble(dynamic val, [double defaultValue = 0.0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? defaultValue;
    return defaultValue;
  }
}
