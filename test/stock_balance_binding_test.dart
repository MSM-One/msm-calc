import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/models/stock_role.dart';
import 'package:msm_calc/models/user_model.dart';
import 'package:msm_calc/providers/inventory_provider.dart';
import 'package:msm_calc/screens/stock_transaction_screen.dart';
import 'package:msm_calc/services/data_repository.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Master data mirrors production: the label carries no weight, the weight lives
// in unit_weight_kg, and the UI shows the two joined ('2" 50x50(2.0) 18kg').
const _rawLabel = '2" 50x50(2.0)';
const _displayLabel = '2" 50x50(2.0) 18kg';
const _emptyDisplayLabel = '2" 50x50(2.5) 23kg';

Map<String, dynamic> _size(int id, String label, double weight) => {
      'id': id,
      'material_id': 1,
      'material_name': 'MS Pipe',
      'size_label': label,
      'label': label,
      'unit_weight_kg': weight,
      'weight': weight,
      'size_difference': 4000.0,
      'sd': 4000.0,
    };

ItemVariant _stock(int? id, String size, double qty, String location,
        {num? weight}) =>
    ItemVariant(
      itemSizeId: id,
      itemName: 'MS Pipe',
      category: 'MS Pipe',
      size: size,
      unitWeightKg: weight,
      currentStockMT: qty,
      location: location,
    );

List<ItemVariant> _inventory() => [
      _stock(21, _rawLabel, 29.68, 'YARD', weight: 18),
      _stock(21, _rawLabel, 4.25, 'FACTORY', weight: 18),
    ];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'user_email': 'test@msm.com',
      'user_role': 'Admin',
      'user_display_name': 'Admin User',
    });
    DataRepository.currentUserNotifier.value = UserModel(
      email: 'test@msm.com',
      role: UserRole.admin,
      status: 'approved',
      permissions: {},
    );
    DataRepository.sheetDataNotifier.value = {'items': []};
    DataRepository.erpStockNotifier.value = {};
    DataRepository.itemSizesNotifier.value = [
      _size(21, _rawLabel, 18),
      _size(22, '2" 50x50(2.5)', 23),
    ];
  });

  tearDown(() {
    DataRepository.itemSizesNotifier.value = [];
    DataRepository.inventoryListNotifier.value = [];
    DataRepository.sheetDataNotifier.value = {};
  });

  Future<void> pumpScreen(WidgetTester tester, {String? initialSize}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => InventoryProvider(),
        child: MaterialApp(
          home: StockTransactionScreen(
            initialType: 'OUT',
            initialItem: 'MS Pipe',
            initialSize: initialSize ?? _rawLabel,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Stock arriving from the server once the screen is open.
  Future<void> publishStock(
      WidgetTester tester, List<ItemVariant> stock) async {
    DataRepository.inventoryListNotifier.value = stock;
    await tester.pumpAndSettle();
  }

  Future<void> pickSize(WidgetTester tester, String displayLabel) async {
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, displayLabel));
    await tester.pumpAndSettle();
  }

  Future<void> pickLocation(WidgetTester tester, String location) async {
    await tester.tap(find.text('Select Location').evaluate().isNotEmpty
        ? find.text('Select Location')
        : find.text(location == 'YARD' ? 'FACTORY' : 'YARD'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, location));
    await tester.pumpAndSettle();
  }

  group('StockUtils.availableStockMT', () {
    double resolve(List<ItemVariant> stock,
            {int? id = 21, String label = _rawLabel, String loc = 'YARD'}) =>
        StockUtils.availableStockMT(stock,
            itemName: 'MS PIPE', sizeId: id, sizeLabel: label, location: loc);

    test('scopes by location and sums for ALL', () {
      expect(resolve(_inventory()), 29.68);
      expect(resolve(_inventory(), loc: 'Factory Stock'), 4.25);
      expect(resolve(_inventory(), loc: 'All Locations'), closeTo(33.93, 1e-9));
    });

    test('id keeps same-label variants apart', () {
      final stock = [
        _stock(21, _rawLabel, 5, 'YARD', weight: 18),
        _stock(99, _rawLabel, 7, 'YARD', weight: 19),
      ];
      expect(resolve(stock), 5);
      expect(resolve(stock, id: 99), 7);
      expect(resolve(stock, id: 100), 0);
    });

    test('falls back to raw or display label when an id is missing', () {
      expect(resolve([_stock(null, _rawLabel, 5, 'YARD')]), 5);
      expect(resolve(_inventory(), id: null), 29.68);
      expect(resolve(_inventory(), id: null, label: _displayLabel), 29.68);
    });

    test('returns negative and zero balances as they are', () {
      expect(resolve([_stock(21, _rawLabel, -1.5, 'YARD')]), -1.5);
      expect(resolve(const []), 0);
    });
  });

  group('Stock Out balance readout', () {
    testWidgets('matches the picker after selecting a size', (tester) async {
      await pumpScreen(tester);
      await publishStock(tester, _inventory());

      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).last);
      await tester.pumpAndSettle();
      final tile = find.widgetWithText(ListTile, _displayLabel);
      expect(find.descendant(of: tile, matching: find.text('29.680 MT')),
          findsOneWidget);
      await tester.tap(tile);
      await tester.pumpAndSettle();

      expect(find.text(_displayLabel), findsOneWidget);
      expect(find.text('Stock: 29.680 MT'), findsOneWidget);
    });

    testWidgets('follows the selected location', (tester) async {
      await pumpScreen(tester);
      await publishStock(tester, _inventory());
      await pickSize(tester, _displayLabel);

      await pickLocation(tester, 'FACTORY');
      expect(find.text('Stock: 4.250 MT'), findsOneWidget);
      await pickLocation(tester, 'YARD');
      expect(find.text('Stock: 29.680 MT'), findsOneWidget);
    });

    testWidgets('shows zero only for a size with no stock', (tester) async {
      await pumpScreen(tester);
      await publishStock(tester, _inventory());

      await pickSize(tester, _emptyDisplayLabel);
      expect(find.text('Stock: 0.000 MT'), findsOneWidget);
      await pickSize(tester, _displayLabel);
      expect(find.text('Stock: 29.680 MT'), findsOneWidget);
    });

    testWidgets('resolves an initial size passed as a display label',
        (tester) async {
      await pumpScreen(tester, initialSize: _displayLabel);
      await publishStock(tester, _inventory());
      expect(find.text('Stock: 29.680 MT'), findsOneWidget);
    });

    testWidgets('live stock wins over the cached ERP snapshot', (tester) async {
      DataRepository.erpStockNotifier.value = {
        'locations': [
          {
            'location': 'YARD',
            'items': [
              {
                'itemName': 'MS Pipe',
                'variants': [
                  {'size': _rawLabel, 'qtyMT': 99.0}
                ]
              }
            ]
          }
        ]
      };
      await pumpScreen(tester);
      await publishStock(tester, _inventory());
      expect(find.text('Stock: 29.680 MT'), findsOneWidget);
    });

    testWidgets('keeps last known stock when the refresh returns nothing',
        (tester) async {
      // Supabase is not initialised here, so the refresh fails and empties the
      // inventory list, as it does when the app is offline.
      DataRepository.inventoryListNotifier.value = [
        _stock(null, _rawLabel, 29.68, 'YARD'),
      ];
      await pumpScreen(tester);
      await pickSize(tester, _displayLabel);
      expect(DataRepository.inventoryListNotifier.value, isEmpty);
      expect(find.text('Stock: 29.680 MT'), findsOneWidget);
    });
  });

  group('Stock Out validation on Proceed', () {
    Future<void> proceedWith(WidgetTester tester, String mt) async {
      await pumpScreen(tester);
      await publishStock(tester, _inventory());
      await pickSize(tester, _displayLabel);
      await pickLocation(tester, 'YARD');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'WEIGHT (MT)'), mt);
      await tester.enterText(find.widgetWithText(TextFormField, 'Hand MT'), mt);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Proceed'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('no shortfall warning when stock covers the dispatch',
        (tester) async {
      await proceedWith(tester, '10');
      // The insert is attempted (and fails without Supabase), which proves the
      // stock check was reached and passed.
      expect(find.textContaining('Submission failed'), findsOneWidget);
      expect(find.textContaining('Insufficient Stock'), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('shortfall is measured against the real balance',
        (tester) async {
      await proceedWith(tester, '30');
      expect(find.textContaining('Shortfall of -0.320 MT'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });
  });
}
