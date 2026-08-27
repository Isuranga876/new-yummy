/// Model representing an immutable stock movement audit log entry.
class StockMovementModel {
  final String id;
  final String productId;
  final String? productName;
  final String? packSize;
  final String? batchId;
  final String? batchNumber;
  final int quantityChange;
  final String movementType;
  final String? referenceId;
  final String? notes;
  final String? createdByName;
  final DateTime createdAt;

  const StockMovementModel({
    required this.id,
    required this.productId,
    this.productName,
    this.packSize,
    this.batchId,
    this.batchNumber,
    required this.quantityChange,
    required this.movementType,
    this.referenceId,
    this.notes,
    this.createdByName,
    required this.createdAt,
  });

  bool get isRestock => movementType == 'restock';
  bool get isSale => movementType == 'sale';
  bool get isAdjustment => movementType == 'adjustment';

  /// Prominent product identification with pack size (e.g. "Tea — 50 g")
  String get displayName => (productName != null && packSize != null && packSize!.isNotEmpty)
      ? '$productName — $packSize'
      : (productName ?? 'Product');

  factory StockMovementModel.fromJson(Map<String, dynamic> json) {
    String? parsedBatchNum;
    if (json['product_batches'] != null && json['product_batches'] is Map) {
      final rawNum = json['product_batches']['batch_number'];
      parsedBatchNum = rawNum?.toString();
    }

    return StockMovementModel(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      productName: json['products'] != null
          ? (json['products'] is Map ? json['products']['name'] as String? : null)
          : null,
      packSize: json['products'] != null
          ? (json['products'] is Map ? json['products']['pack_size'] as String? : null)
          : null,
      batchId: json['batch_id'] as String?,
      batchNumber: parsedBatchNum,
      quantityChange: (json['quantity_change'] as num?)?.toInt() ?? 0,
      movementType: json['movement_type'] as String? ?? 'adjustment',
      referenceId: json['reference_id'] as String?,
      notes: json['notes'] as String?,
      createdByName: json['profiles'] != null
          ? (json['profiles'] is Map ? json['profiles']['full_name'] as String? : null)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
