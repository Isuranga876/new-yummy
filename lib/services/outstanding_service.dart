import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/outstanding.dart';
import '../models/shop_payment.dart';
import 'supabase_service.dart';

/// Service managing Shop Outstanding Balances, Credit Summaries, and Due Collections.
class OutstandingService {
  SupabaseClient? get _client =>
      SupabaseService.isInitialized ? SupabaseService.client : null;

  /// Fetch the authentic, database-calculated current outstanding balance for a shop.
  Future<double> getShopOutstanding(String shopId) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      // 1. Try atomic RPC shop_current_outstanding
      try {
        final result = await client.rpc('shop_current_outstanding', params: {
          'p_shop_id': shopId,
        });
        return _toDouble(result);
      } catch (_) {
        // Fallback: calculate from sales unpaid totals
        final salesData = await client
            .from('sales')
            .select('total_amount, paid_amount, due_amount, payment_status')
            .eq('shop_id', shopId);

        double totalDue = 0.0;
        for (final item in (salesData as List)) {
          final status = (item['payment_status'] as String? ?? '').toLowerCase();
          final total = _toDouble(item['total_amount']);
          final paid = _toDouble(item['paid_amount']);
          final due = item['due_amount'] != null ? _toDouble(item['due_amount']) : null;

          if (status == 'paid') {
            continue;
          } else if (status == 'credit') {
            totalDue += (due ?? total);
          } else if (due != null && due > 0) {
            totalDue += due;
          } else {
            totalDue += (total - paid);
          }
        }
        return totalDue < 0 ? 0.0 : totalDue;
      }
    } catch (e) {
      throw 'Failed to fetch shop outstanding: ${e.toString()}';
    }
  }

  /// Collect outstanding payment safely via atomic database RPC.
  /// Validates that amount > 0 and amount <= current outstanding.
  Future<double> collectOutstanding({
    required String shopId,
    required double amount,
    String? notes,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    if (amount <= 0) {
      throw 'Payment amount must be greater than zero.';
    }

    try {
      dynamic result;
      try {
        // Try collect_shop_outstanding first
        result = await client.rpc('collect_shop_outstanding', params: {
          'p_shop_id': shopId,
          'p_amount': amount,
          'p_notes': (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
        });
      } catch (err) {
        final errStr = err.toString();
        // Fallback to collect_shop_due
        if (errStr.contains('PGRST202') || errStr.contains('collect_shop_outstanding')) {
          result = await client.rpc('collect_shop_due', params: {
            'p_shop_id': shopId,
            'p_amount': amount,
            'p_notes': (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
          });
        } else {
          rethrow;
        }
      }

      if (result is Map) {
        return _toDouble(result['remaining_outstanding']);
      }
      return (result as num?)?.toDouble() ?? 0.0;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('exceeds current shop outstanding') ||
          msg.contains('exceeds outstanding due') ||
          msg.contains('exceeds')) {
        throw 'Payment cannot exceed current outstanding.';
      }
      throw 'Failed to collect payment: $msg';
    }
  }

  /// Fetch full outstanding summary including total credit, total payments, and history.
  Future<ShopOutstandingSummary> getShopSummary(String shopId) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      // 1. Fetch sales
      final salesData = await client
          .from('sales')
          .select('total_amount, paid_amount, due_amount, payment_status')
          .eq('shop_id', shopId);

      double totalCredit = 0.0;
      for (final s in (salesData as List)) {
        final total = _toDouble(s['total_amount']);
        final paid = _toDouble(s['paid_amount']);
        final due = s['due_amount'] != null ? _toDouble(s['due_amount']) : (total - paid);
        if (due > 0 || s['payment_status'] == 'credit' || s['payment_status'] == 'partial') {
          totalCredit += (due > 0 ? due : total);
        }
      }

      // 2. Fetch payments
      final paymentsData = await client
          .from('shop_payments')
          .select('*, shops(name, shop_code), profiles:salesman_id(full_name)')
          .eq('shop_id', shopId)
          .order('created_at', ascending: false);

      final history = (paymentsData as List)
          .map((json) => ShopPaymentModel.fromJson(json))
          .toList();

      final totalPayments = history.fold<double>(0.0, (sum, p) => sum + p.amount);
      final currentOutstanding = await getShopOutstanding(shopId);

      return ShopOutstandingSummary(
        shopId: shopId,
        totalCredit: totalCredit,
        totalPayments: totalPayments,
        currentOutstanding: currentOutstanding,
        history: history,
      );
    } catch (e) {
      throw 'Failed to load outstanding summary: ${e.toString()}';
    }
  }

  static double _toDouble(dynamic val, [double defaultValue = 0.0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? defaultValue;
    return defaultValue;
  }
}
