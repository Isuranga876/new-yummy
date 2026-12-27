import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:newyummy/models/cart_item.dart';
import 'package:newyummy/models/product.dart';
import 'package:newyummy/models/sale.dart';
import 'package:newyummy/models/shop.dart';
import 'package:newyummy/providers/sale_provider.dart';
import 'package:newyummy/services/sale_service.dart';
import 'package:newyummy/utils/business_time.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const stamp = '2026-12-27T19:38:24+00:00';
final invoice = <String, dynamic>{
  'id': 'invoice',
  'shop_id': 'store',
  'salesman_id': 'seller',
  'created_at': stamp,
  'total_amount': 9000,
  'paid_amount': 7500,
  'due_amount': 1500,
  'payment_status': 'partial',
  'shops': {'id': 'store', 'name': 'Sunil Stores'},
  'shop_payments': [
    {'payment_type': 'sale_payment', 'amount': 7500},
  ],
};

class FakeSales extends SaleService {
  @override
  String get currentSalesmanId => 'seller';
  bool saved = false, fail = false;
  Completer<List<SaleModel>>? pending;
  @override
  Future<String> createSale({
    required String shopId,
    required String paymentStatus,
    required List<CartItem> items,
    required double paidAmount,
    String? notes,
  }) async {
    saved = true;
    return 'invoice';
  }

  @override
  Future<List<SaleModel>> getTodaySales({required String salesmanId}) async {
    if (fail) throw StateError('report offline');
    if (!saved && pending != null) return pending!.future;
    return saved && salesmanId == 'seller' ? [SaleModel.fromJson(invoice)] : [];
  }
}

SaleProvider cart(FakeSales sales) => SaleProvider(saleService: sales)
  ..selectShop(ShopModel.fromJson(invoice['shops']))
  ..addToCart(
    const ProductModel(
      id: 'p',
      name: 'Item',
      packSize: '1',
      price: 9000,
      stockQuantity: 1,
    ),
  )
  ..setCustomPaidAmount(7500);

void main() {
  test('invoice UTC stays intact and displays in Colombo', () {
    final sale = SaleModel.fromJson(invoice);
    expect(sale.createdAt!.isUtc, isTrue);
    expect(BusinessTime.stamp(sale.createdAt!), '28/12/2026  01:08:24');
    expect(
      BusinessTime.stamp(DateTime.parse('2026-12-28T01:08:24+05:30')),
      '28/12/2026  01:08:24',
    );
    expect(sale.createdAt, DateTime.utc(2026, 12, 27, 19, 38, 24));
  });
  test(
    'Colombo midnight inclusive, next midnight exclusive, including year rollover',
    () {
      for (final start in [
        DateTime.utc(2026, 12, 27, 18, 30),
        DateTime.utc(2026, 12, 31, 18, 30),
      ]) {
        final end = start.add(const Duration(days: 1));
        const tick = Duration(microseconds: 1);
        expect(BusinessTime.dayUtc(start.subtract(tick)).end, start);
        expect(BusinessTime.dayUtc(start), (start: start, end: end));
        expect(BusinessTime.dayUtc(end.subtract(tick)).start, start);
        expect(BusinessTime.dayUtc(end).start, end);
      }
    },
  );
  test(
    'PostgREST sends UTC boundaries, seller equality only for salesman, paginates',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(() async {
        await client.dispose();
        await server.close(force: true);
      });
      final requests = <Uri>[];
      server.listen((r) async {
        requests.add(r.uri);
        r.response.headers.contentType = ContentType.json;
        r.response.write(jsonEncode(requests.length.isOdd ? [invoice] : []));
        await r.response.close();
      });
      final service = SaleService(client: client);
      for (final seller in ['seller', null]) {
        final rows = await service.getBusinessDaySales(
          DateTime.parse(stamp),
          salesmanId: seller,
        );
        expect(rows.single.immediatePayment, 7500);
        expect(
          requests.last.queryParameters['salesman_id'],
          seller == null ? null : 'eq.seller',
        );
        expect(requests.last.queryParameters['offset'], '1');
      }
      expect(requests.length, 4);
      for (final r in requests) {
        expect(
          r.queryParametersAll['created_at'],
          unorderedEquals([
            'gte.2026-12-27T18:30:00.000Z',
            'lt.2026-12-28T18:30:00.000Z',
          ]),
        );
        expect(
          r.queryParameters['select'],
          contains(
            'shop_payments:shop_payments!phase1_payment_shop(amount,payment_type)',
          ),
        );
      }
    },
  );
  test(
    'PGRST201 is safe to display and refresh restores Sunil Stores totals',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(() async {
        await client.dispose();
        await server.close(force: true);
      });
      var unavailable = true;
      server.listen((request) async {
        final query = request.uri.queryParameters;
        final response = request.response;
        response.headers.contentType = ContentType.json;
        if (unavailable ||
            !(query['select'] ?? '').contains(
              'shop_payments:shop_payments!phase1_payment_shop(amount,payment_type)',
            )) {
          response.statusCode = 300;
          response.write(
            jsonEncode({
              'code': 'PGRST201',
              'message':
                  'More than one relationship between sales and shop_payments',
              'details': ['phase1_payment_shop', 'shop_payments_sale_id_fkey'],
              'hint': 'Specify the relationship',
            }),
          );
        } else {
          response.write(jsonEncode(query['offset'] == '0' ? [invoice] : []));
        }
        await response.close();
      });
      final service = SaleService(client: client);
      final provider = SaleProvider(saleService: service);
      addTearDown(provider.dispose);
      const message =
          'Sales could not be loaded. Please refresh and try again.';
      await provider.loadTodaySales('seller');
      expect(provider.todayError, message);
      await expectLater(service.getSales(), throwsA(equals(message)));
      unavailable = false;
      await provider.loadTodaySales('seller');
      expect(provider.todayError, isNull);
      expect(provider.todaySales.single.shop?.name, 'Sunil Stores');
      expect(
        [
          provider.todayBillsCount,
          provider.todayShopsCount,
          provider.todayRevenue,
          provider.todayPaidRevenue,
          provider.todayCreditRevenue,
        ],
        [1, 1, 9000, 7500, 1500],
      );
    },
  );
  test('later collections do not inflate payment at sale', () {
    final sale = SaleModel.fromJson({
      ...invoice,
      'paid_amount': 8000,
      'due_amount': 1000,
      'shop_payments': [
        {'payment_type': 'sale_payment', 'amount': '7500.00'},
        {'payment_type': 'due_collection', 'amount': 500},
      ],
    });
    expect(
      [sale.totalAmount, sale.immediatePayment, sale.dueAmount],
      [9000, 7500, 1000],
    );
    expect(
      SaleModel.fromJson({
        ...invoice,
        'shop_payments': [
          {'payment_type': 'due_collection', 'amount': 7500},
        ],
      }).immediatePayment,
      0,
    );
  });
  test(
    'saving refreshes the authenticated summary and supersedes stale responses',
    () async {
      final service = FakeSales()..pending = Completer();
      final provider = cart(service);
      final stale = provider.loadTodaySales('seller');
      expect(await provider.submitSale(), 'invoice');
      service.pending!.complete([]);
      await stale;
      expect(
        [
          provider.todayBillsCount,
          provider.todayShopsCount,
          provider.todayRevenue,
          provider.todayPaidRevenue,
          provider.todayCreditRevenue,
        ],
        [1, 1, 9000, 7500, 1500],
      );
    },
  );
  test(
    'failed summary read never turns a saved sale into a failed submission',
    () async {
      final provider = cart(FakeSales()..fail = true);
      expect(await provider.submitSale(), 'invoice');
      expect(provider.todayError, contains('offline'));
      expect(provider.submitError, isNull);
    },
  );
}
