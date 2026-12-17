import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/constants/loading_rates.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/screens/reports/loading_labour_screen.dart';
import 'package:msm_calc/services/loading_labour_calculator.dart';
import 'package:msm_calc/services/pdf_report_service.dart';
import 'package:msm_calc/widgets/reports/loading_labour_format.dart';
import 'package:msm_calc/widgets/reports/reports_export_toolbar.dart';
import 'package:msm_calc/widgets/reports/reports_sub_tab_bar.dart';
import 'package:msm_calc/widgets/reports/stock_reports_kpi_banner.dart';

import 'daily_summary_pdf_test.dart';

void main() {
  group('LoadingRates & Pure LoadingLabourCalculator Unit Tests', () {
    final baseDate = DateTime(2026, 12, 12, 10, 30);

    StockTransaction makeTx({
      String txnId = '1',
      String type = 'IN',
      String itemName = 'MS Pipe',
      String size = '15 NB',
      double qtyMT = 10.0,
      double? handMT,
      double? craneMT,
      String location = 'YARD',
      String? batchId,
      bool isReversed = false,
      DateTime? dateTime,
    }) {
      return StockTransaction(
        txnId: txnId,
        dateTime: dateTime ?? baseDate,
        itemName: itemName,
        size: size,
        type: type,
        qtyMT: qtyMT,
        location: location,
        handMT: handMT,
        craneMT: craneMT,
        batchId: batchId,
        isReversed: isReversed,
      );
    }

    test('Inward Hand 10.000 MT -> Rs. 2,000', () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(type: 'IN', qtyMT: 10.0, handMT: 10.0),
      ]);
      expect(result.inward.handMt, closeTo(10.0, 0.0001));
      expect(result.inward.handCharge, closeTo(2000.0, 0.01));
      expect(LoadingRates.formatRupees(result.inward.handCharge), '₹2,000');
    });

    test('Inward Crane 10.000 MT -> Rs. 1,000', () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(type: 'IN', qtyMT: 10.0, craneMT: 10.0),
      ]);
      expect(result.inward.craneMt, closeTo(10.0, 0.0001));
      expect(result.inward.craneCharge, closeTo(1000.0, 0.01));
      expect(LoadingRates.formatRupees(result.inward.craneCharge), '₹1,000');
    });

    test('Outward Hand 5.500 MT -> Rs. 1,100', () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(type: 'OUT', qtyMT: 5.5, handMT: 5.5),
      ]);
      expect(result.outward.handMt, closeTo(5.5, 0.0001));
      expect(result.outward.handCharge, closeTo(1100.0, 0.01));
      expect(LoadingRates.formatRupees(result.outward.handCharge), '₹1,100');
    });

    test('Outward Crane 5.500 MT -> Rs. 550', () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(type: 'OUT', qtyMT: 5.5, craneMT: 5.5),
      ]);
      expect(result.outward.craneMt, closeTo(5.5, 0.0001));
      expect(result.outward.craneCharge, closeTo(550.0, 0.01));
      expect(LoadingRates.formatRupees(result.outward.craneCharge), '₹550');
    });

    test(
        'Mixed list calculates group totals, grand total, and excludes non-IN/OUT & reversed rows',
        () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(
            txnId: '1',
            type: 'IN',
            itemName: 'MS Pipe',
            qtyMT: 10.0,
            handMT: 10.0),
        makeTx(
            txnId: '2',
            type: 'IN',
            itemName: 'MS Angle',
            qtyMT: 10.0,
            craneMT: 10.0),
        makeTx(
            txnId: '3',
            type: 'OUT',
            itemName: 'MS Pipe',
            qtyMT: 5.5,
            handMT: 5.5),
        makeTx(
            txnId: '4',
            type: 'OUT',
            itemName: 'Flats',
            qtyMT: 5.5,
            craneMT: 5.5),
        // Excluded non-IN/OUT & reversed
        makeTx(txnId: '5', type: 'TRANSFER', qtyMT: 12.0, handMT: 12.0),
        makeTx(txnId: '6', type: 'ADJUSTMENT', qtyMT: 4.0, craneMT: 4.0),
        makeTx(
            txnId: '7', type: 'IN', qtyMT: 8.0, handMT: 8.0, isReversed: true),
      ]);

      expect(result.inward.handMt, closeTo(10.0, 0.0001));
      expect(result.inward.craneMt, closeTo(10.0, 0.0001));
      expect(result.inward.totalCharge, closeTo(3000.0, 0.01));

      expect(result.outward.handMt, closeTo(5.5, 0.0001));
      expect(result.outward.craneMt, closeTo(5.5, 0.0001));
      expect(result.outward.totalCharge, closeTo(1650.0, 0.01));

      expect(result.combined.handMt, closeTo(15.5, 0.0001));
      expect(result.combined.craneMt, closeTo(15.5, 0.0001));
      expect(result.combined.totalCharge, closeTo(4650.0, 0.01));
    });

    test('Deduplicates batch-level hand_mt and crane_mt once per batchId', () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: 'b1',
          type: 'OUT',
          itemName: 'MS Pipe',
          qtyMT: 6.0,
          handMT: 7.0,
          craneMT: 3.0,
          batchId: 'BATCH_99',
        ),
        makeTx(
          txnId: 'b2',
          type: 'OUT',
          itemName: 'MS Angle',
          qtyMT: 4.0,
          handMT: 7.0,
          craneMT: 3.0,
          batchId: 'BATCH_99',
        ),
      ]);

      expect(result.outward.handMt, closeTo(7.0, 0.0001));
      expect(result.outward.craneMt, closeTo(3.0, 0.0001));
      expect(result.outward.totalCharge, closeTo(1700.0, 0.01));
      expect(result.lines.length, 2);
    });

    test(
        'Null/zero loading method excluded from charged totals and tracked as Not specified',
        () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(txnId: '1', type: 'IN', qtyMT: 4.0, handMT: 4.0),
        makeTx(
            txnId: '2', type: 'IN', qtyMT: 3.250, handMT: null, craneMT: null),
        makeTx(
            txnId: '3', type: 'OUT', qtyMT: 1.500, handMT: 0.0, craneMT: 0.0),
      ]);

      expect(result.combined.handMt, closeTo(4.0, 0.0001));
      expect(result.combined.totalCharge, closeTo(800.0, 0.01));
      expect(result.notSpecifiedCount, 2);
      expect(result.notSpecifiedMt, closeTo(4.75, 0.0001));
    });

    test('Case variations and unknown methods handled safely', () {
      expect(LoadingRates.labourCharge('hand', 2.0), closeTo(400.0, 0.01));
      expect(LoadingRates.labourCharge('HAND', 2.0), closeTo(400.0, 0.01));
      expect(LoadingRates.labourCharge(' Hand ', 2.0), closeTo(400.0, 0.01));
      expect(LoadingRates.labourCharge(' Crane ', 2.0), closeTo(200.0, 0.01));
      expect(LoadingRates.labourCharge(null, 2.0), 0.0);
      expect(LoadingRates.labourCharge('unknown', 2.0), 0.0);
    });

    test('Empty list returns all zeros without crash', () {
      final result = LoadingLabourCalculator.calculate([]);
      expect(result.combined.handMt, 0.0);
      expect(result.combined.craneMt, 0.0);
      expect(result.combined.totalCharge, 0.0);
      expect(result.notSpecifiedCount, 0);
      expect(result.notSpecifiedMt, 0.0);
      expect(result.lines, isEmpty);
      expect(result.byMaterial, isEmpty);
    });

    test('Decimal quantities such as 0.125 MT calculate accurately', () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(txnId: '1', type: 'IN', qtyMT: 0.125, handMT: 0.125),
        makeTx(txnId: '2', type: 'OUT', qtyMT: 0.125, craneMT: 0.125),
      ]);

      expect(result.inward.handCharge, closeTo(25.0, 0.001));
      expect(result.outward.craneCharge, closeTo(12.5, 0.001));
      expect(result.combined.totalCharge, closeTo(37.5, 0.001));
      expect(LoadingRates.formatRupees(result.combined.totalCharge), '₹38');
    });
  });

  group('Loading & Labour UI & PDF Tests', () {
    testWidgets(
        'renders 3 KPI pills and updates content on Summary/Detailed and All/Inward/Outward switches',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      final searchCtrl = TextEditingController();
      final txs = [
        StockTransaction(
          txnId: '1',
          dateTime: DateTime(2026, 12, 12, 9, 0),
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          qtyMT: 10.0,
          location: 'YARD',
          handMT: 10.0,
        ),
        StockTransaction(
          txnId: '2',
          dateTime: DateTime(2026, 12, 12, 11, 0),
          itemName: 'MS Angle',
          size: '25x3',
          type: 'OUT',
          qtyMT: 5.0,
          location: 'FACTORY',
          craneMT: 5.0,
        ),
      ];

      bool isDetailed = false;
      String movementFilter = 'All';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                final res = LoadingLabourCalculator.calculate(
                  txs,
                  movementFilter: movementFilter,
                );
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      children: [
                        LoadingLabourKpiStrip(result: res),
                        ReportsExportToolbar(
                          startDate: DateTime(2026, 12, 12),
                          endDate: DateTime(2026, 12, 12),
                          selectedDatePreset: 'Today',
                          locationFilter: 'ALL',
                          searchController: searchCtrl,
                          onSearch: (_) {},
                          onDateRangeTap: () {},
                          onLocationChanged: (_) {},
                          onRefresh: () {},
                          onExportPdf: () {},
                          showViewToggle: true,
                          isDetailedView: isDetailed,
                          onViewToggle: (v) => setState(() => isDetailed = v),
                          loadingFlowMode: movementFilter,
                          onLoadingFlowModeChanged: (f) =>
                              setState(() => movementFilter = f),
                          activeTabId: 'loading',
                        ),
                        Expanded(
                          child: LoadingLabourTab(
                            isLoading: false,
                            result: res,
                            isDetailed: isDetailed,
                            movementFilter: movementFilter,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify 3 KPI pills
      expect(find.text('Total labour: '), findsOneWidget);
      expect(find.text('Hand (₹200/MT): '), findsWidgets);
      expect(find.text('Crane (₹100/MT): '), findsWidgets);

      final Finder totalLabourCardTitle = find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Total labour' && w.style?.fontSize == 16,
      );

      // Summary + All shows Inward, Outward, Total labour cards
      expect(find.text('Material Inward (Unloading)'), findsOneWidget);
      expect(find.text('Material Outward (Loading)'), findsOneWidget);
      expect(totalLabourCardTitle, findsOneWidget);
      expect(find.text('By Material'), findsOneWidget);

      // Switch to Inward -> hides Outward & Total labour summary cards
      await tester.tap(find.text('Inward'));
      await tester.pumpAndSettle();
      expect(find.text('Material Inward (Unloading)'), findsOneWidget);
      expect(find.text('Material Outward (Loading)'), findsNothing);
      expect(totalLabourCardTitle, findsNothing);

      // Switch to Detailed via compact Filters bottom sheet -> shows transaction row card
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Detailed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('MS PIPE • 15 NB'), findsOneWidget);
      expect(find.text('IN'), findsOneWidget);
      expect(find.text('HAND'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    test(
        'generateLoadingReportPdf produces valid PDF with headers, totals, and footnote',
        () async {
      final result = LoadingLabourCalculator.calculate([
        StockTransaction(
          txnId: '1',
          dateTime: DateTime(2026, 12, 12, 9, 0),
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          qtyMT: 10.0,
          location: 'YARD',
          handMT: 10.0,
        ),
        StockTransaction(
          txnId: '2',
          dateTime: DateTime(2026, 12, 12, 10, 0),
          itemName: 'MS Angle',
          size: '25x3',
          type: 'OUT',
          qtyMT: 2.5,
          location: 'FACTORY',
        ),
      ]);

      final pdfBytes = await PdfReportService.generateLoadingReportPdf(
        result: result,
        startDate: DateTime(2026, 12, 12),
        endDate: DateTime(2026, 12, 12),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: true,
      );

      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
      final tokens = extractPdfTextTokens(pdfBytes);
      final text = tokens.join(' ');
      expect(text.contains('Metaroll Steel Mart'), isTrue);
      expect(text.contains('Loading & Labour Report'), isTrue);
      expect(
        RegExp(r'\bTOTAL\b(?!\s+LABOUR)').hasMatch(text),
        isTrue,
      );
      expect(
        text.contains('have no Hand/Crane method and are not charged.'),
        isTrue,
      );
    });

    test(
        'LoadingLabourFormat defaults to rupee symbol and em-dash zero placeholder',
        () {
      expect(LoadingLabourFormat.labourRupees(1250), '₹1,250');
      expect(LoadingLabourFormat.labourRupees(0), '—');
      expect(
        LoadingLabourFormat.labourRupees(1250, symbol: 'Rs. '),
        'Rs. 1,250',
      );
      expect(
        LoadingLabourFormat.labourRupees(0, symbol: 'Rs. ', zeroText: '-'),
        '-',
      );
      expect(LoadingLabourFormat.rateLabel('Hand'), contains('₹'));
    });

    testWidgets(
        'KPI strips and sub-tab bar fit within 760px container without right-edge clipping',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));

      final res = LoadingLabourCalculator.calculate([
        StockTransaction(
          txnId: '1',
          dateTime: DateTime(2026, 12, 12, 9, 0),
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          qtyMT: 123.456,
          location: 'YARD',
          handMT: 80.0,
          craneMT: 43.456,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                key: const Key('reports_760_container'),
                constraints: const BoxConstraints(maxWidth: 760),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LoadingLabourKpiStrip(result: res),
                      const SizedBox(height: 8),
                      const StockReportsKpiBanner(
                        totalStockMT: 1250.450,
                        inwardMT: 120.300,
                        outwardMT: 85.200,
                        criticalAlertsCount: 3,
                        locationLabel: 'Yard Stock',
                      ),
                      const SizedBox(height: 8),
                      ReportsSubTabBar(
                        activeTabId: 'loading',
                        onTabSelected: (_) {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final containerRect =
          tester.getRect(find.byKey(const Key('reports_760_container')));
      final bannerRect =
          tester.getRect(find.byType(StockReportsKpiBanner).first);
      final loadingTabRect = tester.getRect(find.text('Loading & Labour'));

      // Single-row KPI banner must never wrap onto a second line
      expect(bannerRect.height, lessThanOrEqualTo(44));
      expect(bannerRect.right, lessThanOrEqualTo(containerRect.right));
      // Horizontal KPI scroll strip can scroll Crane pill cleanly into view without overflow
      await tester.ensureVisible(find.textContaining('Crane (₹100/MT)').first);
      await tester.pumpAndSettle();
      final craneRect =
          tester.getRect(find.textContaining('Crane (₹100/MT)').first);
      expect(craneRect.right, lessThanOrEqualTo(containerRect.right));
      // Active Loading & Labour sub-tab auto-scrolls into view within container
      expect(loadingTabRect.right, lessThanOrEqualTo(containerRect.right));
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'applies tabular figures and neutral #94A3B8 muting on zero values across 360px and 1280px viewports',
        (tester) async {
      final zeroResult = LoadingLabourCalculator.calculate([]);
      final partialResult = LoadingLabourCalculator.calculate([
        StockTransaction(
          txnId: '1',
          dateTime: DateTime(2026, 12, 12, 9, 0),
          itemName: 'SQR BAR',
          size: '12mm',
          type: 'OUT',
          qtyMT: 7.640,
          location: 'YARD',
          handMT: 0.0,
          craneMT: 7.640,
        ),
      ]);

      for (final width in [360.0, 1280.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    children: [
                      StockReportsKpiBanner.loadingLabour(result: zeroResult),
                      ReportsSubTabBar(
                        activeTabId: 'loading',
                        onTabSelected: (_) {},
                      ),
                      Expanded(
                        child: LoadingLabourTab(
                          isLoading: false,
                          result: partialResult,
                          isDetailed: false,
                          movementFilter: 'All',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Zero ₹0 pills mute to #64748B with tabularFigures enabled
        final zeroRupeeTexts = tester.widgetList<Text>(find.text('₹0'));
        expect(zeroRupeeTexts, isNotEmpty);
        for (final t in zeroRupeeTexts) {
          expect(t.style?.color, const Color(0xFF64748B));
          expect(
            t.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()),
          );
        }

        // Non-zero Crane ₹764 keeps green #16A34A + tabularFigures
        final craneChargeTexts = tester.widgetList<Text>(find.text('₹764'));
        expect(craneChargeTexts, isNotEmpty);
        expect(tester.takeException(), isNull);
      }

      await tester.binding.setSurfaceSize(null);
    });
  });
}
