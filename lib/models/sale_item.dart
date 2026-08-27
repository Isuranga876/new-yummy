import '../utils/app_constants.dart';

/// Line item for a Sale Invoice, capturing product snapshot and batch traceability.
class SaleItemModel {
  final String id;
  final String saleId;
  final String productId;
  final String? batchId;
  final int quantity;
  final double unitPrice;
  final double subtotal;
  final DateTime? createdAt;

  // Joined metadata
  final String? productName;
  final String? packSize;
  final String? productCode;
  final int? batchNumber;

  const SaleItemModel({
    required this.id,
    required this.saleId,
    required this.productId,
    this.batchId,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
    this.createdAt,
    this.productName,
    this.packSize,
    this.productCode,
    this.batchNumber,
  });

  /// Full descriptive product name (e.g. "Tea (50 g)")
  String get fullDisplayName {
    if (productName != null && packSize != null && packSize!.isNotEmpty) {
      return '$productName — $packSize';
    }
    return productName ?? 'Unknown Product';
  }

  String get formattedUnitPrice =>
      '${AppConstants.currency} ${unitPrice.toStringAsFixed(2)}';

  String get formattedSubtotal =>
      '${AppConstants.currency} ${subtotal.toStringAsFixed(2)}';

  factory SaleItemModel.fromJson(Map<String, dynamic> json) {
    // Nested product details if joined
    final productObj = json['products'] as Map<String, dynamic>?;
    final batchObj = json['product_batches'] as Map<String, dynamic>?;

    return SaleItemModel(
      id: json['id'] as String,
      saleId: json['sale_id'] as String,
      productId: json['product_id'] as String,
      batchId: json['batch_id'] as String?,
      quantity: _toInt(json['quantity']),
      unitPrice: _toDouble(json['unit_price']),
      subtotal: _toDouble(json['subtotal']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      productName: productObj?['name'] as String?,
      packSize: productObj?['pack_size'] as String?,
      productCode: productObj?['product_code'] as String?,
      batchNumber: batchObj != null ? _toInt(batchObj['batch_number']) : null,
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
