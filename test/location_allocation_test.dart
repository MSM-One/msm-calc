import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/widgets/dashboard/unified_stock_distribution_card.dart';

void main() {
  group('computeLocationAllocation Pure Function Tests', () {
    test(
        '(351.191, -128.520) gives Yard 100.0%, Factory null, and accurate net',
        () {
      final result = computeLocationAllocation(
        yardStockMt: 351.191,
        factoryStockMt: -128.520,
      );

      expect(result.yardPct, 100.0);
      expect(result.factoryPct, isNull);
      expect(result.positiveTotalMt, closeTo(351.191, 1e-9));
      expect(result.negativeTotalMt, closeTo(-128.520, 1e-9));
      expect(result.netMt, closeTo(222.671, 1e-9));
    });

    test('both positive gives 1-decimal percentages summing to 100.0%', () {
      final res1 = computeLocationAllocation(
        yardStockMt: 100.0,
        factoryStockMt: 200.0,
      );
      expect(res1.yardPct, 33.3);
      expect(res1.factoryPct, 66.7);
      expect((res1.yardPct! + res1.factoryPct!), closeTo(100.0, 1e-9));
      expect(res1.netMt, closeTo(300.0, 1e-9));

      // Equal 3-way split also sums cleanly to 100.0% via largest remainder.
      final res3 = computeLocationAllocations([10.0, 10.0, 10.0]);
      final sum3 = res3.percentages
          .whereType<double>()
          .fold<double>(0.0, (a, b) => a + b);
      expect(sum3, closeTo(100.0, 1e-9));
      expect(res3.netMt, closeTo(30.0, 1e-9));
    });

    test('all zero gives all null percentages and 0 net', () {
      final result = computeLocationAllocation(
        yardStockMt: 0.0,
        factoryStockMt: 0.0,
      );

      expect(result.yardPct, isNull);
      expect(result.factoryPct, isNull);
      expect(result.positiveTotalMt, 0.0);
      expect(result.negativeTotalMt, 0.0);
      expect(result.netMt, 0.0);
    });

    test('all negative gives all null percentages and accurate negative net',
        () {
      final result = computeLocationAllocation(
        yardStockMt: -45.250,
        factoryStockMt: -128.520,
      );

      expect(result.yardPct, isNull);
      expect(result.factoryPct, isNull);
      expect(result.positiveTotalMt, 0.0);
      expect(result.negativeTotalMt, closeTo(-173.770, 1e-9));
      expect(result.netMt, closeTo(-173.770, 1e-9));
    });
  });

  group('UnifiedStockDistributionCard Negative & Zero State Tests', () {
    testWidgets(
        'shows negative tile, legend, Net tooltip, and tappable warning',
        (tester) async {
      bool factoryTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnifiedStockDistributionCard(
              yardStockMT: 351.191,
              factoryStockMT: -128.520,
              totalStockMT: 222.671,
              onFactoryTap: () => factoryTapped = true,
            ),
          ),
        ),
      );

      expect(find.text('Net: 222.671 MT'), findsOneWidget);
      expect(find.text('100.0% · 351.191 MT'), findsOneWidget);
      expect(find.text('Negative · -128.520 MT'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsWidgets);
      expect(find.text('Yard (100.0%)'), findsOneWidget);
      expect(find.text('Factory (Negative)'), findsOneWidget);

      const warningMessage =
          'Factory stock is negative. Check unrecorded inward or transfers.';
      expect(find.text(warningMessage), findsOneWidget);

      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, contains('Positive: 351.191 MT'));
      expect(tooltip.message, contains('Negative: -128.520 MT'));
      expect(tooltip.message, contains('Net: 222.671 MT'));

      await tester.tap(find.text(warningMessage));
      await tester.pump();
      expect(factoryTapped, isTrue);
    });

    testWidgets('shows combined warning when both locations are negative',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: UnifiedStockDistributionCard(
              yardStockMT: -10.0,
              factoryStockMT: -20.0,
              totalStockMT: -30.0,
            ),
          ),
        ),
      );

      expect(find.text('Net: -30.000 MT'), findsOneWidget);
      expect(find.text('Negative · -10.000 MT'), findsOneWidget);
      expect(find.text('Negative · -20.000 MT'), findsOneWidget);
      expect(find.text('Yard (Negative)'), findsOneWidget);
      expect(find.text('Factory (Negative)'), findsOneWidget);
      expect(
        find.text(
          'Yard and Factory stock is negative. Check unrecorded inward or transfers.',
        ),
        findsOneWidget,
      );
    });
  });
}
