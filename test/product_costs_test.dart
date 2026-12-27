import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:newyummy/models/product.dart';
import 'package:newyummy/models/product_batch.dart';
import 'package:newyummy/providers/product_provider.dart';
import 'package:newyummy/providers/stock_provider.dart';
import 'package:newyummy/services/product_service.dart';
import 'package:newyummy/services/stock_service.dart';
import 'package:newyummy/screens/admin/products/product_form_screen.dart';
import 'package:newyummy/screens/admin/products/product_profit_screen.dart';
import 'package:newyummy/screens/admin/products/unit_cost_field.dart';
import 'package:newyummy/screens/admin/stock/add_stock_batch_screen.dart';

const product = ProductModel(
  id: 'p',
  name: 'Tea',
  packSize: '275g',
  price: 250,
);

class Catalog extends ProductService {
  double? savedCost;
  ProductModel? saved;
  @override
  Future<List<ProductModel>> getProducts({bool activeOnly = false}) async => [
    product,
  ];
  @override
  Future<double?> defaultCost(String id) async => 125.75;
  @override
  Future<ProductModel> createProduct({
    required String name,
    required String packSize,
    required double price,
    required double defaultCost,
  }) async {
    savedCost = defaultCost;
    return saved = ProductModel(
      id: 'p',
      name: name,
      packSize: packSize,
      price: price,
    );
  }

  @override
  Future<ProductModel> updateProduct({
    required String id,
    required String name,
    required String packSize,
    required double price,
    required double defaultCost,
  }) => createProduct(
    name: name,
    packSize: packSize,
    price: price,
    defaultCost: defaultCost,
  );
  @override
  Future<Map<String, dynamic>> profit(String id) async => {
    'gross_profit': '-2.50',
    'unknown_units': 3,
    'rows': [
      {
        'units': 1,
        'batch': 2,
        'unit_cost': '12.50',
        'selling_price': '10.00',
        'profit': '-2.50',
      },
      {
        'units': 3,
        'batch': 1,
        'unit_cost': null,
        'selling_price': '10.00',
        'profit': null,
      },
    ],
  };
}

class Inventory extends StockService {
  double? received;
  String? batch;
  int? packets;
  String? receivedNotes;
  @override
  Future<List<ProductBatchModel>> getAllBatches({
    bool nonDepletedOnly = false,
  }) async => [];
  @override
  Future<String> addStockBatch({
    required String productId,
    required String batchNumber,
    required int quantity,
    required double unitCost,
    String? notes,
  }) async {
    batch = batchNumber;
    packets = quantity;
    receivedNotes = notes;
    received = unitCost;
    return 'batch';
  }
}

void main() {
  late Catalog catalog;
  late Inventory inventory;
  setUp(() {
    catalog = Catalog();
    inventory = Inventory();
  });
  Future<void> open(WidgetTester tester, Widget page) async {
    final products = ProductProvider(productService: catalog);
    await products.loadProducts();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: products),
          ChangeNotifierProvider(
            create: (_) => StockProvider(stockService: inventory),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => page),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  final fields = find.byType(TextField);
  test(
    'cost accepts zero and decimal amounts but rejects unknown or invalid input',
    () {
      for (final v in ['0', '12.5', '123.45']) {
        expect(UnitCostField.validate(v), isNull);
      }
      for (final v in ['', null, '-1', '1.001', 'NaN', '1e3']) {
        expect(UnitCostField.validate(v), isNotNull);
      }
    },
  );
  testWidgets('register custom grams, whole price and decimal cost', (
    tester,
  ) async {
    await open(tester, const ProductFormScreen());
    expect(find.text('Rs.'), findsNWidgets(2));
    expect(find.text('.00'), findsOneWidget);
    await tester.enterText(fields.first, 'Tea');
    expect(find.text('Batch number'), findsNothing);
    expect(find.text('Produced quantity (packets)'), findsNothing);
    await tap(tester, '50g');
    expect(find.text('100g'), findsWidgets);
    expect(find.text('1000g'), findsWidgets);
    await tap(tester, 'Custom grams');
    await tester.enterText(fields.at(1), '275');
    await tester.enterText(fields.at(2), '99.50');
    expect(tester.widget<TextField>(fields.at(2)).controller!.text, isEmpty);
    await tester.enterText(fields.at(2), '250');
    await tester.enterText(fields.last, '125.75');
    await tap(tester, 'Register Product');
    expect(catalog.saved?.packSize, '275g');
    expect(catalog.saved?.price, 250);
    expect(catalog.savedCost, 125.75);
  });
  testWidgets('edit loads and replaces the default and price', (tester) async {
    await open(tester, const ProductFormScreen(product: product));
    expect(find.text('275'), findsOneWidget);
    expect(find.text('125.75'), findsOneWidget);
    await tester.enterText(fields.at(2), '300');
    await tester.enterText(fields.last, '130.45');
    await tap(tester, 'Update Product');
    expect(catalog.saved?.price, 300);
    expect(catalog.savedCost, 130.45);
  });
  testWidgets('receive uses an editable cost suggestion', (tester) async {
    await open(tester, const AddStockBatchScreen(preselectedProduct: product));
    expect(find.text('125.75'), findsOneWidget);
    await tester.enterText(fields.at(1), '10');
    await tester.enterText(fields.at(2), '145.60');
    await tap(tester, 'Receive & Add Stock');
    expect(inventory.received, isNull);
    expect(find.text('Enter the production batch number'), findsOneWidget);
    await tester.enterText(fields.first, ' TEA-001 ');
    await tester.enterText(fields.last, 'Factory run');
    await tap(tester, 'Receive & Add Stock');
    expect(inventory.batch, 'TEA-001');
    expect(inventory.packets, 10);
    expect(inventory.receivedNotes, 'Factory run');
    expect(inventory.received, 145.60);
    expect(catalog.savedCost, isNull);
  });
  testWidgets('report distinguishes unknown production cost from loss', (
    tester,
  ) async {
    await open(tester, const ProductProfitScreen(product: product));
    expect(find.text('Rs. -2.50'), findsOneWidget);
    expect(find.textContaining('Excluded 3 units'), findsOneWidget);
    expect(find.textContaining('Gross profit  Unknown'), findsOneWidget);
  });
}
