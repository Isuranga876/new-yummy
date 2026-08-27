import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/cart_item.dart';
import '../models/sale.dart';
import 'supabase_service.dart';

/// Service managing Sales Transactions, Invoicing, and Multi-Filter History.
class SaleService {
  SupabaseClient? get _client =>
      SupabaseService.isInitialized ? SupabaseService.client : null;

  /// Execute atomic sale creation via Supabase RPC `create_sale_transaction`.
  /// Performs row locking, stock validation, partial/full payment recording,
  /// FIFO batch deduction, and bill generation.
  Future<String> createSale({
    required String shopId,
    required String paymentStatus,
    required List<CartItem> items,
    double? paidAmount,
    String? notes,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    if (items.isEmpty) {
      throw 'Cannot create a sale with an empty cart.';
    }

    try {
      final itemsPayload = items.map((item) {
        return {
          'product_id': item.product.id,
          'quantity': item.quantity,
        };
      }).toList();

      dynamic result;
      try {
        // Try Step 08 version with 5 parameters (supporting partial payments)
        result = await client.rpc('create_sale_transaction', params: {
          'p_shop_id': shopId,
          'p_payment_status': paymentStatus.toLowerCase(),
          'p_items': itemsPayload,
          'p_notes': (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
          'p_paid_amount': paidAmount,
        });
      } catch (rpcErr) {
        final errStr = rpcErr.toString();
        // If Supabase schema does not have the 5th parameter (p_paid_amount), fallback to 4-parameter RPC
        if (errStr.contains('PGRST202') || errStr.contains('p_paid_amount')) {
          result = await client.rpc('create_sale_transaction', params: {
            'p_shop_id': shopId,
            'p_payment_status': paymentStatus.toLowerCase(),
            'p_items': itemsPayload,
            'p_notes': (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
          });
        } else {
          rethrow;
        }
      }

      return result.toString();
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('Insufficient batch stock') ||
          errorMsg.contains('Insufficient stock')) {
        throw 'Stock shortage: One or more selected items do not have enough available stock.';
      }
      if (errorMsg.contains('Shop does not exist or is inactive')) {
        throw 'Selected shop is currently inactive or invalid.';
      }
      if (errorMsg.contains('Invalid payment status: partial') ||
          errorMsg.contains('check_payment_status')) {
        throw 'Partial Payment requires the Step 08 SQL migration. Please run step_08_shop_payment_history.sql in Supabase SQL Editor.';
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
    DateTime? endDate,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      var query = client.from('sales').select('''
        *,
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

      if (paymentStatus != null && paymentStatus.isNotEmpty && paymentStatus != 'all') {
        query = query.eq('payment_status', paymentStatus.toLowerCase());
      }

      if (startDate != null) {
        query = query.gte('created_at', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('created_at', endDate.toIso8601String());
      }

      final data = await query.order('created_at', ascending: false);
      return (data as List).map((json) => SaleModel.fromJson(json)).toList();
    } catch (e) {
      throw 'Failed to fetch sales: ${e.toString()}';
    }
  }

  /// Fetch today's sales for a specific salesman.
  Future<List<SaleModel>> getTodaySales({required String salesmanId}) async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day, 0, 0, 0);
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

    return getSales(
      salesmanId: salesmanId,
      startDate: startOfDay,
      endDate: endOfDay,
    );
  }
}
