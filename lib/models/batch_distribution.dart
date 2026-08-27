import '../utils/app_constants.dart';

/// Model representing a distribution destination (shop sale) of a product batch.
/// Used for batch recall investigations and audit reports.
class BatchDistributionModel {
  final String shopId;
  final String shopName;
  final String ownerName;
  final String phone;
  final String city;
  final String address;
  final int quantitySupplied;
  final double unitPrice;
  final double subtotal;
  final String saleId;
  final DateTime saleDate;
  final String paymentStatus;
  final String salesmanName;

  const BatchDistributionModel({
    required this.shopId,
    required this.shopName,
    required this.ownerName,
    required this.phone,
    required this.city,
    required this.address,
    required this.quantitySupplied,
    required this.unitPrice,
    required this.subtotal,
    required this.saleId,
    required this.saleDate,
    required this.paymentStatus,
    required this.salesmanName,
  });

  String get formattedSubtotal =>
      '${AppConstants.currency} ${subtotal.toStringAsFixed(2)}';

  factory BatchDistributionModel.fromJson(Map<String, dynamic> json) {
    return BatchDistributionModel(
      shopId: json['shop_id'] as String? ?? '',
      shopName: json['shop_name'] as String? ?? 'Unknown Shop',
      ownerName: json['owner_name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      city: json['city'] as String? ?? '',
      address: json['address'] as String? ?? '',
      quantitySupplied: _toInt(json['quantity_supplied']),
      unitPrice: _toDouble(json['unit_price']),
      subtotal: _toDouble(json['subtotal']),
      saleId: json['sale_id'] as String? ?? '',
      saleDate: json['sale_date'] != null
          ? DateTime.tryParse(json['sale_date'] as String) ?? DateTime.now()
          : DateTime.now(),
      paymentStatus: json['payment_status'] as String? ?? 'paid',
      salesmanName: json['salesman_name'] as String? ?? 'Unknown',
    );
  }

  static double _toDouble(dynamic val, [double defaultValue = 0.0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? defaultValue;
    return defaultValue;
  }

  static int _toInt(dynamic val, [int defaultValue = 0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? defaultValue;
    return defaultValue;
  }
}
