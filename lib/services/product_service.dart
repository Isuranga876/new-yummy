import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/product.dart';
import 'supabase_service.dart';

/// Service responsible for Product Catalog management.
/// Product registration creates product SKU definitions only (with 0 stock).
/// Stock is received and maintained strictly through Batch Management.
class ProductService {
  SupabaseClient? get _client =>
      SupabaseService.isInitialized ? SupabaseService.client : null;

  /// Fetch product catalog list from Supabase.
  /// If activeOnly is true, only returns active sellable products.
  Future<List<ProductModel>> getProducts({bool activeOnly = false}) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      var query = client.from('products').select();

      if (activeOnly) {
        query = query.eq('is_active', true);
      }

      final data = await query.order('name', ascending: true);
      return (data as List).map((json) => ProductModel.fromJson(json)).toList();
    } catch (e) {
      throw 'Failed to load products: ${e.toString()}';
    }
  }

  /// Convenience method to fetch only active products (used for salesmen).
  Future<List<ProductModel>> getActiveProducts() async {
    return getProducts(activeOnly: true);
  }

  /// Fetch a single product by its unique ID.
  Future<ProductModel?> getProductById(String id) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final data = await client.from('products').select().eq('id', id).maybeSingle();
      if (data == null) return null;
      return ProductModel.fromJson(data);
    } catch (e) {
      throw 'Failed to fetch product: ${e.toString()}';
    }
  }

  ProductModel _saveResult(dynamic data) => ProductModel.fromJson(data as Map<String,dynamic>);

  // Admin data stays out of shared product models and provider caches.
  Future<double?> defaultCost(String id) async {
    final value = await SupabaseService.client.rpc('admin_default_cost', params: {'p_product_id': id});
    return value == null ? null : double.parse(value.toString());
  }

  Future<Map<String,dynamic>> profit(String id) async {
    final result = await SupabaseService.client.rpc('admin_product_profit', params: {'p_product_id': id});
    return result as Map<String,dynamic>;
  }

  /// Register a new product catalog definition.
  /// Generates product definition only with automatically assigned product code.
  Future<ProductModel> createProduct({
    required String name,
    required String packSize,
    required double price,
    required double defaultCost,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      return _saveResult(await client.rpc('admin_save_product', params: {
        'p_product_id': null, 'p_name': name.trim(), 'p_pack_size': packSize,
        'p_price': price, 'p_default_cost': defaultCost,
      }));
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('idx_products_unique_name_pack') ||
          errorMsg.contains('duplicate key')) {
        throw 'A product with name "$name" and pack size "$packSize" is already registered.';
      }
      throw 'Failed to register product: $errorMsg';
    }
  }

  /// Update product catalog metadata (name, packSize, price).
  Future<ProductModel> updateProduct({
    required String id,
    required String name,
    required String packSize,
    required double price,
    required double defaultCost,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      return _saveResult(await client.rpc('admin_save_product', params: {
        'p_product_id': id, 'p_name': name.trim(), 'p_pack_size': packSize,
        'p_price': price, 'p_default_cost': defaultCost,
      }));
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('idx_products_unique_name_pack') ||
          errorMsg.contains('duplicate key')) {
        throw 'Another product with name "$name" and pack size "$packSize" already exists.';
      }
      throw 'Failed to update product: $errorMsg';
    }
  }

  /// Toggle or set active/inactive status of a product (Soft Delete).
  Future<void> setProductActiveStatus(String id, bool isActive) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      await client.from('products').update({
        'is_active': isActive,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
    } catch (e) {
      throw 'Failed to change product status: ${e.toString()}';
    }
  }

  /// Safely and permanently delete a product if it has no historical dependencies.
  /// If it has sales, batches, or stock movements, deletion is rejected.
  Future<void> deleteProductSafely(String id) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      // 1. Try atomic delete via RPC function
      await client.rpc('delete_product_safely', params: {
        'p_product_id': id,
      });
    } catch (e) {
      final errorMsg = e.toString();
      if (errorMsg.contains('PRODUCT_HAS_HISTORY') ||
          errorMsg.contains('23503') ||
          errorMsg.contains('foreign key') ||
          errorMsg.contains('violates foreign key constraint') ||
          errorMsg.contains('transaction history')) {
        throw 'PRODUCT_HAS_HISTORY';
      }

      // 2. Fallback if delete_product_safely RPC is not yet registered in Supabase schema (PGRST202)
      if (errorMsg.contains('PGRST202') ||
          errorMsg.contains('Could not find the function') ||
          errorMsg.contains('schema cache')) {
        try {
          // Check sale_items
          final sales = await client
              .from('sale_items')
              .select('id')
              .eq('product_id', id)
              .limit(1);
          if ((sales as List).isNotEmpty) {
            throw 'PRODUCT_HAS_HISTORY';
          }

          // Check stock_movements
          final movements = await client
              .from('stock_movements')
              .select('id')
              .eq('product_id', id)
              .limit(1);
          if ((movements as List).isNotEmpty) {
            throw 'PRODUCT_HAS_HISTORY';
          }

          // Check product_batches
          final batches = await client
              .from('product_batches')
              .select('id')
              .eq('product_id', id)
              .limit(1);
          if ((batches as List).isNotEmpty) {
            throw 'PRODUCT_HAS_HISTORY';
          }

          // Safe to delete
          await client.from('products').delete().eq('id', id);
          return;
        } catch (innerErr) {
          final innerMsg = innerErr.toString();
          if (innerMsg.contains('PRODUCT_HAS_HISTORY') ||
              innerMsg.contains('23503') ||
              innerMsg.contains('foreign key')) {
            throw 'PRODUCT_HAS_HISTORY';
          }
          throw innerMsg;
        }
      }

      throw errorMsg;
    }
  }
}
