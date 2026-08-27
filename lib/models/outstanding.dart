import '../utils/app_constants.dart';
import 'shop_payment.dart';

/// Model representing a Shop's Outstanding Balance and Credit Summary.
class ShopOutstandingSummary {
  final String shopId;
  final String? shopName;
  final String? shopCode;
  final double totalCredit;
  final double totalPayments;
  final double currentOutstanding;
  final List<ShopPaymentModel> history;

  const ShopOutstandingSummary({
    required this.shopId,
    this.shopName,
    this.shopCode,
    required this.totalCredit,
    required this.totalPayments,
    required this.currentOutstanding,
    this.history = const [],
  });

  bool get hasOutstanding => currentOutstanding > 0;

  String get formattedCurrentOutstanding =>
      '${AppConstants.currency} ${currentOutstanding.toStringAsFixed(2)}';

  String get formattedTotalCredit =>
      '${AppConstants.currency} ${totalCredit.toStringAsFixed(2)}';

  String get formattedTotalPayments =>
      '${AppConstants.currency} ${totalPayments.toStringAsFixed(2)}';

  factory ShopOutstandingSummary.fromData({
    required String shopId,
    String? shopName,
    String? shopCode,
    required double totalCredit,
    required double totalPayments,
    required double currentOutstanding,
    List<ShopPaymentModel> history = const [],
  }) {
    return ShopOutstandingSummary(
      shopId: shopId,
      shopName: shopName,
      shopCode: shopCode,
      totalCredit: totalCredit,
      totalPayments: totalPayments,
      currentOutstanding: currentOutstanding < 0 ? 0.0 : currentOutstanding,
      history: history,
    );
  }
}
