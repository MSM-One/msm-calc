import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/providers/reports_controller.dart';
import 'package:msm_calc/services/pdf_report_service.dart';
import 'package:msm_calc/utils/report_filename.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('ReportFilename unit tests', () {
    final singleDay = DateTime(2026, 12, 17, 14, 30);
    final rangeStart = DateTime(2026, 12, 16);
    final rangeEnd = DateTime(2026, 12, 20);

    test('maps all 6 report tabs cleanly for single date in Summary mode', () {
      expect(
        ReportFilename.build(tabId: 'today', startDate: singleDay),
        'msm-todays-summary-2026-12-17.pdf',
      );
      expect(
        ReportFilename.build(tabId: 'movement', startDate: singleDay),
        'msm-stock-movement-2026-12-17.pdf',
      );
      expect(
        ReportFilename.build(tabId: 'ledger', startDate: singleDay),
        'msm-stock-ledger-2026-12-17.pdf',
      );
      expect(
        ReportFilename.build(tabId: 'low', startDate: singleDay),
        'msm-low-stock-2026-12-17.pdf',
      );
      expect(
        ReportFilename.build(tabId: 'nonmoving', startDate: singleDay),
        'msm-non-moving-2026-12-17.pdf',
      );
      expect(
        ReportFilename.build(tabId: 'loading', startDate: singleDay),
        'msm-loading-labour-2026-12-17.pdf',
      );
    });

    test('formats multi-day and cross-year ranges as <start>-to-<end>', () {
      expect(
        ReportFilename.build(
          tabId: 'loading',
          startDate: rangeStart,
          endDate: rangeEnd,
        ),
        'msm-loading-labour-2026-12-16-to-2026-12-20.pdf',
      );
      expect(
        ReportFilename.build(
          tabId: 'stock-movement',
          startDate: DateTime(2025, 12, 28),
          endDate: DateTime(2026, 1, 3),
        ),
        'msm-stock-movement-2025-12-28-to-2026-01-03.pdf',
      );
    });

    test(
        'treats ALL location, All/Net Qty movement, and blank search as concise default',
        () {
      expect(
        ReportFilename.build(
          tabId: 'today',
          startDate: singleDay,
          endDate: singleDay,
          isDetailed: false,
          location: 'ALL',
          movement: 'Net Qty',
          searchQuery: '   ',
        ),
        'msm-todays-summary-2026-12-17.pdf',
      );
      expect(
        ReportFilename.build(
          tabId: 'loading',
          startDate: singleDay,
          location: 'All Locations',
          movement: 'All',
        ),
        'msm-loading-labour-2026-12-17.pdf',
      );
    });

    test(
        'appends -detailed, location, movement, and category/search suffixes when narrowed',
        () {
      expect(
        ReportFilename.build(
          tabId: 'today',
          startDate: singleDay,
          isDetailed: true,
          location: 'YARD',
          movement: 'Inward',
          searchQuery: 'MS Pipe 25NB',
        ),
        'msm-todays-summary-2026-12-17-detailed-yard-inward-ms-pipe-25nb.pdf',
      );
      expect(
        ReportFilename.build(
          tabId: 'loading',
          startDate: rangeStart,
          endDate: rangeEnd,
          isDetailed: true,
          location: 'FACTORY',
          movement: 'Outward',
        ),
        'msm-loading-labour-2026-12-16-to-2026-12-20-detailed-factory-outward.pdf',
      );
      expect(
        ReportFilename.build(
          tabId: 'low',
          category: 'MS Angle / Channels',
          startDate: singleDay,
          isDetailed: true,
          location: 'YARD',
        ),
        'msm-low-stock-ms-angle-channels-2026-12-17-detailed-yard.pdf',
      );
    });

    test('sanitizes invalid characters for Windows, browsers, and mobile', () {
      final dirty = ReportFilename.build(
        tabId: 'movement',
        startDate: singleDay,
        location: 'Yard: West/2',
        searchQuery: r'40*20 "Pipe" <A>|?: \test/',
      );

      expect(dirty.startsWith('msm-'), isTrue);
      expect(dirty.endsWith('.pdf'), isTrue);
      expect(dirty, dirty.toLowerCase());
      expect(dirty.contains(RegExp(r'[\s:/\\*?"<>|]')), isFalse);
      expect(dirty.contains('--'), isFalse);
      expect(
        dirty,
        'msm-stock-movement-2026-12-17-yard-west-2-40-20-pipe-a-test.pdf',
      );

      // Punctuation-only search string drops cleanly without trailing hyphen
      expect(
        ReportFilename.build(
          tabId: 'low',
          startDate: singleDay,
          searchQuery: '???///:::',
        ),
        'msm-low-stock-2026-12-17.pdf',
      );

      // Long search queries truncate cleanly without dangling hyphens
      final longName = ReportFilename.build(
        tabId: 'movement',
        startDate: singleDay,
        searchQuery: 'ultra-long-steel-section-dimension-name-123456',
      );
      expect(longName.contains('--'), isFalse);
      expect(longName.contains('-.pdf'), isFalse);
      expect(longName.length, lessThanOrEqualTo(60));
    });
  });

  group('ReportsController & PdfReportService filename integration', () {
    test(
        'ReportsController.buildPdfFilenameForActiveTab reflects active tab and filters',
        () async {
      final controller = ReportsController(autoLoad: false);
      addTearDown(controller.dispose);

      final fixedNow = DateTime(2026, 12, 17);
      controller.setCustomDateRange(
        DateTimeRange(
          start: DateTime(2026, 12, 16),
          end: DateTime(2026, 12, 20),
        ),
      );

      // Today defaults to Detailed view; switching to Summary produces concise name
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-todays-summary-2026-12-16-to-2026-12-20-detailed.pdf',
      );
      controller.setTodayTabMode('Summary');
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-todays-summary-2026-12-16-to-2026-12-20.pdf',
      );

      controller.setTodayFlowMode('Inward');
      controller.selectLocation('YARD');
      controller.searchController.text = '15 NB';
      controller.onSearchChanged('15 NB');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-todays-summary-2026-12-16-to-2026-12-20-yard-inward-15-nb.pdf',
      );

      // Switching tabs keeps filters without resetting
      controller.selectTab('loading');
      controller.setLoadingFlowMode('Outward');
      controller.setViewDetailed(true);
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-loading-labour-2026-12-16-to-2026-12-20-detailed-yard-outward-15-nb.pdf',
      );

      // Low Stock uses snapshot date (single date) even when a range is active
      controller.selectTab('low');
      controller.setViewDetailed(false);
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-low-stock-2026-12-17-yard-15-nb.pdf',
      );

      controller.selectTab('movement');
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-stock-movement-2026-12-16-to-2026-12-20-yard-15-nb.pdf',
      );

      controller.selectTab('ledger');
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-stock-ledger-2026-12-16-to-2026-12-20-yard-15-nb.pdf',
      );

      controller.selectTab('nonmoving');
      expect(
        controller.buildPdfFilenameForActiveTab(now: fixedNow),
        'msm-non-moving-2026-12-16-to-2026-12-20-yard-15-nb.pdf',
      );
    });

    test(
        'PdfReportService.generateStockLedgerReport preserves public signature with optional filename',
        () {
      const Future<void> Function({
        required List<StockTransaction> transactions,
        required DateTime currentDate,
        DateTime? startDate,
        DateTime? endDate,
        String? filename,
      }) exportFn = PdfReportService.generateStockLedgerReport;

      expect(exportFn, isNotNull);
    });
  });
}
