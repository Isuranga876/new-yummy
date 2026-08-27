import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sale.dart';
import '../models/shop.dart';
import '../models/shop_payment.dart';
import 'supabase_service.dart';

/// Service responsible for Shop Management, location filtering,
/// transaction & payment histories, and due tracking/collection.
class ShopService {
  SupabaseClient? get _client =>
      SupabaseService.isInitialized ? SupabaseService.client : null;

  /// Fetch all active shops with optional filters for province, district, town, and search.
  /// Also computes outstanding due for each shop safely from sales and payments.
  Future<List<ShopModel>> getShops({
    String? search,
    String? province,
    String? district,
    String? town,
    bool activeOnly = true,
  }) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      var query = client
          .from('shops')
          .select('*, profiles:created_by(full_name)');

      if (activeOnly) {
        query = query.eq('is_active', true);
      }

      if (province != null && province.trim().isNotEmpty && province != 'All') {
        query = query.eq('province', province.trim());
      }

      if (district != null && district.trim().isNotEmpty && district != 'All') {
        query = query.eq('district', district.trim());
      }

      if (town != null && town.trim().isNotEmpty && town != 'All') {
        query = query.eq('city', town.trim());
      }

      final data = await query.order('created_at', ascending: false);
      var rawShops = (data as List)
          .map((json) => ShopModel.fromJson(json))
          .toList();

      // Fetch outstanding due balances for the returned shops
      final duesMap = await _getDuesMapForShops(
        rawShops.map((s) => s.id).toList(),
      );

      var shops = rawShops.map((s) {
        final due = duesMap[s.id] ?? 0.0;
        return s.copyWith(outstandingDue: due);
      }).toList();

      if (search != null && search.trim().isNotEmpty) {
        final queryStr = search.trim().toLowerCase();
        shops = shops.where((s) {
          final code = s.shopCode.toLowerCase();
          final name = s.name.toLowerCase();
          final owner = s.ownerName.toLowerCase();
          final phone = s.phone.toLowerCase();
          final city = s.city.toLowerCase();
          final districtName = s.district.toLowerCase();
          return code.contains(queryStr) ||
              name.contains(queryStr) ||
              owner.contains(queryStr) ||
              phone.contains(queryStr) ||
              city.contains(queryStr) ||
              districtName.contains(queryStr);
        }).toList();
      }

      return shops;
    } catch (e) {
      throw 'Failed to load shops: ${e.toString()}';
    }
  }

  /// Helper to calculate outstanding due for a list of shop IDs:
  /// Outstanding Due = Sum of Unpaid Balances on Sales (Credit + Partial Unpaid) - Total Due Collections.
  /// Fully paid sales (payment_status = 'paid' or due_amount = 0) do NOT add to outstanding due.
  Future<Map<String, double>> _getDuesMapForShops(List<String> shopIds) async {
    final client = _client;
    if (client == null || shopIds.isEmpty) return {};

    try {
      // 1. Total Unpaid Due from Sales per Shop
      final salesData = await client
          .from('sales')
          .select(
            'shop_id, total_amount, paid_amount, due_amount, payment_status',
          )
          .filter('shop_id', 'in', shopIds);

      final salesDueTotals = <String, double>{};
      for (final row in salesData as List) {
        final sid = row['shop_id'] as String;
        final status = (row['payment_status'] ?? '').toString().toLowerCase();
        final totalAmt = _toDouble(row['total_amount']);
        final paidAmt = _toDouble(row['paid_amount']);
        final dueAmt = _toDouble(row['due_amount']);

        double saleDue = 0.0;
        if (status == 'paid') {
          // Full paid sales have 0 outstanding due
          saleDue = 0.0;
        } else if (status == 'credit') {
          saleDue = totalAmt > 0 ? totalAmt : dueAmt;
        } else if (status == 'partial') {
          if (dueAmt > 0) {
            saleDue = dueAmt;
          } else if (totalAmt > paidAmt) {
            saleDue = totalAmt - paidAmt;
          }
        } else {
          // Fallback if status is unassigned
          if (dueAmt > 0) {
            saleDue = dueAmt;
          } else if (totalAmt > paidAmt && paidAmt > 0) {
            saleDue = totalAmt - paidAmt;
          } else if (paidAmt == 0 && totalAmt > 0) {
            saleDue = totalAmt;
          }
        }

        salesDueTotals[sid] = (salesDueTotals[sid] ?? 0.0) + saleDue;
      }

      // 2. Total Subsequent Due Collections per Shop
      final dueCollectionsTotals = <String, double>{};
      try {
        final paymentsData = await client
            .from('shop_payments')
            .select('shop_id, amount, payment_type')
            .filter('shop_id', 'in', shopIds);

        for (final row in paymentsData as List) {
          final sid = row['shop_id'] as String;
          final pType = (row['payment_type'] ?? '').toString().toLowerCase();
          final amt = _toDouble(row['amount']);

          // Only deduct collections specifically collected towards due
          if (pType == 'due_collection') {
            dueCollectionsTotals[sid] =
                (dueCollectionsTotals[sid] ?? 0.0) + amt;
          }
        }
      } catch (_) {
        // If shop_payments table not yet created in Supabase, gracefully ignore
      }

      // 3. Compute Dues
      final dues = <String, double>{};
      for (final sid in shopIds) {
        final totalUnpaidSales = salesDueTotals[sid] ?? 0.0;
        final totalDueCollections = dueCollectionsTotals[sid] ?? 0.0;
        final diff = totalUnpaidSales - totalDueCollections;
        dues[sid] = diff > 0 ? diff : 0.0;
      }

      return dues;
    } catch (_) {
      return {};
    }
  }

  static double _toDouble(dynamic val, [double defaultValue = 0.0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? defaultValue;
    return defaultValue;
  }

  /// Fetch a single shop by its ID with calculated outstanding due.
  Future<ShopModel?> getShopById(String id) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final data = await client
          .from('shops')
          .select('*, profiles:created_by(full_name)')
          .eq('id', id)
          .maybeSingle();

      if (data == null) return null;
      final shop = ShopModel.fromJson(data);

      final duesMap = await _getDuesMapForShops([id]);
      return shop.copyWith(outstandingDue: duesMap[id] ?? 0.0);
    } catch (e) {
      throw 'Failed to load shop details: ${e.toString()}';
    }
  }

  /// Create a new shop in the shared New Yummy database.
  Future<ShopModel> createShop({
    required String name,
    required String ownerName,
    required String phone,
    required String province,
    required String district,
    required String city,
    required String address,
  }) async {
    final client = _client;
    final user = SupabaseService.currentUser;
    if (client == null) throw 'Supabase client is not initialized.';
    if (user == null) throw 'User is not authenticated.';

    try {
      final insertedData = await client
          .from('shops')
          .insert({
            'name': name.trim(),
            'owner_name': ownerName.trim(),
            'phone': phone.trim(),
            'province': province.trim(),
            'district': district.trim(),
            'city': city.trim(),
            'address': address.trim(),
            'created_by': user.id,
            'is_active': true,
          })
          .select('*, profiles:created_by(full_name)')
          .single();

      return ShopModel.fromJson(insertedData);
    } catch (e) {
      throw 'Failed to create shop: ${e.toString()}';
    }
  }

  /// Fetch complete sales transaction history for a specific shop.
  Future<List<SaleModel>> getShopSales(String shopId) async {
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
          .eq('shop_id', shopId)
          .order('created_at', ascending: false);

      return (data as List).map((json) => SaleModel.fromJson(json)).toList();
    } catch (e) {
      throw 'Failed to load shop sales history: ${e.toString()}';
    }
  }

  /// Fetch complete payment & due collection history for a specific shop.
  Future<List<ShopPaymentModel>> getShopPayments(String shopId) async {
    final client = _client;
    if (client == null) throw 'Supabase client is not initialized.';

    try {
      final data = await client
          .from('shop_payments')
          .select('*, shops(name, shop_code), profiles:salesman_id(full_name)')
          .eq('shop_id', shopId)
          .order('created_at', ascending: false);

      return (data as List)
          .map((json) => ShopPaymentModel.fromJson(json))
          .toList();
    } catch (e) {
      throw 'Failed to load shop payment history: ${e.toString()}';
    }
  }

  /// Collect outstanding due safely via the atomic `collect_shop_due` RPC.
  Future<double> collectDue({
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
      final result = await client.rpc(
        'collect_shop_due',
        params: {
          'p_shop_id': shopId,
          'p_amount': amount,
          'p_notes': (notes != null && notes.trim().isNotEmpty)
              ? notes.trim()
              : null,
        },
      );

      return (result as num?)?.toDouble() ?? 0.0;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('exceeds outstanding due')) {
        throw 'Payment amount cannot exceed the current outstanding due.';
      }
      throw 'Failed to collect due: $msg';
    }
  }

  /// Fetch all shops with positive outstanding dues (for Admin/Salesman Due Management).
  Future<List<ShopModel>> getOutstandingDues() async {
    final allShops = await getShops(activeOnly: true);
    return allShops.where((s) => s.hasOutstandingDue).toList();
  }
}
