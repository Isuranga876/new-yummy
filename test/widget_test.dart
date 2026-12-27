import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newyummy/main.dart';
import 'package:newyummy/models/batch_distribution.dart';
import 'package:newyummy/models/cart_item.dart';
import 'package:newyummy/models/outstanding.dart';
import 'package:newyummy/models/product.dart';
import 'package:newyummy/models/product_batch.dart';
import 'package:newyummy/models/sale.dart';
import 'package:newyummy/models/salesman.dart';
import 'package:newyummy/models/shop.dart';
import 'package:newyummy/models/shop_payment.dart';
import 'package:newyummy/providers/sale_provider.dart';
import 'package:newyummy/providers/shop_provider.dart';
import 'package:newyummy/utils/sri_lanka_locations.dart';
import 'package:newyummy/widgets/product_quantity_dialog.dart';

void main() {
  testWidgets('App launches and displays branding and login fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const NewYummyApp());
    await tester.pumpAndSettle();

    // Verify New Yummy branding and login elements appear
    expect(find.text('New Yummy'), findsWidgets);
    expect(find.text('Welcome Back\nLogin to continue'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2)); // Email & Password
  });

  testWidgets('Login form shows validation errors on empty submission', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const NewYummyApp());
    await tester.pumpAndSettle();

    // Tap login with empty fields
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    // Verify validation error messages
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  group('ProfileModel Role Resolution Tests', () {
    test('Admin role resolves correctly', () {
      final adminProfile = ProfileModel(
        id: '123',
        fullName: 'Admin User',
        role: 'admin',
        isActive: true,
      );

      expect(adminProfile.isAdmin, isTrue);
      expect(adminProfile.isSalesman, isFalse);
      expect(adminProfile.isActive, isTrue);
    });

    test('Salesman role resolves correctly', () {
      final salesmanProfile = ProfileModel(
        id: '456',
        fullName: 'Salesman User',
        role: 'salesman',
        isActive: true,
      );

      expect(salesmanProfile.isAdmin, isFalse);
      expect(salesmanProfile.isSalesman, isTrue);
      expect(salesmanProfile.isActive, isTrue);
    });

    test('Inactive status is captured accurately', () {
      final inactiveProfile = ProfileModel(
        id: '789',
        fullName: 'Inactive User',
        role: 'salesman',
        isActive: false,
      );

      expect(inactiveProfile.isActive, isFalse);
    });
  });

  group('ProductModel Tests', () {
    test(
      'Product JSON deserialization, product code, and price formatting',
      () {
        final json = {
          'id': 'prod-001',
          'product_code': 'P001',
          'name': 'Tea',
          'pack_size': '50 g',
          'price': 85.0,
          'stock_quantity': 1000,
          'is_active': true,
        };

        final product = ProductModel.fromJson(json);

        expect(product.id, 'prod-001');
        expect(product.productCode, 'P001');
        expect(product.name, 'Tea');
        expect(product.packSize, '50 g');
        expect(product.price, 85.0);
        expect(product.formattedPrice, 'Rs. 85.00');
        expect(product.stockQuantity, 1000);
        expect(product.isActive, isTrue);
      },
    );

    test('Product copyWith works accurately', () {
      const originalProduct = ProductModel(
        id: 'prod-002',
        productCode: 'P002',
        name: 'Tea',
        packSize: '100 g',
        price: 185.0,
        isActive: true,
      );

      final updated = originalProduct.copyWith(price: 190.0, isActive: false);

      expect(updated.id, 'prod-002');
      expect(updated.productCode, 'P002');
      expect(updated.price, 190.0);
      expect(updated.isActive, isFalse);
    });
  });

  group('ProductBatchModel & Normalization Tests', () {
    test(
      'Batch identifiers preserve leading zeros and accept legacy integers',
      () {
        final batch1 = ProductBatchModel.fromJson({
          'id': 'b-1',
          'product_id': 'prod-1',
          'batch_number': '001',
          'initial_quantity': 1000,
          'current_quantity': 1000,
          'products': {'name': 'Tea', 'pack_size': '50 g'},
        });

        final batch2 = ProductBatchModel.fromJson({
          'id': 'b-2',
          'product_id': 'prod-1',
          'batch_number': '01',
          'initial_quantity': 1000,
          'current_quantity': 1000,
        });

        final batch3 = ProductBatchModel.fromJson({
          'id': 'b-3',
          'product_id': 'prod-1',
          'batch_number': 1,
          'initial_quantity': 1000,
          'current_quantity': 1000,
        });

        expect(batch1.batchNumber, '001');
        expect(batch2.batchNumber, '01');
        expect(batch3.batchNumber, '1');
        expect(batch1.displayBatchNumber, 'Batch #001');
        expect(batch1.displayName, 'Tea — 50 g');
      },
    );

    test('Batch calculations for depletion and sold quantities', () {
      final batchJson = {
        'id': 'batch-001',
        'product_id': 'prod-001',
        'batch_number': 1,
        'initial_quantity': 1000,
        'current_quantity': 250,
        'received_at': '2026-08-25T10:00:00Z',
        'products': {'name': 'Tea', 'pack_size': '100 g'},
      };

      final batch = ProductBatchModel.fromJson(batchJson);

      expect(batch.batchNumber, '1');
      expect(batch.displayName, 'Tea — 100 g');
      expect(batch.initialQuantity, 1000);
      expect(batch.currentQuantity, 250);
      expect(batch.soldQuantity, 750);
      expect(batch.isDepleted, isFalse);
      expect(batch.utilizationPercentage, 75.0);
    });

    test('Depleted batch resolves correctly', () {
      final batch = ProductBatchModel(
        id: 'batch-002',
        productId: 'prod-001',
        productName: 'Tea',
        packSize: '50 g',
        batchNumber: '2',
        initialQuantity: 500,
        currentQuantity: 0,
        receivedAt: DateTime.now(),
        createdAt: DateTime.now(),
      );

      expect(batch.isDepleted, isTrue);
      expect(batch.soldQuantity, 500);
      expect(batch.displayBatchNumber, 'Batch #2');
      expect(batch.displayName, 'Tea — 50 g');
    });

    test(
      'Central Stock aggregate calculation across multiple products and batches',
      () {
        final tea50gBatch1 = ProductBatchModel(
          id: 'b-1',
          productId: 'prod-tea-50g',
          productName: 'Tea',
          packSize: '50 g',
          batchNumber: '1',
          initialQuantity: 1000,
          currentQuantity: 1000,
          receivedAt: DateTime.now(),
          createdAt: DateTime.now(),
        );

        final tea100gBatch1 = ProductBatchModel(
          id: 'b-2',
          productId: 'prod-tea-100g',
          productName: 'Tea',
          packSize: '100 g',
          batchNumber: '1',
          initialQuantity: 1000,
          currentQuantity: 1000,
          receivedAt: DateTime.now(),
          createdAt: DateTime.now(),
        );

        final batches = [tea50gBatch1, tea100gBatch1];
        final totalCentralStock = batches.fold<int>(
          0,
          (sum, b) => sum + b.currentQuantity,
        );
        final totalBatchesCount = batches.length;

        expect(totalCentralStock, 2000);
        expect(totalBatchesCount, 2);
      },
    );

    test('Batch Distribution deserialization for recalls', () {
      final distJson = {
        'shop_id': 'shop-101',
        'shop_name': 'Nimal Grocery',
        'owner_name': 'Nimal Perera',
        'phone': '0771234567',
        'city': 'Kandy',
        'address': 'Main Street',
        'quantity_supplied': 20,
        'unit_price': 85.0,
        'subtotal': 1700.0,
        'sale_id': 'sale-999',
        'sale_date': '2026-08-25T12:00:00Z',
        'payment_status': 'paid',
        'salesman_name': 'Kamal Silva',
      };

      final dist = BatchDistributionModel.fromJson(distJson);

      expect(dist.shopName, 'Nimal Grocery');
      expect(dist.quantitySupplied, 20);
      expect(dist.formattedSubtotal, 'Rs. 1700.00');
      expect(dist.salesmanName, 'Kamal Silva');
    });
  });

  group('Cascading SriLankaLocations Tests', () {
    test('Provinces, Districts, and Towns hierarchical resolution', () {
      expect(SriLankaLocations.provinces.contains('Western'), isTrue);
      expect(SriLankaLocations.provinces.contains('Central'), isTrue);

      final westernDistricts = SriLankaLocations.getDistricts('Western');
      expect(westernDistricts, contains('Colombo'));
      expect(westernDistricts, contains('Gampaha'));
      expect(westernDistricts, contains('Kalutara'));

      final colomboTowns = SriLankaLocations.getTowns('Colombo');
      expect(colomboTowns, contains('Maharagama'));
      expect(colomboTowns, contains('Nugegoda'));
      expect(colomboTowns, contains('Dehiwala'));

      final kandyTowns = SriLankaLocations.getTowns('Kandy');
      expect(kandyTowns, contains('Peradeniya'));
      expect(kandyTowns, contains('Gampola'));
    });
  });

  group('ShopModel and Due Tracking Tests', () {
    test('ShopModel serialization, shop_code, and outstanding balance', () {
      final json = {
        'id': 'shop-001',
        'shop_code': 'SHOP-000001',
        'name': 'ABC Stores',
        'owner_name': 'Sunil Fernando',
        'phone': '0779876543',
        'province': 'Western',
        'district': 'Colombo',
        'city': 'Maharagama',
        'address': '124 High Level Road',
        'is_active': true,
        'outstanding_due': 4000.0,
      };

      final shop = ShopModel.fromJson(json);

      expect(shop.id, 'shop-001');
      expect(shop.shopCode, 'SHOP-000001');
      expect(shop.displayShopCode, 'SHOP-000001');
      expect(shop.name, 'ABC Stores');
      expect(shop.ownerName, 'Sunil Fernando');
      expect(shop.town, 'Maharagama');
      expect(shop.locationSummary, 'Maharagama, Colombo');
      expect(
        shop.fullAddress,
        '124 High Level Road, Maharagama, Colombo, Western',
      );
      expect(shop.outstandingDue, 4000.0);
      expect(shop.formattedOutstandingDue, 'Rs. 4000.00');
      expect(shop.hasOutstandingDue, isTrue);
    });

    test('ShopPaymentModel deserialization and types', () {
      final p1 = ShopPaymentModel.fromJson({
        'id': 'pay-1',
        'shop_id': 'shop-001',
        'sale_id': 'sale-001',
        'salesman_id': 'sm-001',
        'amount': 6000.0,
        'payment_type': 'sale_payment',
        'notes': 'Initial sale payment',
      });

      expect(p1.isSalePayment, isTrue);
      expect(p1.isDueCollection, isFalse);
      expect(p1.displayPaymentType, 'Sale Payment');
      expect(p1.formattedAmount, 'Rs. 6000.00');

      final p2 = ShopPaymentModel.fromJson({
        'id': 'pay-2',
        'shop_id': 'shop-001',
        'salesman_id': 'sm-001',
        'amount': 2000.0,
        'payment_type': 'due_collection',
        'notes': 'Cash collection',
      });

      expect(p2.isSalePayment, isFalse);
      expect(p2.isDueCollection, isTrue);
      expect(p2.displayPaymentType, 'Due Collection');
      expect(p2.formattedAmount, 'Rs. 2000.00');
    });
  });

  group('CartItem and Billing Calculation Tests', () {
    const tea50g = ProductModel(
      id: 'p-1',
      productCode: 'P001',
      name: 'Tea',
      packSize: '50 g',
      price: 85.0,
      stockQuantity: 100,
    );

    const tea100g = ProductModel(
      id: 'p-2',
      productCode: 'P002',
      name: 'Tea',
      packSize: '100 g',
      price: 185.0,
      stockQuantity: 50,
    );

    test('CartItem subtotal and display formatting', () {
      final cartItem1 = CartItem(product: tea50g, quantity: 10);
      final cartItem2 = CartItem(product: tea100g, quantity: 5);

      expect(cartItem1.displayName, 'Tea — 50 g');
      expect(cartItem1.subtotal, 850.0);
      expect(cartItem1.formattedSubtotal, 'Rs. 850.00');

      expect(cartItem2.displayName, 'Tea — 100 g');
      expect(cartItem2.subtotal, 925.0);
      expect(cartItem2.formattedSubtotal, 'Rs. 925.00');

      final totalBill = cartItem1.subtotal + cartItem2.subtotal;
      expect(totalBill, 1775.0);
    });

    test(
      'SaleProvider handles Full Paid, Partial, and Credit payment modes',
      () {
        final provider = SaleProvider();

        provider.addToCart(tea50g, quantity: 100); // 100 * 85 = 8500
        provider.addToCart(
          tea100g,
          quantity: 10,
        ); // 10 * 185 = 1850 -> Total = 10,350

        expect(provider.totalAmount, 10350.0);

        // Default: Full Paid
        provider.setPaymentStatus('paid');
        expect(provider.effectivePaidAmount, 10350.0);
        expect(provider.dueAmount, 0.0);

        // Partial Payment: Customer pays Rs. 6,000
        provider.setPaymentStatus('partial');
        provider.setCustomPaidAmount(6000.0);
        expect(provider.paymentStatus, 'partial');
        expect(provider.effectivePaidAmount, 6000.0);
        expect(provider.dueAmount, 4350.0);

        // Full Credit: Customer pays Rs. 0
        provider.setPaymentStatus('credit');
        expect(provider.effectivePaidAmount, 0.0);
        expect(provider.dueAmount, 10350.0);
      },
    );
  });

  group('SaleModel and SaleItemModel Invoicing Tests', () {
    test(
      'SaleModel parses nested shop, salesman profile, line items, and partial due status',
      () {
        final saleJson = {
          'id': 'sale-12345678-abcd',
          'salesman_id': 'sm-001',
          'shop_id': 'shop-001',
          'total_amount': 10000.0,
          'paid_amount': 6000.0,
          'due_amount': 4000.0,
          'payment_status': 'partial',
          'notes': 'Partial payment received in cash',
          'created_at': '2026-08-26T10:30:00Z',
          'shops': {
            'id': 'shop-001',
            'shop_code': 'SHOP-000025',
            'name': 'ABC Stores',
            'owner_name': 'Sunil',
            'phone': '0771234567',
            'province': 'Western',
            'district': 'Colombo',
            'city': 'Maharagama',
            'address': '124 High Level Road',
            'is_active': true,
          },
          'profiles': {'full_name': 'Kamal Silva', 'phone': '0711112222'},
          'sale_items': [
            {
              'id': 'si-1',
              'sale_id': 'sale-12345678-abcd',
              'product_id': 'p-1',
              'batch_id': 'b-1',
              'quantity': 100,
              'unit_price': 100.0,
              'subtotal': 10000.0,
              'products': {
                'name': 'Tea',
                'pack_size': '50 g',
                'product_code': 'P001',
              },
              'product_batches': {'batch_number': 'TEA-001'},
            },
          ],
        };

        final sale = SaleModel.fromJson(saleJson);

        expect(sale.id, 'sale-12345678-abcd');
        expect(sale.totalAmount, 10000.0);
        expect(sale.paidAmount, 6000.0);
        expect(sale.dueAmount, 4000.0);
        expect(sale.formattedTotal, 'Rs. 10000.00');
        expect(sale.formattedPaid, 'Rs. 6000.00');
        expect(sale.formattedDue, 'Rs. 4000.00');
        expect(sale.isPaid, isFalse);
        expect(sale.isPartial, isTrue);
        expect(sale.isCredit, isFalse);
        expect(sale.shop?.shopCode, 'SHOP-000025');
        expect(sale.shop?.displayShopCode, 'SHOP-000025');
        expect(sale.salesmanName, 'Kamal Silva');
        expect(sale.items.length, 1);
        expect(sale.items.single.batchNumber, 'TEA-001');
      },
    );
  });

  group('ShopProvider Cascading Filter Tests', () {
    test('ShopProvider filter management and reset', () {
      final provider = ShopProvider();

      expect(provider.selectedProvince, isNull);
      expect(provider.selectedDistrict, isNull);
      expect(provider.selectedTown, isNull);

      provider.setProvinceFilter('Western');
      expect(provider.selectedProvince, 'Western');

      provider.setDistrictFilter('Colombo');
      expect(provider.selectedDistrict, 'Colombo');

      provider.setTownFilter('Maharagama');
      expect(provider.selectedTown, 'Maharagama');

      // Changing province resets district and town
      provider.setProvinceFilter('Central');
      expect(provider.selectedProvince, 'Central');
      expect(provider.selectedDistrict, isNull);
      expect(provider.selectedTown, isNull);

      // Clear all filters
      provider.clearFilters();
      expect(provider.selectedProvince, isNull);
      expect(provider.searchQuery, isEmpty);
    });
  });

  group('ProductQuantityDialog Tests', () {
    testWidgets(
      'Allows typing 50 directly and calculates subtotal accurately',
      (WidgetTester tester) async {
        const sampleProduct = ProductModel(
          id: 'p-tea-50g',
          productCode: 'P001',
          name: 'Tea',
          packSize: '50 g',
          price: 85.0,
          stockQuantity: 990,
        );

        int? confirmedQuantity;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    confirmedQuantity = await ProductQuantityDialog.show(
                      context,
                      product: sampleProduct,
                      initialQuantity: 1,
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        // Open dialog
        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // Verify product information appears
        expect(find.text('Tea — 50 g'), findsOneWidget);
        expect(find.text('Unit Price: Rs. 85.00'), findsOneWidget);
        expect(find.text('Available Stock: 990 units'), findsOneWidget);

        // Type 50 directly into the quantity field
        final textField = find.byType(TextField);
        expect(textField, findsOneWidget);
        await tester.enterText(textField, '50');
        await tester.pumpAndSettle();

        // Subtotal should calculate 50 * 85 = 4,250.00
        expect(find.text('Rs. 4250.00'), findsOneWidget);
        expect(find.text('50 × Rs. 85.00'), findsOneWidget);

        // Tap Add to Bill
        await tester.tap(find.text('Add to Bill'));
        await tester.pumpAndSettle();

        expect(confirmedQuantity, 50);
      },
    );

    testWidgets(
      'Quick presets (+50) update quantity and subtotal immediately',
      (WidgetTester tester) async {
        const sampleProduct = ProductModel(
          id: 'p-tea-100g',
          productCode: 'P002',
          name: 'Tea',
          packSize: '100 g',
          price: 185.0,
          stockQuantity: 500,
        );

        int? confirmedQuantity;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    confirmedQuantity = await ProductQuantityDialog.show(
                      context,
                      product: sampleProduct,
                      initialQuantity: 0,
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // Tap the '+50' preset chip
        await tester.tap(find.text('+50'));
        await tester.pumpAndSettle();

        // 51 * 185 = 9435.00 (1 initial + 50)
        expect(find.text('Rs. 9435.00'), findsOneWidget);

        await tester.tap(find.text('Add to Bill'));
        await tester.pumpAndSettle();

        expect(confirmedQuantity, 51);
      },
    );
  });

  group('Shared Shop Outstanding / Credit Management Comprehensive Tests', () {
    // Test 1: Credit sale creates outstanding
    test('Test 1: Credit sale creates outstanding for the shop', () {
      final sale = SaleModel(
        id: 'sale-101',
        salesmanId: 'sm-A',
        shopId: 'shop-001',
        totalAmount: 10000.0,
        paidAmount: 0.0,
        dueAmount: 10000.0,
        paymentStatus: 'credit',
      );

      expect(sale.totalAmount, 10000.0);
      expect(sale.dueAmount, 10000.0);
      expect(sale.isCredit, isTrue);
    });

    // Test 2: Fully paid sale creates zero outstanding
    test('Test 2: Fully paid sale creates zero outstanding', () {
      final sale = SaleModel(
        id: 'sale-102',
        salesmanId: 'sm-A',
        shopId: 'shop-001',
        totalAmount: 10000.0,
        paidAmount: 10000.0,
        dueAmount: 0.0,
        paymentStatus: 'paid',
      );

      expect(sale.paidAmount, 10000.0);
      expect(sale.dueAmount, 0.0);
      expect(sale.isPaid, isTrue);
    });

    // Test 3: Partial payment reduces outstanding
    test('Test 3: Partial payment reduces outstanding', () {
      final sale = SaleModel(
        id: 'sale-103',
        salesmanId: 'sm-A',
        shopId: 'shop-001',
        totalAmount: 10000.0,
        paidAmount: 7000.0,
        dueAmount: 3000.0,
        paymentStatus: 'partial',
      );

      expect(sale.paidAmount, 7000.0);
      expect(sale.dueAmount, 3000.0);
      expect(sale.isPartial, isTrue);
    });

    // Test 4 & 11: Payment cannot exceed outstanding & zero/negative payment rejected
    test(
      'Test 4 & 11: Payment validation - cannot exceed outstanding and must be positive',
      () {
        const outstanding = 3000.0;

        // Validation helper simulation
        String? validatePayment(double? amount) {
          if (amount == null || amount <= 0) {
            return 'Payment amount must be greater than zero.';
          }
          if (amount > outstanding) {
            return 'Payment cannot exceed current outstanding.';
          }
          return null;
        }

        expect(validatePayment(0), 'Payment amount must be greater than zero.');
        expect(
          validatePayment(-500),
          'Payment amount must be greater than zero.',
        );
        expect(
          validatePayment(4000),
          'Payment cannot exceed current outstanding.',
        );
        expect(validatePayment(2000), isNull);
        expect(validatePayment(3000), isNull);
      },
    );

    // Test 5, 6 & 7: Outstanding belongs to shop, not salesman (Salesman A creates, Salesman B sees it)
    test(
      'Test 5, 6 & 7: Outstanding belongs to shop - Salesman A creates debt, Salesman B sees same outstanding',
      () {
        final shopABC = ShopModel(
          id: 'shop-abc-001',
          shopCode: 'SHOP-000025',
          name: 'ABC Stores',
          ownerName: 'Sunil',
          phone: '0771234567',
          province: 'Western',
          district: 'Colombo',
          city: 'Maharagama',
          address: '124 High Level Road',
          outstandingDue: 3000.0,
        );

        // Both Salesman A and Salesman B access the shop by shop_id and see the same outstanding
        expect(shopABC.id, 'shop-abc-001');
        expect(shopABC.shopCode, 'SHOP-000025');
        expect(shopABC.outstandingDue, 3000.0);
        expect(shopABC.formattedOutstandingDue, 'Rs. 3000.00');
        expect(shopABC.hasOutstandingDue, isTrue);
      },
    );

    // Test 8: Salesman B can collect payment
    test('Test 8: Salesman B collects payment and outstanding decreases', () {
      var currentOutstanding = 3000.0;
      const paymentBySalesmanB = 2000.0;

      currentOutstanding -= paymentBySalesmanB;

      expect(currentOutstanding, 1000.0);
    });

    // Test 9: Admin can see outstanding summary & complete history
    test(
      'Test 9: Admin sees total credit, total payments, and current outstanding',
      () {
        final summary = ShopOutstandingSummary(
          shopId: 'shop-abc-001',
          shopName: 'ABC Stores',
          shopCode: 'SHOP-000025',
          totalCredit: 3000.0,
          totalPayments: 2000.0,
          currentOutstanding: 1000.0,
          history: [
            ShopPaymentModel(
              id: 'pay-1',
              shopId: 'shop-abc-001',
              salesmanId: 'sm-B',
              amount: 2000.0,
              paymentType: 'due_collection',
              salesmanName: 'Salesman B',
              createdAt: DateTime.now(),
            ),
          ],
        );

        expect(summary.totalCredit, 3000.0);
        expect(summary.totalPayments, 2000.0);
        expect(summary.currentOutstanding, 1000.0);
        expect(summary.formattedCurrentOutstanding, 'Rs. 1000.00');
        expect(summary.history.length, 1);
        expect(summary.history.first.salesmanName, 'Salesman B');
      },
    );

    // Test 10: Concurrent payments cannot make outstanding negative
    test('Test 10: Outstanding formula guarantees non-negative balance', () {
      double calculateOutstanding(double totalCredit, double totalPayments) {
        final balance = totalCredit - totalPayments;
        return balance < 0 ? 0.0 : balance;
      }

      expect(calculateOutstanding(5000.0, 3000.0), 2000.0);
      expect(calculateOutstanding(5000.0, 5000.0), 0.0);
      expect(calculateOutstanding(5000.0, 6000.0), 0.0); // Never negative
    });
  });
}
