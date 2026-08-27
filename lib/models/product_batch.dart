/// Model representing a received inventory batch of a product.
/// Serves as the single source of truth for stock quantities.
class ProductBatchModel {
  final String id;
  final String productId;
  final String? productName;
  final String? packSize;
  final int batchNumber;
  final int initialQuantity;
  final int currentQuantity;
  final DateTime receivedAt;
  final String? notes;
  final String? createdBy;
  final DateTime createdAt;

  const ProductBatchModel({
    required this.id,
    required this.productId,
    this.productName,
    this.packSize,
    required this.batchNumber,
    required this.initialQuantity,
    required this.currentQuantity,
    required this.receivedAt,
    this.notes,
    this.createdBy,
    required this.createdAt,
  });

  /// Formatted batch label (e.g. "Batch #1")
  String get displayBatchNumber => 'Batch #$batchNumber';

  /// Prominent product identification with pack size (e.g. "Tea — 50 g")
  String get displayName => (productName != null && packSize != null && packSize!.isNotEmpty)
      ? '$productName — $packSize'
      : (productName ?? 'Product');

  /// Computed helpers
  bool get isDepleted => currentQuantity <= 0;
  int get soldQuantity => initialQuantity - currentQuantity;
  double get utilizationPercentage =>
      initialQuantity > 0 ? (soldQuantity / initialQuantity) * 100 : 0.0;

  factory ProductBatchModel.fromJson(Map<String, dynamic> json) {
    final rawBatch = json['batch_number'];
    int parsedBatch = 1;
    if (rawBatch is int) {
      parsedBatch = rawBatch;
    } else if (rawBatch is num) {
      parsedBatch = rawBatch.toInt();
    } else if (rawBatch is String) {
      parsedBatch = int.tryParse(rawBatch) ??
          int.tryParse(rawBatch.replaceAll(RegExp(r'[^0-9]'), '')) ??
          1;
    }

    return ProductBatchModel(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      productName: json['products'] != null
          ? (json['products'] is Map ? json['products']['name'] as String? : null)
          : null,
      packSize: json['products'] != null
          ? (json['products'] is Map ? json['products']['pack_size'] as String? : null)
          : null,
      batchNumber: parsedBatch,
      initialQuantity: _toInt(json['initial_quantity']),
      currentQuantity: _toInt(json['current_quantity']),
      receivedAt: json['received_at'] != null
          ? DateTime.tryParse(json['received_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      notes: json['notes'] as String?,
      createdBy: json['created_by'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  static int _toInt(dynamic val, [int defaultValue = 0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? defaultValue;
    return defaultValue;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'product_id': productId,
      'batch_number': batchNumber,
      'initial_quantity': initialQuantity,
      'current_quantity': currentQuantity,
      'received_at': receivedAt.toIso8601String(),
      'notes': notes,
    };
  }
}
