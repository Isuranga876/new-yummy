import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newyummy/models/shop.dart';
import 'package:newyummy/providers/shop_provider.dart';
import 'package:newyummy/services/shop_service.dart';
import 'package:newyummy/screens/admin/shops/admin_shops_screen.dart';
import 'package:newyummy/screens/salesman/shops/shops_screen.dart';
import 'package:provider/provider.dart';

ShopModel row(int n, String name) => ShopModel.fromJson({
  'id': '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}',
  'name': name,
  'shop_code': null,
  'province': 'Western',
  'district': 'Colombo',
  'city': 'Maharagama',
});

class DirectoryService extends ShopService {
  final rows = [row(1, 'Alpha'), row(2, 'Beta')];
  int reads = 0, writes = 0;
  final gate = Completer<void>();
  @override
  Future<ShopModel> createShop({
    required String name,
    required String ownerName,
    required String phone,
    required String province,
    required String district,
    required String city,
    required String address,
  }) async {
    writes++;
    await gate.future;
    final created = row(rows.length + 1, name);
    rows.insert(0, created);
    return created;
  }

  @override
  Future<List<ShopModel>> getShops({
    String? search,
    String? province,
    String? district,
    String? town,
    bool activeOnly = true,
  }) async {
    reads++;
    return [...rows];
  }
}

void main() {
  for (final screen in [const AdminShopsScreen(), const ShopsScreen()]) {
    testWidgets('${screen.runtimeType} shows both shops on open and refresh', (
      t,
    ) async {
      final service = DirectoryService();
      final provider = ShopProvider(shopService: service);
      Future<void> open(Widget child) async {
        await t.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: MaterialApp(home: child),
          ),
        );
        await t.pumpAndSettle();
      }

      await open(
        screen is ShopsScreen ? const AdminShopsScreen() : const ShopsScreen(),
      );
      await t.enterText(find.byType(TextField).first, 'Alpha');
      await t.pumpAndSettle();
      expect(find.text('Beta'), findsNothing);
      await open(screen);
      await t.pumpAndSettle();
      expect(provider.shops.length, 2);
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      for (final shop in service.rows) {
        expect(find.byKey(ValueKey(shop.id)), findsOneWidget);
      }
      await t.enterText(find.byType(TextField).first, 'Beta');
      await t.pumpAndSettle();
      service.rows.insert(0, row(3, 'Beta Two'));
      final refresh = t
          .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
          .show();
      await t.pumpAndSettle();
      await refresh;
      expect(service.reads, 3);
      expect(find.text('Alpha'), findsNothing);
      expect(find.text('Beta Two'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '');
      await t.pumpAndSettle();
      expect(find.text('Alpha'), findsOneWidget);
    });
  }

  test(
    'rapid duplicate is rejected and sequential registrations refresh once each',
    () async {
      final service = DirectoryService();
      final provider = ShopProvider(shopService: service);
      Future<ShopModel> add() => provider.addShop(
        name: 'Same',
        ownerName: 'Owner',
        phone: '123',
        province: 'Western',
        district: 'Colombo',
        city: 'Maharagama',
        address: 'Road',
      );
      final first = add();
      await expectLater(add(), throwsStateError);
      service.gate.complete();
      await first;
      await add();
      expect(service.writes, 2);
      expect(service.reads, 2);
      expect(provider.shops.map((s) => s.id).toSet().length, 4);
      expect(
        (ShopFilters()..setTownFilter('Other')).apply(provider.shops),
        isEmpty,
      );
    },
  );

  testWidgets('double tap on Save registers once and shows the new card', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(480, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final service = DirectoryService();
    final provider = ShopProvider(shopService: service);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: ShopsScreen()),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Add Shop'));
    await t.pumpAndSettle();
    final inputs = find.byType(TextFormField);
    for (final entry in [
      'Gamma',
      'Owner',
      '0771234567',
      'Shop Road',
    ].asMap().entries) {
      await t.enterText(inputs.at(entry.key), entry.value);
    }
    final save = find.text('Save Shop');
    await t.ensureVisible(save);
    await t.pumpAndSettle();
    await t.tap(save);
    await t.tap(save);
    expect(service.writes, 1);
    service.gate.complete();
    await t.pumpAndSettle();
    expect(service.reads, 2);
    expect(find.text('Gamma'), findsOneWidget);
    expect(provider.shops.length, 3);
  });
}
