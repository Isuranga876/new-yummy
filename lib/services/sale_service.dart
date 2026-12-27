import '../utils/business_time.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/cart_item.dart';
import '../models/sale.dart';
import 'supabase_service.dart';

/// Service managing Sales Transactions, Invoicing, and Multi-Filter History.
class SaleService {
  String? get currentSalesmanId => _client?.auth.currentUser?.id;

  final SupabaseClient? _override;
  SaleService({SupabaseClient? client}) : _override = client;
  SupabaseClient? get _client =>
      _override ??
      (SupabaseService.isInitialized ? SupabaseService.client : null);

  static double invoiceTotal(List<CartItem> items) =>
      items.fold<int>(
        0,
        (sum, item) => sum + (item.product.price * 100).round() * item.quantity,
      ) /
      100;

  static void validatePayment(String status, double amount, double total) {
    if (!amount.isFinite ||
        amount < 0 ||
        amount > total ||
        double.parse(amount.toStringAsFixed(2)) != amount) {
      throw 'Enter a valid payment with up to two decimal places.';
    }
    final valid = switch (status) {
      'paid' => amount == total,
      'credit' => amount == 0,
      'partial' => amount > 0 && amount < total,
      _ => false,
    };
    if (!valid) {
      throw 'Payment amount does not match the selected payment mode.';
    }
  }

  /// Execute atomic sale creation via Supabase RPC `create_sale_transaction`.
  /// Performs row locking, stock validation, partial/full payment recording,
  /// FIFO batch deduction, and bill generation.
  Future<String> createSale({
    required String shopId,
    required String paymentStatus,
    required List<CartItem> items,
    required double paidAmount,
    String? notes,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    if (items.isEmpty) {
      throw 'Cannot create a sale with an empty cart.';
    }

    validatePayment(paymentStatus, paidAmount, invoiceTotal(items));
    try {
      final itemsPayload = items.map((item) {
        return {'product_id': item.product.id, 'quantity': item.quantity};
      }).toList();

      final result = await client.rpc(
        'create_sale_transaction',
        params: {
          'p_shop_id': shopId,
          'p_payment_status': paymentStatus.toLowerCase(),
          'p_items': itemsPayload,
          'p_notes': (notes != null && notes.trim().isNotEmpty)
              ? notes.trim()
              : null,
          'p_paid_amount': paidAmount,
        },
      );
      return result as String;
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('Insufficient batch stock') ||
          errorMsg.contains('Insufficient stock')) {
        throw 'Stock shortage: One or more selected items do not have enough available stock.';
      }
      if (errorMsg.contains('Shop does not exist or is inactive')) {
        throw 'Selected shop is currently inactive or invalid.';
      }
      throw 'Failed to process sale: $errorMsg';
    }
  }

  /// Fetch full invoice and receipt data for a single sale.
  Future<SaleModel?> getSaleById(String saleId) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final data = await client
          .from('sales')
          .select('''
            *,
            shops(*),
            profiles:salesman_id(full_name, phone),
            sale_items(*, products(name, pack_size, product_code), product_batches(batch_number))
          ''')
          .eq('id', saleId)
          .maybeSingle();

      if (data == null) return null;
      return SaleModel.fromJson(data);
    } catch (e) {
      throw 'Failed to fetch invoice details: ${e.toString()}';
    }
  }

  /// Fetch sales ledger with flexible filtering (salesman, shop, payment status, dates).
  Future<List<SaleModel>> getSales({
    String? salesmanId,
    String? shopId,
    String? paymentStatus,
    DateTime? startDate,
    DateTime? endExclusive,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      // Both sale_id and (sale_id, shop_id) reference sales. Keep the JSON key stable.
      var query = client.from('sales').select('''
        *, shop_payments:shop_payments!phase1_payment_shop(amount,payment_type),
        shops(*),
        profiles:salesman_id(full_name, phone),
        sale_items(*, products(name, pack_size, product_code), product_batches(batch_number))
      ''');

      if (salesmanId != null && salesmanId.isNotEmpty) {
        query = query.eq('salesman_id', salesmanId);
      }

      if (shopId != null && shopId.isNotEmpty) {
        query = query.eq('shop_id', shopId);
      }

      if (paymentStatus != null &&
          paymentStatus.isNotEmpty &&
          paymentStatus != 'all') {
        query = query.eq('payment_status', paymentStatus.toLowerCase());
      }

      if (startDate != null) {
        query = query.gte('created_at', startDate.toUtc().toIso8601String());
      }

      if (endExclusive != null) {
        query = query.lt('created_at', endExclusive.toUtc().toIso8601String());
      }

      final sales = <SaleModel>[];
      while (true) {
        final page = await query
            .order('created_at', ascending: false)
            .order('id')
            .range(sales.length, sales.length + 499);
        if (page.isEmpty) break;
        sales.addAll(page.map(SaleModel.fromJson));
      }
      return sales;
    } on Exception {
      throw 'Sales could not be loaded. Please refresh and try again.';
    }
  }

  Future<List<SaleModel>> getTodaySales({required String salesmanId}) {
    if (salesmanId.trim().isEmpty) throw ArgumentError('Missing salesman ID');
    return getBusinessDaySales(DateTime.now(), salesmanId: salesmanId);
  }

  // Admin ledger uses the same half-open window without a salesman filter.
  Future<List<SaleModel>> getBusinessDaySales(
    DateTime instant, {
    String? salesmanId,
  }) {
    final day = BusinessTime.dayUtc(instant);
    return getSales(
      salesmanId: salesmanId,
      startDate: day.start,
      endExclusive: day.end,
    );
  }
}
