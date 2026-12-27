import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/batch_distribution.dart';
import '../models/product_batch.dart';
import '../models/stock_movement.dart';
import 'supabase_service.dart';

/// Service responsible for Batch-Based Central Inventory operations,
/// receiving stock batches, and traceability/recall lookups.
class StockService {
  SupabaseClient? get _client =>
      SupabaseService.isInitialized ? SupabaseService.client : null;

  /// Fetch all product batches with product names and pack sizes.
  Future<List<ProductBatchModel>> getAllBatches({
    bool nonDepletedOnly = false,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      var query = client
          .from('product_batches')
          .select('*, products(name, pack_size)');

      if (nonDepletedOnly) {
        query = query.gt('current_quantity', 0);
      }

      final data = await query.order('received_at', ascending: false);
      return (data as List)
          .map((json) => ProductBatchModel.fromJson(json))
          .toList();
    } catch (e) {
      throw 'Failed to load batches: ${e.toString()}';
    }
  }

  /// Fetch batches for a specific product.
  Future<List<ProductBatchModel>> getBatchesForProduct(String productId) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final data = await client
          .from('product_batches')
          .select('*, products(name, pack_size)')
          .eq('product_id', productId)
          .order('received_at', ascending: false);

      return (data as List)
          .map((json) => ProductBatchModel.fromJson(json))
          .toList();
    } catch (e) {
      throw 'Failed to load product batches: ${e.toString()}';
    }
  }

  /// Save the manual batch number and unit cost in a single transaction.
  Future<String> addStockBatch({
    required String productId,
    required String batchNumber,
    required int quantity,
    required double unitCost,
    String? notes,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    final trimmedNotes = (notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : null;

    try {
      final result = await client.rpc(
        'admin_receive_costed_batch',
        params: {
          'p_product_id': productId,
          'p_batch_number': batchNumber.trim(),
          'p_quantity': quantity,
          'p_unit_cost': unitCost,
          'p_notes': trimmedNotes,
        },
      );
      return result as String;
    } catch (error) {
      throw 'Failed to add stock batch: $error';
    }
  }

  /// Get batch recall & shop distribution report for a specific batch ID.
  Future<List<BatchDistributionModel>> getBatchDistribution(
    String batchId,
  ) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final data = await client.rpc(
        'get_batch_distribution',
        params: {'p_batch_id': batchId},
      );

      return (data as List)
          .map((json) => BatchDistributionModel.fromJson(json))
          .toList();
    } catch (e) {
      throw 'Failed to load batch distribution: ${e.toString()}';
    }
  }

  /// Search batches across the catalog by product name, pack size, or batch number.
  Future<List<ProductBatchModel>> searchBatches(String query) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final all = await getAllBatches();
      final q = query.trim().toLowerCase();
      if (q.isEmpty) return all;

      return all.where((b) {
        final name = (b.productName ?? '').toLowerCase();
        final pack = (b.packSize ?? '').toLowerCase();
        final display = b.displayName.toLowerCase();
        return name.contains(q) ||
            pack.contains(q) ||
            display.contains(q) ||
            b.displayBatchNumber.toLowerCase().contains(q);
      }).toList();
    } catch (e) {
      throw 'Failed to search batches: ${e.toString()}';
    }
  }

  /// Fetch stock movement audit history.
  Future<List<StockMovementModel>> getStockMovements({
    String? productId,
    String? batchId,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      var query = client
          .from('stock_movements')
          .select(
            '*, products(name, pack_size), product_batches(batch_number), profiles(full_name)',
          );

      if (productId != null) {
        query = query.eq('product_id', productId);
      }
      if (batchId != null) {
        query = query.eq('batch_id', batchId);
      }

      final data = await query.order('created_at', ascending: false).limit(100);
      return (data as List)
          .map((json) => StockMovementModel.fromJson(json))
          .toList();
    } catch (e) {
      throw 'Failed to load stock movements: ${e.toString()}';
    }
  }
}
