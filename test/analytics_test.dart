import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newyummy/models/analytics.dart';
import 'package:newyummy/models/salesman.dart';
import 'package:newyummy/providers/auth_provider.dart';
import 'package:newyummy/screens/admin/analytics/analytics_screen.dart';
import 'package:newyummy/services/analytics_service.dart';
import 'package:provider/provider.dart';

class Account extends AuthProvider {
  Account(this.role, this.active);
  final String role;
  final bool active;
  @override
  bool get isAuthenticated => true;
  @override
  ProfileModel get currentProfile =>
      ProfileModel(id: 'a', fullName: 'Test', role: role, isActive: active);
}

class Reports extends AnalyticsService {
  int calls = 0;
  bool fail = false;
  String? grain;
  @override
  Future<ReportRow> summary(ReportWindow range, String grain) async {
    calls++;
    this.grain = grain;
    if (fail) throw Exception('raw SQL');
    final r = <String, dynamic>{
      'name': 'Long tea product and shop name',
      'id': 'p',
      'pack': '275g',
      'code': 'P001',
      'stock': 4,
      'units': 3,
      'bills': 2,
      'shops': 1,
      'revenue': '9000.00',
      'cost': '500.00',
      'known': '400.00',
      'gross': '-100.00',
      'unknown': 1,
      'margin': '-25.00',
      'cash': '7500',
      'due': '1500',
      'immediate': '7500',
      'collected': '0',
      'credit': '1500',
      'date': '2026-01-01',
      'location': 'Colombo',
    };
    return {
      'overview': r,
      'products': [r],
      'shops': [r],
      'sellers': [r],
      'trend': [r],
    };
  }

  @override
  Future<List<ReportRow>> breakdown(ReportWindow range, String product) async =>
      [
        {
          'day': '2026-01-01',
          'batch': 'TEA-1',
          'price': '100',
          'unit_cost': null,
          'units': 1,
          'revenue': 100,
          'cost': null,
          'gross': null,
        },
      ];
}

void main() {
  test(
    'Colombo day, leap month, year, custom inclusive dates and all time',
    () {
      final now = DateTime.utc(2024, 1, 31, 18, 30);
      ReportWindow window(ReportPeriod p) => ReportWindow.forPeriod(p, now);
      expect(window(ReportPeriod.today).start, now);
      expect(window(ReportPeriod.today).end, DateTime.utc(2024, 2, 1, 18, 30));
      expect(window(ReportPeriod.month).start, now);
      expect(window(ReportPeriod.month).end, DateTime.utc(2024, 2, 29, 18, 30));
      expect(
        window(ReportPeriod.year).start,
        DateTime.utc(2023, 12, 31, 18, 30),
      );
      expect(window(ReportPeriod.year).end, DateTime.utc(2024, 12, 31, 18, 30));
      final custom = ReportWindow.forPeriod(
        ReportPeriod.custom,
        now,
        first: DateTime(2024, 12, 31),
        last: DateTime(2025, 1, 1),
      );
      expect(custom.start, DateTime.utc(2024, 12, 30, 18, 30));
      expect(custom.end, DateTime.utc(2025, 1, 1, 18, 30));
      expect(window(ReportPeriod.all).params, {'p_start': null, 'p_end': null});
    },
  );
  test('ties, zero sales, incomplete costs and negative gross profit', () {
    final data = <ReportRow>[
      {'units': 2, 'unknown': 0, 'gross': '-0.01'},
      {'units': 2, 'unknown': 0, 'gross': '0.00'},
      {'units': 1, 'unknown': 1, 'gross': '900.00'},
      {'units': 0, 'unknown': 0, 'gross': null},
    ];
    expect(leaders(data, 'units'), data.take(2).toList());
    expect(leaders(data, 'units', lowest: true), [data[2]]);
    expect(leaders(data, 'gross'), [data[1]]);
    expect(leaders(data, 'gross', lowest: true), [data.first]);
    expect(leaders([], 'gross'), isEmpty);
  });
  Widget app(Reports service, Account actor) =>
      ChangeNotifierProvider<AuthProvider>.value(
        value: actor,
        child: MaterialApp(home: AnalyticsScreen(service: service)),
      );
  testWidgets('inactive and salesman accounts do not request reports', (
    t,
  ) async {
    final service = Reports();
    for (final account in [
      Account('admin', false),
      Account('salesman', true),
    ]) {
      await t.pumpWidget(app(service, account));
      await t.pumpAndSettle();
      expect(find.textContaining('administrator access'), findsOneWidget);
    }
    expect(service.calls, 0);
  });
  testWidgets('narrow screen, retry, tabs, drill down and chart grain', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(340, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final service = Reports()..fail = true;
    await t.pumpWidget(app(service, Account('admin', true)));
    await t.pumpAndSettle();
    expect(find.textContaining('raw SQL'), findsNothing);
    service.fail = false;
    Future<void> tap(String text) async {
      expect(find.text(text), findsWidgets, reason: 'Missing $text');
      final f = find.text(text).last;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('Try again');
    expect(find.textContaining('Incomplete'), findsOneWidget);
    await tap('Charts');
    await tap('Monthly');
    expect(service.grain, 'month');
    await tap('Revenue trend');
    await tap('Gross profit trend');
    expect(find.textContaining('uncosted'), findsOneWidget);
    await tap('Gross profit trend');
    await tap('Packets by product');
    expect(find.textContaining('100.0%'), findsOneWidget);
    await tap('Packets by product');
    await tap('Gross profit by product');
    expect(find.textContaining('uncosted'), findsOneWidget);
    await tap('Salesmen');
    await tap('Shops');
    await tap('Products');
    await t.enterText(find.byType(TextField), 'missing');
    await t.pumpAndSettle();
    expect(find.text('No matching products.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'P001');
    await t.pumpAndSettle();
    await t.drag(
      find.byType(ListView).hitTestable().last,
      const Offset(0, -380),
    );
    await t.pumpAndSettle();
    await tap('Sales by day and batch');
    expect(find.textContaining('TEA-1'), findsOneWidget);
    expect(find.text('Unknown'), findsWidgets);
  });
}
