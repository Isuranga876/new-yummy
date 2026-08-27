import '../utils/app_constants.dart';

/// Strongly typed model representing a Product Catalog entry in New Yummy.
/// Represents product SKU definitions only (Stock is managed strictly via Batches).
class ProductModel {
  final String id;
  final String productCode;
  final String name;
  final String packSize;
  final double price;
  final int stockQuantity; // Maintained as cached aggregate of active batches
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ProductModel({
    required this.id,
    this.productCode = '',
    required this.name,
    required this.packSize,
    required this.price,
    this.stockQuantity = 0,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  /// Formatted price with currency symbol (e.g. "Rs. 250.00")
  String get formattedPrice =>
      '${AppConstants.currency} ${price.toStringAsFixed(2)}';

  /// Deserialization from Supabase JSON / Map
  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] as String,
      productCode: json['product_code'] as String? ?? '',
      name: json['name'] as String? ?? 'Unnamed Product',
      packSize: json['pack_size'] as String? ?? '',
      price: _toDouble(json['price']),
      stockQuantity: _toInt(json['stock_quantity']),
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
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

  /// Serialization for Supabase insert operations
  Map<String, dynamic> toInsertMap() {
    return {
      'name': name.trim(),
      'pack_size': packSize.trim(),
      'price': price,
      'is_active': isActive,
    };
  }

  ProductModel copyWith({
    String? id,
    String? productCode,
    String? name,
    String? packSize,
    double? price,
    int? stockQuantity,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ProductModel(
      id: id ?? this.id,
      productCode: productCode ?? this.productCode,
      name: name ?? this.name,
      packSize: packSize ?? this.packSize,
      price: price ?? this.price,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
