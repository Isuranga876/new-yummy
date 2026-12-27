import '../models/outstanding.dart';
import 'shop_service.dart';

class OutstandingService {
  final ShopService _shops;
  OutstandingService({ShopService? shops}) : _shops = shops ?? ShopService();

  Future<double> getShopOutstanding(String shopId) =>
      _shops.getShopOutstanding(shopId);

  Future<double> collectOutstanding({
    required String shopId,
    required double amount,
    String? notes,
  }) => _shops.collectDue(shopId: shopId, amount: amount, notes: notes);

  /// Fetch full outstanding summary including total credit, total payments, and history.
  Future<ShopOutstandingSummary> getShopSummary(String shopId) async {
    try {
      final history = await _shops.getShopPayments(shopId);
      final totalPayments = history.fold<double>(
        0.0,
        (sum, p) => sum + p.amount,
      );
      final currentOutstanding = await getShopOutstanding(shopId);

      return ShopOutstandingSummary(
        shopId: shopId,
        totalCredit:
            currentOutstanding +
            history
                .where((p) => p.isDueCollection)
                .fold<double>(0, (sum, p) => sum + p.amount),
        totalPayments: totalPayments,
        currentOutstanding: currentOutstanding,
        history: history,
      );
    } catch (e) {
      throw 'Failed to load outstanding summary: ${e.toString()}';
    }
  }
}
