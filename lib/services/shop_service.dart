import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';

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
  /// Also computes outstanding due for each shop safely using the server balance.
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

      // Continue even when PostgREST caps a page below our requested size.
      final rawShops = <ShopModel>[];
      while (true) {
        final page = await (rawShops.isEmpty
                ? query
                : query.gt('id', rawShops.last.id))
            .order('id')
            .limit(500);
        if (page.isEmpty) break;
        rawShops.addAll(page.map(ShopModel.fromJson));
      }
      rawShops.sort((a, b) {
        final date = (b.createdAt?.microsecondsSinceEpoch ?? 0)
            .compareTo(a.createdAt?.microsecondsSinceEpoch ?? 0);
        return date != 0 ? date : a.id.compareTo(b.id);
      });

      // Fetch outstanding due balances for the returned shops
      final duesMap = await _getDuesMapForShops(
        rawShops.map((s) => s.id).toList(),
      );

      var shops = rawShops.map((s) {
        final due = duesMap[s.id]!;
        return s.copyWith(outstandingDue: due);
      }).toList();

      if (search != null && search.trim().isNotEmpty) {
        final queryStr = search.trim().toLowerCase();
        shops = shops.where((s) {
          final code = s.displayShopCode.toLowerCase();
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

  final Future<dynamic> Function(String, Map<String, dynamic>)? _rpc;
  final String? _actorId;
  ShopService({this._rpc, this._actorId});

  String _pendingKey(String shopId) {
    final actor = _actorId ?? SupabaseService.currentUser?.id;
    if (actor == null) throw StateError('Sign in before collecting payments.');
    return 'pending.collection.$actor.$shopId';
  }

  Future<Map<String, dynamic>?> pendingCollection(String shopId) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_pendingKey(shopId));
    return stored == null ? null : jsonDecode(stored) as Map<String, dynamic>;
  }

  Future<dynamic> _call(String name, Map<String, dynamic> params) {
    if (_rpc != null) return _rpc(name, params);
    final client = _client;
    if (client == null) throw StateError('Supabase client is not initialized.');
    return client.rpc(name, params: params);
  }

  static double _money(dynamic value) {
    final n = value is num
        ? value.toDouble()
        : value is String
        ? double.tryParse(value)
        : null;
    if (n == null ||
        !n.isFinite ||
        n < 0 ||
        double.parse(n.toStringAsFixed(2)) != n) {
      throw const FormatException('Invalid monetary value from server.');
    }
    return n;
  }

  Future<double> getShopOutstanding(String shopId) async =>
      _money(await _call('shop_current_outstanding', {'p_shop_id': shopId}));

  Future<Map<String, double>> _getDuesMapForShops(List<String> ids) async {
    final balances = <String, double>{};
    // Bound concurrent requests until a bulk RPC is available.
    for (var i = 0; i < ids.length; i += 8) {
      await Future.wait(
        ids.skip(i).take(8).map((id) async {
          balances[id] = await getShopOutstanding(id);
        }),
      );
    }
    return balances;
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

      return shop.copyWith(outstandingDue: await getShopOutstanding(id));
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

  static final _pending = <String>{};
  static String newRequestId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static bool validAmount(double amount) =>
      amount.isFinite &&
      amount > 0 &&
      amount <= 99999999.99 &&
      double.parse(amount.toStringAsFixed(2)) == amount;

  Future<double> collectDue({
    required String shopId,
    required double amount,
    String? notes,
    String? requestId,
  }) async {
    if (!validAmount(amount)) {
      throw ArgumentError(
        'Enter a positive amount with up to two decimal places.',
      );
    }
    if (!_pending.add(shopId)) {
      throw StateError('Collection already in progress.');
    }
    try {
      final key = _pendingKey(shopId);
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(key);
      final normalizedNotes = notes == null || notes.trim().isEmpty
          ? null
          : notes.trim();
      final params = stored == null
          ? <String, dynamic>{
              'p_shop_id': shopId,
              'p_amount': amount,
              'p_notes': normalizedNotes,
              'p_request_id': requestId ?? newRequestId(),
            }
          : jsonDecode(stored) as Map<String, dynamic>;
      if (params['p_amount'] != amount ||
          params['p_notes'] != normalizedNotes ||
          params['p_shop_id'] != shopId) {
        throw StateError(
          'Resolve the previous collection before starting another.',
        );
      }
      if (stored == null && !await prefs.setString(key, jsonEncode(params))) {
        throw StateError('Cannot save payment request.');
      }
      if (_pendingKey(shopId) != key) throw StateError('Account changed.');
      final dynamic result;
      try {
        result = await _call('collect_shop_due_once', params);
      } on PostgrestException catch (error) {
        // A business-rule exception rolls back the transaction. Transport
        // errors and unreadable receipts must retain the exact pending payload.
        if (error.code == 'P0001' &&
            (stored == null ||
                error.message.contains('exceeds outstanding due')) &&
            !error.message.contains('conflict')) {
          await prefs.remove(key);
        }
        rethrow;
      }
      if (result is! Map ||
          result['shop_id'] != shopId ||
          _money(result['collected_amount']) != amount) {
        throw const FormatException('Unexpected collection receipt.');
      }
      final remaining = _money(result['remaining_outstanding']);
      if (!await prefs.remove(key)) {
        throw StateError('Could not clear payment request.');
      }
      return remaining;
    } on PostgrestException catch (e) {
      if (e.message.contains('exceeds')) {
        throw 'Payment cannot exceed current outstanding.';
      }
      rethrow;
    } finally {
      _pending.remove(shopId);
    }
  }

  /// Fetch all shops with positive outstanding dues (for Admin/Salesman Due Management).
  Future<List<ShopModel>> getOutstandingDues() async {
    final allShops = await getShops(activeOnly: true);
    return allShops.where((s) => s.hasOutstandingDue).toList();
  }
}
