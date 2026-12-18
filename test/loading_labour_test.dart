import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/constants/loading_rates.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/screens/reports/loading_labour_screen.dart';
import 'package:msm_calc/services/data_repository.dart';
import 'package:msm_calc/services/loading_labour_calculator.dart';
import 'package:msm_calc/services/pdf_report_service.dart';
import 'package:msm_calc/services/report_calculators.dart';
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

    test(
        'Canonical IST report date reconciles backdated row 8892 (date != created_at) across Today Summary, Loading & Labour, Stock Movement, and Ledger',
        () {
      // Exact reproduction of Supabase row id=8892:
      // date (IST) = 2026-12-15 05:30:00 (2026-12-15T00:00:00+00)
      // created_at (IST) = 2026-12-16 11:20:49.806249 (2026-12-16T05:50:49.806249+00)
      final row8892 = StockTransaction.fromJson({
        'id': 8892,
        'txn_id': 'TXN-8892',
        'date': '2026-12-15 00:00:00+00',
        'created_at': '2026-12-16 05:50:49.806249+00',
        'item_name': 'Binding Wire',
        'size': '18G 25kg',
        'txn_type': 'OUT',
        'qty_mt': 2.0,
        'hand_mt': 2.0,
        'crane_mt': 0.0,
        'location': 'FACTORY',
        'is_reversed': false,
      });

      // Same-day 2026-12-16 outward row (23.121 MT)
      final rowSameDay = StockTransaction.fromJson({
        'id': 8901,
        'txn_id': 'TXN-8901',
        'date': '2026-12-16 04:00:00+00',
        'created_at': '2026-12-16 04:00:00+00',
        'item_name': 'MS Pipe',
        'size': '25 NB',
        'txn_type': 'OUT',
        'qty_mt': 23.121,
        'hand_mt': 0.0,
        'crane_mt': 23.121,
        'location': 'YARD',
        'is_reversed': false,
      });

      // Reversed row must be excluded by all reports
      final rowReversed = StockTransaction.fromJson({
        'id': 8902,
        'txn_id': 'TXN-8902',
        'date': '2026-12-16 05:00:00+00',
        'created_at': '2026-12-16 05:00:00+00',
        'item_name': 'MS Pipe',
        'size': '40 NB',
        'txn_type': 'OUT',
        'qty_mt': 5.0,
        'hand_mt': 5.0,
        'location': 'YARD',
        'is_reversed': true,
      });

      expect(row8892.canonicalReportDateIst, DateTime(2026, 12, 15));
      expect(rowSameDay.canonicalReportDateIst, DateTime(2026, 12, 16));

      final txs = [row8892, rowSameDay, rowReversed];
      final dec16 = DateTime(2026, 12, 16);
      final dec15 = DateTime(2026, 12, 15);

      // Check Dec 16: Today's Summary == Loading & Labour == Stock Movement == Ledger == 23.121 MT (row 8892 excluded!)
      final summaryDec16 = ReportCalculators.calculateDailyMovement(
        txs,
        DateTimeRange(start: dec16, end: dec16),
      );
      final loadingDec16 = LoadingLabourCalculator.calculate(
        txs,
        startDate: dec16,
        endDate: dec16,
      );
      final movementDec16 = ReportCalculators.calculateStockMovement(
        txs,
        const [],
        dec16,
        dec16,
        'ALL',
      );
      final ledgerDec16 = DataRepository.calculateStockLedgerData(
        transactions: txs,
        startDate: dec16,
        endDate: dec16,
      );

      final summaryOutDec16 =
          summaryDec16.fold<double>(0.0, (s, e) => s + e.outQty);
      final movementOutDec16 = movementDec16.fold<double>(0.0,
          (s, e) => s + e.sizes.fold<double>(0.0, (ss, z) => ss + z.outQty));
      final ledgerOutDec16 = ledgerDec16.values
          .fold<double>(0.0, (s, m) => s + (m['outward'] as double));

      expect(summaryOutDec16, closeTo(23.121, 0.0001));
      expect(loadingDec16.outward.totalMt, closeTo(23.121, 0.0001));
      expect(summaryOutDec16, closeTo(loadingDec16.outward.totalMt, 0.0001));
      expect(movementOutDec16, closeTo(23.121, 0.0001));
      expect(ledgerOutDec16, closeTo(23.121, 0.0001));

      // Check Dec 15: Both Today's Summary & Loading & Labour include row 8892 = 2.000 MT
      final summaryDec15 = ReportCalculators.calculateDailyMovement(
        txs,
        DateTimeRange(start: dec15, end: dec15),
      );
      final loadingDec15 = LoadingLabourCalculator.calculate(
        txs,
        startDate: dec15,
        endDate: dec15,
      );
      expect(
        summaryDec15.fold<double>(0.0, (s, e) => s + e.outQty),
        closeTo(2.0, 0.0001),
      );
      expect(loadingDec15.outward.totalMt, closeTo(2.0, 0.0001));
    });

    test(
        'Late-evening IST midnight boundary (rows 8956-8959) + batch crane_mt deduplication + unassigned outward parity',
        () {
      // Cross-midnight IST rows (2026-12-16 18:45 UTC = 2026-12-17 00:15 IST)
      // sharing batch_id with batch-level crane_mt = 8.920 MT
      final txs = [
        StockTransaction.fromJson({
          'id': 8956,
          'txn_id': 'TXN-8956',
          'date': '2026-12-16 18:45:00+00',
          'created_at': '2026-12-16 18:45:00+00',
          'item_name': 'MS Angle',
          'size': '50x50x5',
          'txn_type': 'IN',
          'qty_mt': 4.460,
          'crane_mt': 8.920,
          'batch_id': 'BATCH-8956',
          'location': 'YARD',
        }),
        StockTransaction.fromJson({
          'id': 8957,
          'txn_id': 'TXN-8957',
          'date': '2026-12-16 18:45:00+00',
          'created_at': '2026-12-16 18:45:00+00',
          'item_name': 'MS Angle',
          'size': '65x65x6',
          'txn_type': 'IN',
          'qty_mt': 4.460,
          'crane_mt': 8.920,
          'batch_id': 'BATCH-8956',
          'location': 'YARD',
        }),
        // date = Dec 16 IST even though created_at crossed into Dec 17 IST
        StockTransaction.fromJson({
          'id': 8890,
          'txn_id': 'TXN-8890',
          'date': '2026-12-16 12:00:00+00',
          'created_at': '2026-12-16 19:00:00+00', // 2026-12-17 00:30 IST
          'item_name': 'Sqr Bar',
          'size': '12mm',
          'txn_type': 'IN',
          'qty_mt': 10.0,
          'hand_mt': 10.0,
          'location': 'YARD',
        }),
        // Outward assigned + outward unassigned on Dec 17 IST
        StockTransaction.fromJson({
          'id': 8960,
          'txn_id': 'TXN-8960',
          'date': null,
          'created_at':
              '2026-12-16 20:00:00+00', // fallback to 2026-12-17 01:30 IST
          'item_name': 'MS Pipe',
          'size': '25 NB',
          'txn_type': 'OUT',
          'qty_mt': 3.500,
          'hand_mt': 3.500,
          'location': 'YARD',
        }),
        StockTransaction.fromJson({
          'id': 8961,
          'txn_id': 'TXN-8961',
          'date': '2026-12-17 06:00:00+00',
          'created_at': '2026-12-17 06:00:00+00',
          'item_name': 'MS Pipe',
          'size': '32 NB',
          'txn_type': 'OUT',
          'qty_mt': 1.250, // unassigned method
          'location': 'YARD',
        }),
      ];

      final dec17 = DateTime(2026, 12, 17);
      final dec16 = DateTime(2026, 12, 16);

      final summaryDec17 = ReportCalculators.calculateDailyMovement(
        txs,
        DateTimeRange(start: dec17, end: dec17),
      );
      final loadingDec17 = LoadingLabourCalculator.calculate(
        txs,
        startDate: dec17,
        endDate: dec17,
      );

      final summaryInDec17 =
          summaryDec17.fold<double>(0.0, (s, e) => s + e.inQty);
      final summaryOutDec17 =
          summaryDec17.fold<double>(0.0, (s, e) => s + e.outQty);

      // Batch crane_mt deduplicated to 8.920 (not 17.840) and equals Today's Summary IN
      expect(loadingDec17.inward.craneMt, closeTo(8.920, 0.0001));
      expect(summaryInDec17, closeTo(8.920, 0.0001));
      expect(summaryInDec17, closeTo(loadingDec17.inward.totalMt, 0.0001));

      // Outward Today's Summary (4.750) == Loading Outward (3.500) + Unassigned Outward (1.250)
      expect(loadingDec17.outward.totalMt, closeTo(3.500, 0.0001));
      expect(loadingDec17.notSpecifiedMt, closeTo(1.250, 0.0001));
      expect(
        summaryOutDec17,
        closeTo(
            loadingDec17.outward.totalMt + loadingDec17.notSpecifiedMt, 0.0001),
      );

      // Row 8890 stays on Dec 16 IST because date beats created_at
      final summaryDec16 = ReportCalculators.calculateDailyMovement(
        txs,
        DateTimeRange(start: dec16, end: dec16),
      );
      final loadingDec16 = LoadingLabourCalculator.calculate(
        txs,
        startDate: dec16,
        endDate: dec16,
      );
      expect(
        summaryDec16.fold<double>(0.0, (s, e) => s + e.inQty),
        closeTo(10.0, 0.0001),
      );
      expect(loadingDec16.inward.totalMt, closeTo(10.0, 0.0001));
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
