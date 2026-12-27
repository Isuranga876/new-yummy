import '../utils/app_constants.dart';
import 'sale_item.dart';
import 'shop.dart';

/// Master Sale Invoice Model for New Yummy.
class SaleModel {
  final String id;
  final String salesmanId;
  final String shopId;
  final double totalAmount;
  final double paidAmount;
  final double dueAmount;
  // paidAmount also includes subsequent collections. Only the ledger loads payments.
  final double? immediatePayment;
  final String paymentStatus; // 'paid', 'partial', or 'credit'
  final String? notes;
  final DateTime? createdAt;

  // Joined relations
  final ShopModel? shop;
  final String? salesmanName;
  final String? salesmanPhone;
  final List<SaleItemModel> items;

  const SaleModel({
    required this.id,
    required this.salesmanId,
    required this.shopId,
    required this.totalAmount,
    this.paidAmount = 0.0,
    this.immediatePayment,
    this.dueAmount = 0.0,
    required this.paymentStatus,
    this.notes,
    this.createdAt,
    this.shop,
    this.salesmanName,
    this.salesmanPhone,
    this.items = const [],
  });

  bool get isPaid => paymentStatus.toLowerCase() == 'paid';
  bool get isPartial => paymentStatus.toLowerCase() == 'partial';
  bool get isCredit => paymentStatus.toLowerCase() == 'credit';

  String get formattedTotal =>
      '${AppConstants.currency} ${totalAmount.toStringAsFixed(2)}';

  String get formattedPaid =>
      '${AppConstants.currency} ${paidAmount.toStringAsFixed(2)}';

  String get formattedDue =>
      '${AppConstants.currency} ${dueAmount.toStringAsFixed(2)}';

  int get totalItemsCount =>
      items.fold<int>(0, (sum, item) => sum + item.quantity);

  factory SaleModel.fromJson(Map<String, dynamic> json) {
    // Nested shop relation
    ShopModel? shop;
    if (json['shops'] != null && json['shops'] is Map<String, dynamic>) {
      shop = ShopModel.fromJson(json['shops'] as Map<String, dynamic>);
    }

    // Nested salesman profile relation
    String? salesmanName;
    String? salesmanPhone;
    if (json['profiles'] != null && json['profiles'] is Map<String, dynamic>) {
      final profileObj = json['profiles'] as Map<String, dynamic>;
      salesmanName = profileObj['full_name'] as String?;
      salesmanPhone = profileObj['phone'] as String?;
    }

    // Nested sale items
    List<SaleItemModel> items = [];
    if (json['sale_items'] != null && json['sale_items'] is List) {
      items = (json['sale_items'] as List)
          .map(
            (itemJson) =>
                SaleItemModel.fromJson(itemJson as Map<String, dynamic>),
          )
          .toList();
    }

    final total = _toDouble(json['total_amount']);
    final rawPaid = json['paid_amount'] != null
        ? _toDouble(json['paid_amount'])
        : null;
    final rawDue = json['due_amount'] != null
        ? _toDouble(json['due_amount'])
        : null;
    final status = json['payment_status'] as String? ?? 'paid';

    final effectivePaid = rawPaid ?? (status == 'paid' ? total : 0.0);
    final effectiveDue = rawDue ?? (status == 'credit' ? total : 0.0);

    return SaleModel(
      id: json['id'] as String,
      salesmanId: json['salesman_id'] as String,
      shopId: json['shop_id'] as String,
      totalAmount: total,
      paidAmount: effectivePaid,
      immediatePayment: (json['shop_payments'] as List?)
          ?.where((p) => p['payment_type'] == 'sale_payment')
          .fold<double>(0, (sum, p) => sum + _toDouble(p['amount'])),
      dueAmount: effectiveDue,
      paymentStatus: status,
      notes: json['notes'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      shop: shop,
      salesmanName: salesmanName,
      salesmanPhone: salesmanPhone,
      items: items,
    );
  }

  static double _toDouble(dynamic val, [double defaultValue = 0.0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? defaultValue;
    return defaultValue;
  }
}
