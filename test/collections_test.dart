import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:newyummy/services/sale_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newyummy/services/shop_service.dart';
import 'package:newyummy/services/outstanding_service.dart';
import 'package:newyummy/providers/shop_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('payment modes reject mismatches and invalid precision', () {
    for (final amount in [0.0, -1.0, 1.111, 100.0, 101.0, double.nan]) {
      expect(
        () => SaleService.validatePayment('partial', amount, 100),
        throwsA(isA<String>()),
      );
    }
    expect(
      () => SaleService.validatePayment('paid', 99, 100),
      throwsA(isA<String>()),
    );
    expect(
      () => SaleService.validatePayment('credit', 1, 100),
      throwsA(isA<String>()),
    );
    SaleService.validatePayment('partial', 25, 100);
    SaleService.validatePayment('paid', 0, 0);
  });
  test('lost response survives a new service and isolates accounts', () async {
    final first = ShopService(
      actorId: 'a',
      rpc: (_, _) async => throw TimeoutException('lost'),
    );
    await expectLater(
      first.collectDue(shopId: 's', amount: 5, notes: 'cash'),
      throwsA(isA<TimeoutException>()),
    );
    final saved = await first.pendingCollection('s');
    expect(saved, isNotNull);
    final denied = ShopService(
      actorId: 'a',
      rpc: (_, _) async => throw const PostgrestException(
        message: 'Access denied',
        code: 'P0001',
      ),
    );
    await expectLater(
      denied.collectDue(shopId: 's', amount: 5, notes: 'cash'),
      throwsA(isA<PostgrestException>()),
    );
    expect(await denied.pendingCollection('s'), saved);
    expect(await ShopService(actorId: 'b').pendingCollection('s'), isNull);
    final retry = ShopService(
      actorId: 'a',
      rpc: (name, args) async {
        expect(args, saved);
        return {
          'shop_id': 's',
          'collected_amount': 5,
          'remaining_outstanding': 0,
        };
      },
    );
    await expectLater(
      retry.collectDue(shopId: 's', amount: 6),
      throwsStateError,
    );
    expect(await retry.collectDue(shopId: 's', amount: 5, notes: 'cash'), 0);
    expect(await retry.pendingCollection('s'), isNull);
  });
  test('a retry preserves the request key across timeouts', () async {
    final key = ShopService.newRequestId();
    final calls = <Map<String, dynamic>>[];
    final shops = ShopService(
      actorId: 'actor',
      rpc: (name, args) async {
        calls.add(args);
        throw TimeoutException('offline');
      },
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(
        shops.collectDue(shopId: 's', amount: 1, requestId: key),
        throwsA(isA<TimeoutException>()),
      );
    }
    expect(calls.length, 2);
    for (final params in calls) {
      expect(params['p_request_id'], key);
    }
  });
  test(
    'credit invoice uses server balances after each FIFO collection',
    () async {
      double due = 10000;
      final shops = ShopService(
        actorId: 'actor',
        rpc: (name, args) async {
          expect(args['p_shop_id'], 's');
          if (name == 'shop_current_outstanding') return due.toString();
          expect(name, 'collect_shop_due_once');
          final amount = args['p_amount'] as double;
          if (amount > due) {
            throw const PostgrestException(message: 'exceeds', code: 'P0001');
          }
          due -= amount;
          return {
            'shop_id': 's',
            'collected_amount': amount.toString(),
            'remaining_outstanding': due,
          };
        },
      );
      final provider = ShopProvider(shopService: shops);
      final summary = OutstandingService(shops: shops);
      expect(await summary.getShopOutstanding('s'), 10000);
      await expectLater(
        provider.collectDue(shopId: 's', amount: 10001),
        throwsA(isA<String>()),
      );
      for (final step in [(3000.0, 7000), (2000.0, 5000), (5000.0, 0)]) {
        expect(
          await provider.collectDue(shopId: 's', amount: step.$1),
          step.$2,
        );
        expect(await summary.getShopOutstanding('s'), step.$2);
      }
    },
  );
  test('invalid payments never reach RPC', () async {
    final shops = ShopService(
      actorId: 'actor',
      rpc: (_, _) async => fail('unexpected call'),
    );
    for (final amount in [0.0, -1.0, 0.001, double.nan, double.infinity]) {
      await expectLater(
        shops.collectDue(shopId: 's', amount: amount),
        throwsArgumentError,
      );
    }
  });
  test('malformed receipts and failed reads cannot become zero', () async {
    for (final response in [
      null,
      0,
      {},
      {'shop_id': 'x', 'collected_amount': 1, 'remaining_outstanding': 0},
      {'shop_id': 's', 'collected_amount': 2, 'remaining_outstanding': 0},
      {'shop_id': 's', 'collected_amount': 1, 'remaining_outstanding': 'NaN'},
    ]) {
      final shops = ShopService(
        actorId: 'actor',
        rpc: (_, _) async => response,
      );
      await expectLater(
        shops.collectDue(shopId: 's', amount: 1),
        throwsFormatException,
      );
    }
    final shops = ShopService(
      actorId: 'actor',
      rpc: (_, _) async => throw StateError('offline'),
    );
    await expectLater(shops.getShopOutstanding('s'), throwsStateError);
  });
  test(
    'concurrent submissions share a guard and release it after failure',
    () async {
      final entered = Completer<void>();
      final gate = Completer<dynamic>();
      var calls = 0;
      final shops = ShopService(
        actorId: 'actor',
        rpc: (_, _) {
          if (!entered.isCompleted) entered.complete();
          calls++;
          return gate.future;
        },
      );
      final provider = ShopProvider(shopService: shops);
      final first = provider.collectDue(shopId: 's', amount: 1);
      await expectLater(
        provider.collectDue(shopId: 's', amount: 1),
        throwsStateError,
      );
      await expectLater(
        OutstandingService(
          shops: shops,
        ).collectOutstanding(shopId: 's', amount: 1),
        throwsStateError,
      );
      await entered.future;
      expect(calls, 1);
      gate.complete(null);
      await expectLater(first, throwsFormatException);
      await expectLater(
        provider.collectDue(shopId: 's', amount: 1),
        throwsFormatException,
      );
      expect(calls, 2);
    },
  );
}
