import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/constants/loading_rates.dart';
import 'package:msm_calc/models/report_models.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/providers/reports_controller.dart';
import 'package:msm_calc/services/data_repository.dart';
import 'package:msm_calc/services/loading_labour_calculator.dart';
import 'package:provider/provider.dart';
import 'package:msm_calc/utils/formatters.dart';
import 'package:msm_calc/utils/item_order_util.dart';
import 'package:msm_calc/widgets/reports/desktop_reports_layout.dart';
import 'package:msm_calc/widgets/reports/enterprise_stock_movement_table.dart';
import 'package:msm_calc/widgets/reports/loading_labour_desktop_table.dart';
import 'package:msm_calc/widgets/reports/mobile_reports_layout.dart';
import 'package:msm_calc/widgets/reports/report_filters_panel.dart';
import 'package:msm_calc/widgets/reports/report_styles.dart';
import 'package:msm_calc/widgets/reports/reports_sub_tab_bar.dart';
import 'package:msm_calc/widgets/reports/stock_reports_kpi_banner.dart';
import 'package:msm_calc/screens/reports/todays_summary_screen.dart';
import 'package:msm_calc/screens/reports/low_stock_report_screen.dart';
import 'package:msm_calc/screens/reports/stock_ledger_screen.dart';
import 'package:msm_calc/screens/professional_reports_screen.dart';
import 'package:msm_calc/widgets/reports/reports_export_toolbar.dart';
import 'package:msm_calc/widgets/reports/report_bottom_action_bar.dart';

void main() {
  group('ItemOrderUtil Canonical Sequence Tests', () {
    test('14 canonical categories are strictly prioritized in order', () {
      expect(ItemOrderUtil.canonicalSequence.length, 14);
      expect(ItemOrderUtil.canonicalSequence[0], 'MS Pipe');
      expect(ItemOrderUtil.canonicalSequence[1], 'MS Angle');
      expect(ItemOrderUtil.canonicalSequence[2], 'MS Channel');
      expect(ItemOrderUtil.canonicalSequence[3], 'Binding Wire');
      expect(ItemOrderUtil.canonicalSequence[4], 'Nails');
      expect(ItemOrderUtil.canonicalSequence[5], 'Sqr Bar');
      expect(ItemOrderUtil.canonicalSequence[6], 'Round Bar');
      expect(ItemOrderUtil.canonicalSequence[7], 'Flats');
      expect(ItemOrderUtil.canonicalSequence[8], 'HR Pipe');
      expect(ItemOrderUtil.canonicalSequence[9], 'MS Structure ISMC');
      expect(ItemOrderUtil.canonicalSequence[10], 'Heavy Structure ISMB');
      expect(ItemOrderUtil.canonicalSequence[11], 'Barbed Wire');
      expect(ItemOrderUtil.canonicalSequence[12], 'GATE Channel');
      expect(ItemOrderUtil.canonicalSequence[13], 'ERW Pipe');

      // Sorting test
      final list = ['Flats', 'MS Pipe', 'Nails', 'MS Angle'];
      list.sort(ItemOrderUtil.compare);
      expect(list, ['MS Pipe', 'MS Angle', 'Nails', 'Flats']);
    });
  });

  group('StockReportsKpiBanner Widget Tests', () {
    testWidgets('renders 4 metric cards with correct data formatting',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StockReportsKpiBanner(
              totalStockMT: 1250.450,
              inwardMT: 120.300,
              outwardMT: 85.200,
              criticalAlertsCount: 3,
              locationLabel: 'All Locations',
              dateRangeLabel: 'Today',
            ),
          ),
        ),
      );

      expect(find.text('Total Stock: '), findsOneWidget);
      expect(find.text('1250.450 MT'), findsOneWidget);
      expect(find.text('Period In: '), findsOneWidget);
      expect(find.text('120.300 MT'), findsOneWidget);
      expect(find.text('Period Out: '), findsOneWidget);
      expect(find.text('85.200 MT'), findsOneWidget);
      expect(find.text('Alerts: '), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });
  });

  group('ReportsSubTabBar Widget Tests', () {
    testWidgets('renders all 5 sub-report tabs and handles tab selection',
        (WidgetTester tester) async {
      String selectedTab = 'today';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return ReportsSubTabBar(
                  activeTabId: selectedTab,
                  onTabSelected: (id) => setState(() => selectedTab = id),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text("Today's Summary"), findsOneWidget);
      expect(find.text('Stock Movement'), findsOneWidget);
      expect(find.text('Stock Ledger'), findsOneWidget);
      expect(find.text('Low Stock'), findsOneWidget);
      expect(find.text('Non-Moving'), findsOneWidget);

      await tester.tap(find.text('Stock Movement'));
      await tester.pumpAndSettle();
      expect(selectedTab, 'movement');
    });
  });

  group('EnterpriseStockMovementTable Widget Tests', () {
    testWidgets('renders category groups and items in canonical sequence',
        (WidgetTester tester) async {
      final mockData = <String, Map<String, List<StockMovementEntry>>>{
        'Flats': {
          'Flat 25x5': [
            StockMovementEntry(
              category: 'Flats',
              item: 'Flat 25x5',
              sizes: [
                StockSizeMovement(
                  label: '25x5 (1.00kg)',
                  opening: 10.0,
                  inQty: 5.0,
                  outQty: 2.0,
                  closing: 13.0,
                ),
              ],
            ),
          ],
        },
        'MS Pipe': {
          'Pipe 1/2"': [
            StockMovementEntry(
              category: 'MS Pipe',
              item: 'Pipe 1/2"',
              sizes: [
                StockSizeMovement(
                  label: '1/2" (1.20mm)',
                  opening: 5.0,
                  inQty: 2.0,
                  outQty: 8.0,
                  closing: -1.0, // Negative balance test
                ),
              ],
            ),
          ],
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnterpriseStockMovementTable(
              groupedReport: mockData,
              isDetailed: true,
              expandedCategories: const {'MS Pipe', 'Flats'},
              onCategoryToggle: (_) {},
            ),
          ),
        ),
      );

      // MS Pipe should come before Flats according to canonical sequence
      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('FLATS'), findsOneWidget);
      expect(find.text('CLOSING (MT)'), findsWidgets);
      expect(find.text('-1.000'), findsWidgets);
      expect(find.text('13.000'), findsWidgets);
    });
  });

  group('TodaySummaryTab Unified Card View Tests', () {
    testWidgets(
        'renders unified detailed cards and bottom action bar on wide desktop (1280x800)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool pdfExported = false;

      final mockDailyMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '1" (1.2mm)',
          openingQty: 100.0,
          inQty: 25.0,
          outQty: 10.0,
          closingQty: 115.0,
        ),
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '2" (1.6mm)',
          openingQty: 50.0,
          inQty: 0.0,
          outQty: 5.0,
          closingQty: 45.0,
        ),
        DailyMovementEntry(
          category: 'Flats',
          itemName: 'Flats',
          size: '25x5',
          openingQty: 30.0,
          inQty: 10.0,
          outQty: 0.0,
          closingQty: 40.0,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: TodaySummaryTab(
                  isLoading: false,
                  filteredDailyMovement: mockDailyMovements,
                  emptyState: const Text('Empty'),
                  onExportPdf: () => pdfExported = true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unified cards render MS PIPE and FLATS without split-view sidebar
      expect(find.text('CATEGORIES'), findsNothing);
      expect(find.text('SIZE & SECTION'), findsNothing);
      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('FLATS'), findsOneWidget);
      expect(find.text('Green: Net Inward | Red: Net Outward'), findsNothing);
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      expect(find.text('Qty (MT)'), findsWidgets);
      expect(find.text('10.000'), findsWidgets);
      expect(find.text('15.000'), findsOneWidget);
      expect(find.text('-5.000'), findsOneWidget);
      expect(find.text('+15.000 MT'), findsNothing);

      // Top KPI header displays Total Net Qty (MT) = 20.000; footer displays SKU/category count + Export PDF
      expect(find.text('Total Net Qty (MT)'), findsOneWidget);
      expect(find.text('20.000'), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('3 SKUs · 2 categories'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.tap(find.text('Export PDF'));
      await tester.pumpAndSettle();
      expect(pdfExported, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'renders unified summary cards when selectedTab is Summary and drills down to Detailed on tap',
        (tester) async {
      String? changedTab;
      final mockDailyMovements = [
        DailyMovementEntry(
          category: 'MS Angle',
          itemName: 'MS Angle',
          size: '25x3',
          openingQty: 0.0,
          inQty: 2.500,
          outQty: 1.000,
          closingQty: 1.500,
        ),
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.000,
          outQty: 2.000,
          closingQty: 13.000,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockDailyMovements,
              selectedTab: 'Summary',
              emptyState: const Text('Empty'),
              onTabChanged: (tab) => changedTab = tab,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Summary Cards with bare tabular figures, inline drill-down chevron, and footer SKU/category count
      expect(find.text('DAILY CATEGORY SUMMARY'), findsNothing);
      expect(find.text('Total Net Qty (MT)'), findsOneWidget);
      expect(find.text('4.500'), findsOneWidget);
      expect(find.text('2 SKUs · 2 categories'), findsWidgets);
      expect(find.text('MS Pipe'), findsOneWidget);
      expect(find.text('MS Angle'), findsOneWidget);
      expect(find.text('3.000'), findsWidgets);
      expect(find.text('1.500'), findsWidgets);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('2 SKUs · 2 categories'),
        ),
        findsOneWidget,
      );

      // Tap MS Angle card to expand inline and reveal item size rows
      await tester.tap(find.text('MS Angle'));
      await tester.pumpAndSettle();
      expect(find.text('25x3'), findsOneWidget);
      expect(changedTab, isNull);
    });
  });

  group('ReportsExportToolbar View Mode Toggle Tests', () {
    testWidgets('renders [ Summary | Detailed ] toggle and triggers callback',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      bool? toggledView;
      final searchCtrl = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportsExportToolbar(
              startDate: DateTime(2026, 9, 3),
              endDate: DateTime(2026, 9, 3),
              selectedDatePreset: 'Today',
              locationFilter: 'ALL',
              searchController: searchCtrl,
              onSearch: (_) {},
              onDateRangeTap: () {},
              onLocationChanged: (_) {},
              onRefresh: () {},
              onExportPdf: () {},
              onExportCsv: () {},
              showViewToggle: true,
              isDetailedView: true,
              onViewToggle: (val) => toggledView = val,
              activeTabId: 'today',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Active filter count badge shows Filters •1 when Detailed view is active;
      // selections are staged until Apply is tapped
      await tester.tap(find.text('Filters •1'));
      await tester.pumpAndSettle();
      expect(find.text('Summary'), findsWidgets);
      expect(find.text('Detailed'), findsWidgets);

      // Tap Summary inside bottom sheet (staged, not yet committed)
      await tester.tap(find.text('Summary').last);
      await tester.pumpAndSettle();
      expect(toggledView, isNull);
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(toggledView, equals(false));

      // Re-pump with isDetailedView = false and tap Detailed + Apply inside Filters sheet
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportsExportToolbar(
              startDate: DateTime(2026, 9, 3),
              endDate: DateTime(2026, 9, 3),
              selectedDatePreset: 'Today',
              locationFilter: 'ALL',
              searchController: searchCtrl,
              onSearch: (_) {},
              onDateRangeTap: () {},
              onLocationChanged: (_) {},
              onRefresh: () {},
              onExportPdf: () {},
              onExportCsv: () {},
              showViewToggle: true,
              isDetailedView: false,
              onViewToggle: (val) => toggledView = val,
              activeTabId: 'today',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Detailed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(toggledView, equals(true));
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'does not render [ Active Only | All Sizes ] toggle buttons in ReportsExportToolbar',
        (tester) async {
      final searchCtrl = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportsExportToolbar(
              startDate: DateTime(2026, 9, 3),
              endDate: DateTime(2026, 9, 3),
              selectedDatePreset: 'Today',
              locationFilter: 'ALL',
              searchController: searchCtrl,
              onSearch: (_) {},
              onDateRangeTap: () {},
              onLocationChanged: (_) {},
              onRefresh: () {},
              onExportPdf: () {},
              onExportCsv: () {},
              activeTabId: 'today',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure Active Only and All Sizes toggle options are not present
      expect(find.text('Active Only'), findsNothing);
      expect(find.text('All Sizes'), findsNothing);
    });

    testWidgets(
        'renders unified filter card on wide desktop (>1200px) without overflow',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      final searchCtrl = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: ReportsExportToolbar(
                  startDate: DateTime(2026, 9, 3),
                  endDate: DateTime(2026, 9, 3),
                  selectedDatePreset: 'Today',
                  locationFilter: 'ALL',
                  searchController: searchCtrl,
                  onSearch: (_) {},
                  onDateRangeTap: () {},
                  onLocationChanged: (_) {},
                  onRefresh: () {},
                  onExportPdf: () {},
                  onExportCsv: () {},
                  showViewToggle: true,
                  isDetailedView: true,
                  onViewToggle: (_) {},
                  activeTabId: 'today',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Today, 3 Sep 2026'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('Detailed'), findsOneWidget);
      expect(find.text('Inward'), findsOneWidget);
      expect(find.text('Outward'), findsOneWidget);
      expect(find.text('Net Qty'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('TodaySummaryTab Flow Filtering Tests', () {
    testWidgets('filters detail rows to inward > 0 in Inward mode on desktop',
        (tester) async {
      final mockMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.000,
          outQty: 0.0,
          closingQty: 15.000,
        ),
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '20 NB',
          openingQty: 8.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 8.000,
        ),
      ];

      await tester.binding.setSurfaceSize(const Size(1200, 800));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Inward',
              activeOnly: true,
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('15 NB'), findsOneWidget);
      expect(find.text('20 NB'), findsNothing);
      expect(find.text('Total Inward (MT)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('displays empty flow state when no movements match Inward mode',
        (tester) async {
      final mockMovements = [
        DailyMovementEntry(
          category: 'MS Angle',
          itemName: 'MS Angle',
          size: '25x3',
          openingQty: 5.0,
          inQty: 0.0,
          outQty: 1.0,
          closingQty: 4.0,
        ),
      ];

      await tester.binding.setSurfaceSize(const Size(1200, 800));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Inward',
              activeOnly: true,
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No inward stock movements recorded on this date.'),
        findsOneWidget,
      );

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('TodaySummaryTab Mobile View (< 600px) Tests', () {
    testWidgets(
        'renders 2-tier compact header in ReportsExportToolbar on mobile viewport (< 600px)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final searchCtrl = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportsExportToolbar(
              startDate: DateTime(2026, 9, 3),
              endDate: DateTime(2026, 9, 3),
              selectedDatePreset: 'Today',
              locationFilter: 'ALL',
              searchController: searchCtrl,
              onSearch: (_) {},
              onDateRangeTap: () {},
              onLocationChanged: (_) {},
              onRefresh: () {},
              onExportPdf: () {},
              onExportCsv: () {},
              showViewToggle: true,
              isDetailedView: false,
              onViewToggle: (_) {},
              activeTabId: 'today',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Compact 1-row toolbar: search + Filters button + visible date chip (no duplicate refresh icon)
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Search items, sizes...'), findsOneWidget);
      expect(find.text('Filters'), findsOneWidget);
      expect(find.text('Today, 3 Sep 2026'), findsOneWidget);
      expect(find.text('All Locations'), findsOneWidget);
      expect(find.text('Summary'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsNothing);

      // Opening Filters sheet reveals location, date presets, and view toggle
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Summary'), findsWidgets);
      expect(find.text('Detailed'), findsWidgets);

      // Oversized action buttons should NOT be in toolbar on mobile
      expect(find.text('Export CSV'), findsNothing);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'renders Modern Enterprise Category Cards and Bottom Action Bar in Summary mode on mobile',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      bool pdfExported = false;
      String? changedTab;

      final mockMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.000,
          outQty: 2.000,
          closingQty: 13.000,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Summary',
              activeOnly: true,
              emptyState: const Text('Empty'),
              onTabChanged: (tab) => changedTab = tab,
              onExportPdf: () => pdfExported = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Category Card Header & Bare Formatted Value + Inline Expand
      expect(find.text('MS Pipe'), findsOneWidget);
      expect(find.text('3.000'), findsWidgets);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);

      // Verify Bottom Action Bar (live count, no duplicate total)
      expect(find.text('1 SKU · 1 category'), findsWidgets);
      expect(find.text('Export PDF'), findsOneWidget);

      // Tap Export PDF in Bottom Action Bar
      await tester.tap(find.text('Export PDF'));
      await tester.pumpAndSettle();
      expect(pdfExported, isTrue);

      // Tap category card to expand inline cleanly
      await tester.tap(find.text('MS Pipe'));
      await tester.pumpAndSettle();
      expect(find.text('15 NB'), findsOneWidget);
      expect(changedTab, isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'renders mobile accordion with horizontally scrollable table in Detailed mode',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      final mockMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.000,
          outQty: 2.000,
          closingQty: 13.000,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              activeOnly: true,
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Accordion header should be visible
      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('Qty (MT)'), findsWidgets);
      expect(find.text('3.000'), findsWidgets);

      // Size row and bottom action bar visible
      expect(find.text('15 NB'), findsOneWidget);
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('TodaySummaryTab Total Quantity Bottom Bar Tests', () {
    final mockMovements = [
      DailyMovementEntry(
        category: 'MS Pipe',
        itemName: 'MS Pipe',
        size: '15 NB',
        openingQty: 10.0,
        inQty: 5.000,
        outQty: 2.000,
        closingQty: 13.000,
      ),
      DailyMovementEntry(
        category: 'MS Angle',
        itemName: 'MS Angle',
        size: '25x3',
        openingQty: 20.0,
        inQty: 3.500,
        outQty: 1.000,
        closingQty: 22.500,
      ),
    ];

    testWidgets(
        'renders dynamic Total Inward Qty bottom bar with correct badge text in Inward flow mode',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Inward',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure no old top banner exists
      expect(find.byKey(const Key('today_total_qty_banner')), findsNothing);

      // Total Inward = 5.000 + 3.500 = 8.500 in KPI header; footer shows SKU/category count
      expect(find.text('Total Inward (MT)'), findsOneWidget);
      expect(find.text('8.500'), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('2 SKUs · 2 categories'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'renders dynamic Total Outward Qty bottom bar with correct badge text in Outward flow mode',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Outward',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure no old top banner exists
      expect(find.byKey(const Key('today_total_qty_banner')), findsNothing);

      // Total Outward = 2.000 + 1.000 = 3.000 in KPI header; footer shows SKU/category count
      expect(find.text('Total Outward (MT)'), findsOneWidget);
      expect(find.text('3.000'), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('2 SKUs · 2 categories'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'renders dynamic Total Net Qty bottom bar across mobile summary and detailed views',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      // Mobile Summary View
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Summary',
              selectedFlow: 'Net Qty',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Total Net = (5.000 - 2.000) + (3.500 - 1.000) = 3.000 + 2.500 = 5.500
      expect(find.byKey(const Key('today_total_qty_banner')), findsNothing);
      expect(find.text('Total Net Qty (MT)'), findsOneWidget);
      expect(find.text('5.500'), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('2 SKUs · 2 categories'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      // Mobile Detailed View
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Net Qty',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('today_total_qty_banner')), findsNothing);
      expect(find.text('Total Net Qty (MT)'), findsOneWidget);
      expect(find.text('5.500'), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('2 SKUs · 2 categories'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('ReportBottomActionBar Shared Widget Tests', () {
    testWidgets(
        'renders custom label, formatted MT quantity, custom badge colors, and triggers export callback',
        (tester) async {
      bool exported = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: ReportBottomActionBar(
              barKey: const Key('test_bottom_bar'),
              label: 'Total Custom Metric',
              totalQty: 145.789,
              badgeColor: const Color(0xFFFEE2E2),
              badgeTextColor: const Color(0xFFDC2626),
              onExportPdf: () => exported = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('test_bottom_bar')), findsOneWidget);
      expect(find.text('Total Custom Metric'), findsOneWidget);
      expect(find.text('145.789 MT'), findsOneWidget);
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.tap(find.text('Export PDF'));
      await tester.pumpAndSettle();
      expect(exported, isTrue);
    });

    testWidgets('displays loading indicator when isPdfLoading is true',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: ReportBottomActionBar(
              barKey: const Key('test_loading_bar'),
              label: 'Total Qty',
              totalQty: 10.0,
              isPdfLoading: true,
              onExportPdf: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Exporting...'), findsOneWidget);
    });
  });

  group('EnterpriseStockMovementTable Total Quantity Bottom Bar Tests', () {
    testWidgets(
        'renders Total Closing Stock bottom bar with aggregated closing quantity and export PDF button',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 800));
      bool pdfExported = false;

      final mockData = <String, Map<String, List<StockMovementEntry>>>{
        'MS Pipe': {
          'Pipe 1"': [
            StockMovementEntry(
              category: 'MS Pipe',
              item: 'Pipe 1"',
              sizes: [
                StockSizeMovement(
                  label: '1" (1.20mm)',
                  opening: 10.0,
                  inQty: 5.0,
                  outQty: 2.0,
                  closing: 13.0,
                ),
                StockSizeMovement(
                  label: '2" (1.60mm)',
                  opening: 20.0,
                  inQty: 2.0,
                  outQty: 4.0,
                  closing: 18.0,
                ),
              ],
            ),
          ],
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnterpriseStockMovementTable(
              groupedReport: mockData,
              isDetailed: true,
              expandedCategories: const {'MS Pipe'},
              onCategoryToggle: (_) {},
              onExportPdf: () => pdfExported = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Total Closing Stock = 13.0 + 18.0 = 31.000 in KPI header; footer shows SKU/category count
      expect(find.text('Total Closing Stock (MT)'), findsOneWidget);
      expect(find.text('31.000'), findsWidgets);
      expect(find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          matching: find.text('2 SKUs · 1 category'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.tap(find.text('Export PDF'));
      await tester.pumpAndSettle();
      expect(pdfExported, isTrue);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('LowStockReportScreen Total Quantity Bottom Bar Tests', () {
    testWidgets('renders Total Low Stock Qty bottom bar on mobile (< 900px)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      final mockItems = [
        {
          'id': '1',
          'item_name': 'MS Pipe',
          'category_name': 'MS Pipe',
          'size_description': '1" (1.2mm)',
          'low_stock_qty': 2.500,
        },
        {
          'id': '2',
          'item_name': 'MS Angle',
          'category_name': 'MS Angle',
          'size_description': '25x3',
          'low_stock_qty': 1.250,
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: LowStockReportScreen(
            items: mockItems,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Total Low Stock = 2.500 + 1.250 = 3.750 MT
      expect(find.byKey(const Key('low_stock_report_total_qty_bottom_bar')),
          findsOneWidget);
      expect(find.text('Total Low Stock Qty'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('low_stock_report_total_qty_bottom_bar')),
          matching: find.text('3.750 MT'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'removes sticky bottom bar and renders AppBar summary badge on desktop (>= 900px)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      final mockItems = [
        {
          'id': '1',
          'item_name': 'MS Pipe',
          'category_name': 'MS Pipe',
          'size_description': '1" (1.2mm)',
          'low_stock_qty': 2.500,
        },
        {
          'id': '2',
          'item_name': 'MS Angle',
          'category_name': 'MS Angle',
          'size_description': '25x3',
          'low_stock_qty': 1.250,
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: LowStockReportScreen(
            items: mockItems,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Sticky bottom bar must NOT be rendered on desktop
      expect(find.byKey(const Key('low_stock_report_total_qty_bottom_bar')),
          findsNothing);
      // AppBar summary badge and single Export PDF button must be present
      expect(find.text('Total Low Stock: 3.750 MT'), findsOneWidget);
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('StockLedgerScreen Total Quantity Bottom Bar Tests', () {
    testWidgets(
        'renders Total Closing Stock bottom bar on mobile with calculated quantity',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      final now = DateTime.now();
      DataRepository.allTransactionsNotifier.value = [
        StockTransaction(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '1" (1.2mm)',
          qtyMT: 10.0,
          type: 'INWARD',
          dateTime: now,
          location: 'YARD',
        ),
        StockTransaction(
          txnId: '2',
          itemName: 'MS Pipe',
          size: '1" (1.2mm)',
          qtyMT: 3.0,
          type: 'OUTWARD',
          dateTime: now,
          location: 'YARD',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: StockLedgerScreen(
            isLoading: false,
            startDate: DateTime(now.year, now.month, 1),
            endDate: now,
            locationFilter: 'ALL',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stock_ledger_total_qty_bottom_bar')),
          findsOneWidget);
      expect(find.text('Total Closing Stock'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('stock_ledger_total_qty_bottom_bar')),
          matching: find.text('7.000 MT'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('ProfessionalReportsScreen Total Quantity Bottom Bar Tests', () {
    testWidgets('renders correct bottom action bar for stock movement tab',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfessionalReportsScreen(
            initialTabId: 'movement',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // On Movement tab
      expect(find.byKey(const Key('movement_total_qty_bottom_bar')),
          findsOneWidget);
      expect(find.text('Total Closing Stock'), findsOneWidget);
      expect(find.text('Export PDF'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('Unified 3-Tab Movement Control & Filtering Tests', () {
    testWidgets(
        'renders 3-tab movement control (Inward | Outward | Net Qty) without overflow on narrow mobile (<400px) and wide desktop (>1200px)',
        (tester) async {
      final searchCtrl = TextEditingController();
      String selectedFlow = 'Net Qty';

      // Narrow mobile (< 400px)
      await tester.binding.setSurfaceSize(const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: ReportsExportToolbar(
                startDate: DateTime(2026, 9, 3),
                endDate: DateTime(2026, 9, 3),
                selectedDatePreset: 'Today',
                locationFilter: 'ALL',
                searchController: searchCtrl,
                onSearch: (_) {},
                onDateRangeTap: () {},
                onLocationChanged: (_) {},
                onRefresh: () {},
                onExportPdf: () {},
                showViewToggle: true,
                isDetailedView: false,
                onViewToggle: (_) {},
                todayFlowMode: selectedFlow,
                onTodayFlowModeChanged: (val) => selectedFlow = val,
                activeTabId: 'today',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inward'), findsOneWidget);
      expect(find.text('Outward'), findsOneWidget);
      expect(find.text('Net Qty'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Inward'));
      await tester.pumpAndSettle();
      expect(selectedFlow, equals('Inward'));

      // Wide desktop (> 1200px) centered in maxWidth: 760
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: ReportsExportToolbar(
                    startDate: DateTime(2026, 9, 3),
                    endDate: DateTime(2026, 9, 3),
                    selectedDatePreset: 'Today',
                    locationFilter: 'ALL',
                    searchController: searchCtrl,
                    onSearch: (_) {},
                    onDateRangeTap: () {},
                    onLocationChanged: (_) {},
                    onRefresh: () {},
                    onExportPdf: () {},
                    showViewToggle: true,
                    isDetailedView: true,
                    onViewToggle: (_) {},
                    todayFlowMode: selectedFlow,
                    onTodayFlowModeChanged: (val) => selectedFlow = val,
                    activeTabId: 'today',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inward'), findsOneWidget);
      expect(find.text('Outward'), findsOneWidget);
      expect(find.text('Net Qty'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Outward'));
      await tester.pumpAndSettle();
      expect(selectedFlow, equals('Outward'));

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'filters categories and sizes in TodaySummaryTab unified desktop Summary & Detailed modes for Inward and Outward',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));

      final mockMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.000,
          outQty: 0.0,
          closingQty: 15.000,
        ),
        DailyMovementEntry(
          category: 'Flats',
          itemName: 'Flats',
          size: '25x5',
          openingQty: 20.0,
          inQty: 0.0,
          outQty: 4.000,
          closingQty: 16.000,
        ),
      ];

      // Inward Summary on Desktop: only MS PIPE should be shown, Total Inward Qty: 5.000 MT
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: TodaySummaryTab(
                  isLoading: false,
                  filteredDailyMovement: mockMovements,
                  selectedTab: 'Summary',
                  selectedFlow: 'Inward',
                  emptyState: const Text('Empty'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MS Pipe'), findsOneWidget);
      expect(find.text('Flats'), findsNothing);
      expect(find.text('Total Inward (MT)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(find.text('5.000'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Outward Detailed on Desktop: only FLATS should be shown
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: TodaySummaryTab(
                  isLoading: false,
                  filteredDailyMovement: mockMovements,
                  selectedTab: 'Detailed',
                  selectedFlow: 'Outward',
                  emptyState: const Text('Empty'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FLATS'), findsOneWidget);
      expect(find.text('MS PIPE'), findsNothing);
      expect(find.text('25x5'), findsOneWidget);
      expect(find.text('15 NB'), findsNothing);
      expect(find.text('Total Outward (MT)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'renders mobile TodaySummaryTab Inward & Outward cards with zero overflow on <400px viewport',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));

      final mockMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.000,
          outQty: 0.0,
          closingQty: 15.000,
        ),
        DailyMovementEntry(
          category: 'Flats',
          itemName: 'Flats',
          size: '25x5',
          openingQty: 20.0,
          inQty: 0.0,
          outQty: 4.000,
          closingQty: 16.000,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Inward',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('FLATS'), findsNothing);
      expect(find.text('Total Inward (MT)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(find.text('5.000'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: mockMovements,
              selectedTab: 'Summary',
              selectedFlow: 'Outward',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Flats'), findsOneWidget);
      expect(find.text('MS Pipe'), findsNothing);
      expect(find.text('Total Outward (MT)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(find.text('4.000'), findsWidgets);
      expect(find.text('Green: Net Inward | Red: Net Outward'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('Centralized MT Display Formatter & Net Qty Legend Tests', () {
    test(
        'formatDisplayMT and isNegativeDisplayMT handle positive, zero, and negative values',
        () {
      // Positive values
      expect(formatDisplayMT(12.3456), '12.346 MT');
      expect(formatDisplayMT(12.3456, unsigned: true), '12.346 MT');
      expect(formatDisplayMT(12.3456, unsigned: true, includeUnit: false),
          '12.346');
      expect(isNegativeDisplayMT(12.3456), isFalse);

      // Zero and near-zero negative values (must never produce -0.000)
      expect(formatDisplayMT(0.0), '0.000 MT');
      expect(formatDisplayMT(-0.0), '0.000 MT');
      expect(formatDisplayMT(-0.0002), '0.000 MT');
      expect(formatDisplayMT(-0.0002, unsigned: true), '0.000 MT');
      expect(isNegativeDisplayMT(0.0), isFalse);
      expect(isNegativeDisplayMT(-0.0002), isFalse);

      // Negative values (signed vs unsigned magnitude)
      expect(formatDisplayMT(-85.2), '-85.200 MT');
      expect(formatDisplayMT(-85.2, unsigned: true), '85.200 MT');
      expect(formatDisplayMT(-0.001, unsigned: true), '0.001 MT');
      expect(isNegativeDisplayMT(-85.2), isTrue);
      expect(isNegativeDisplayMT(-0.001), isTrue);
    });

    testWidgets(
        'StockReportsKpiBanner renders unsigned Period Out and handles zero and negative values cleanly',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StockReportsKpiBanner(
              totalStockMT: -4.250,
              inwardMT: 0.0,
              outwardMT: -32.750,
              criticalAlertsCount: 0,
            ),
          ),
        ),
      );

      // Total Stock stays signed when negative and uses red (#DC2626)
      final totalText = tester.widget<Text>(find.text('-4.250 MT'));
      expect(totalText.style?.color, const Color(0xFFDC2626));

      // Period In (zero) and Period Out (negative input -> unsigned abs()) have no + or -
      expect(find.text('0.000 MT'), findsOneWidget);
      expect(find.text('32.750 MT'), findsOneWidget);
      expect(find.text('-32.750 MT'), findsNothing);
      expect(find.text('+0.000 MT'), findsNothing);
    });

    testWidgets(
        'TodaySummaryTab Net Qty renders unsigned magnitudes with #16A34A / #DC2626 colors and legend across positive, zero, and negative rows',
        (tester) async {
      final entries = [
        // Positive net (+4.000 MT)
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '1" Pos',
          openingQty: 10.0,
          inQty: 6.0,
          outQty: 2.0,
          closingQty: 14.0,
        ),
        // Zero net (0.000 MT, with movement)
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '2" Zero',
          openingQty: 10.0,
          inQty: 3.0,
          outQty: 3.0,
          closingQty: 10.0,
        ),
        // Negative net (-12.500 MT -> Total Net = -8.500 MT)
        DailyMovementEntry(
          category: 'MS Angle',
          itemName: 'MS Angle',
          size: '25x3 Neg',
          openingQty: 20.0,
          inQty: 1.5,
          outQty: 14.0,
          closingQty: 7.5,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: entries,
              selectedTab: 'Detailed',
              selectedFlow: 'Net Qty',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Info button opens color coding sheet instead of static inline legend;
      // hideZeroRows filters 0.000 row cleanly with muted "(1 hidden)" hint
      expect(find.byKey(const Key('net_qty_color_legend')), findsNothing);
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      expect(find.text('2 items (1 hidden)'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Quantity Color Coding'), findsOneWidget);
      Navigator.of(tester.element(find.text('Quantity Color Coding'))).pop();
      await tester.pumpAndSettle();

      // Re-pump with hideZeroRows: false to inspect 0.000 row styling in #64748B grey
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: entries,
              selectedTab: 'Detailed',
              selectedFlow: 'Net Qty',
              hideZeroRows: false,
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Positive rows use #16A34A green; zero rows mute to #64748B grey
      // Unit ("MT") lives in Qty (MT) & KPI header rather than repeating per item row
      expect(find.text('Qty (MT)'), findsWidgets);
      for (final w in tester.widgetList<Text>(find.text('4.000'))) {
        expect(w.style?.color, const Color(0xFF16A34A));
      }
      expect(find.text('+4.000 MT'), findsNothing);
      final zeroRowText = tester.widget<Text>(find.text('0.000'));
      expect(zeroRowText.style?.color, const Color(0xFF64748B));

      // Negative category header and size row render bare '-' figure in #DC2626 red
      for (final w in tester.widgetList<Text>(find.text('-12.500'))) {
        expect(w.style?.color, const Color(0xFFDC2626));
      }
      expect(tester.widgetList<Text>(find.text('-12.500')).length, 2);
      final kpiTotalText = tester.widget<Text>(find.text('-8.500'));
      expect(kpiTotalText.style?.color, const Color(0xFFDC2626));
      expect(find.text('3 items'), findsOneWidget);
    });
  });

  group('Simplified Mobile (360px) & Desktop (1280px) Reports Layout Tests',
      () {
    testWidgets(
        'ReportsSubTabBar & ReportsExportToolbar keep all controls unclipped on 360px mobile and single-row on 1280px desktop',
        (tester) async {
      final searchCtrl = TextEditingController();

      // 1. Mobile 360px
      await tester.binding.setSurfaceSize(const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ReportsSubTabBar(
                    activeTabId: 'today',
                    onTabSelected: (_) {},
                  ),
                  const SizedBox(height: 8),
                  ReportsExportToolbar(
                    startDate: DateTime(2026, 9, 3),
                    endDate: DateTime(2026, 9, 3),
                    selectedDatePreset: 'Today',
                    locationFilter: 'ALL',
                    searchController: searchCtrl,
                    onSearch: (_) {},
                    onDateRangeTap: () {},
                    onLocationChanged: (_) {},
                    onRefresh: () {},
                    onExportPdf: () {},
                    showViewToggle: true,
                    isDetailedView: false,
                    onViewToggle: (_) {},
                    activeTabId: 'movement',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Single-row scrollable chip bar stays compact (<= 60px) and never stacks vertically;
      // Search + Filters button + visible date chip stay cleanly inside 360px
      final tabBarHeight = tester.getSize(find.byType(ReportsSubTabBar)).height;
      expect(tabBarHeight, lessThanOrEqualTo(60.0));
      expect(tester.getRect(find.text("Today's Summary")).right,
          lessThanOrEqualTo(360.0));
      expect(
          tester.getRect(find.text('Filters')).right, lessThanOrEqualTo(360.0));
      expect(tester.getRect(find.text('Today, 3 Sep 2026')).right,
          lessThanOrEqualTo(360.0));

      // Scrolling reveals trailing tab cleanly
      await tester.ensureVisible(find.text('Loading & Labour'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Loading & Labour')).right,
          lessThanOrEqualTo(360.0));
      expect(tester.takeException(), isNull);

      // 2. Desktop 1280px
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1360),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ReportsSubTabBar(
                        activeTabId: 'movement',
                        onTabSelected: (_) {},
                      ),
                      const SizedBox(height: 8),
                      ReportsExportToolbar(
                        startDate: DateTime(2026, 9, 3),
                        endDate: DateTime(2026, 9, 3),
                        selectedDatePreset: 'Today',
                        locationFilter: 'ALL',
                        searchController: searchCtrl,
                        onSearch: (_) {},
                        onDateRangeTap: () {},
                        onLocationChanged: (_) {},
                        onRefresh: () {},
                        onExportPdf: () {},
                        showViewToggle: true,
                        isDetailedView: true,
                        onViewToggle: (_) {},
                        activeTabId: 'movement',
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

      // On desktop, Search and Summary/Detailed sit on the same compact horizontal row
      final searchTop = tester.getRect(find.byType(TextField)).top;
      final detailedTop = tester.getRect(find.text('Detailed')).top;
      expect((searchTop - detailedTop).abs(), lessThan(24));
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'EnterpriseStockMovementTable keeps category headers unclipped on 360px mobile and shows split-view + bottom bar on 1280px desktop',
        (tester) async {
      final mockData = <String, Map<String, List<StockMovementEntry>>>{
        'MS Pipe': {
          'Pipe 1"': [
            StockMovementEntry(
              category: 'MS Pipe',
              item: 'Pipe 1"',
              sizes: [
                StockSizeMovement(
                  label: '1" (1.20mm)',
                  opening: 0.0,
                  inQty: 5.0,
                  outQty: 2.0,
                  closing: 3.0,
                ),
              ],
            ),
          ],
        },
      };

      // 1. Mobile 360px: header fits viewport; '-' shown for 0 opening; bottom bar intact
      await tester.binding.setSurfaceSize(const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnterpriseStockMovementTable(
              groupedReport: mockData,
              isDetailed: true,
              expandedCategories: const {'MS Pipe'},
              onCategoryToggle: (_) {},
              onExportPdf: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('1 active / 1 sizes'), findsOneWidget);
      expect(
          tester.getRect(find.text('MS PIPE')).right, lessThanOrEqualTo(360));
      expect(tester.getRect(find.text('1 active / 1 sizes')).right,
          lessThanOrEqualTo(360));
      expect(find.text('#'), findsOneWidget);
      expect(find.text('SIZE & SECTION'), findsOneWidget);
      expect(find.text('OPENING'), findsOneWidget);
      expect(find.text('CLOSING (MT)'), findsWidgets);
      expect(find.text('-'), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. Desktop 1280px: full-width split view + bottom bar side-by-side
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnterpriseStockMovementTable(
              groupedReport: mockData,
              isDetailed: true,
              expandedCategories: const {'MS Pipe'},
              onCategoryToggle: (_) {},
              onExportPdf: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CATEGORIES'), findsOneWidget);
      expect(find.text('MS PIPE'), findsWidgets);
      expect(find.text('SIZE & SECTION'), findsOneWidget);
      expect(find.text('CLOSING (MT)'), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          matching: find.text('1 SKU · 1 category'),
        ),
        findsOneWidget,
      );
      expect(find.text('Export PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'ReportsDashboardScreen omits redundant KPI banner on standard stock tabs across mobile and desktop',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Stock & Inventory Reports'), findsOneWidget);
      expect(find.text("Today's Summary"), findsOneWidget);
      expect(find.text('Stock Movement'), findsOneWidget);
      expect(find.text('Stock Ledger'), findsOneWidget);
      expect(find.text('Total Stock: '), findsNothing);
      expect(find.text('Period In: '), findsNothing);
      expect(find.text('Period Out: '), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    test(
        'DataRepository.fetchStockMovement falls back cleanly to cached transactions when Supabase is unavailable',
        () async {
      final previous = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = previous;
      });

      final now = DateTime.now();
      DataRepository.allTransactionsNotifier.value = [
        StockTransaction(
          txnId: 'TXN-YARD-1',
          dateTime: now,
          itemName: 'MS Pipe',
          size: '1"',
          type: 'IN',
          qtyMT: 2.5,
          location: 'YARD',
          category: 'MS Pipe',
        ),
        StockTransaction(
          txnId: 'TXN-FAC-1',
          dateTime: now,
          itemName: 'MS Pipe',
          size: '1"',
          type: 'OUT',
          qtyMT: 1.0,
          location: 'FACTORY',
          category: 'MS Pipe',
        ),
        StockTransaction(
          txnId: 'TXN-REV-1',
          dateTime: now,
          itemName: 'MS Pipe',
          size: '1"',
          type: 'IN',
          qtyMT: 5.0,
          location: 'YARD',
          isReversed: true,
          category: 'MS Pipe',
        ),
        StockTransaction(
          txnId: 'IN_V_OLD',
          dateTime: now,
          itemName: 'MS Pipe',
          size: '1"',
          type: 'IN',
          qtyMT: 3.0,
          location: 'YARD',
          category: 'MS Pipe',
        ),
      ];

      final yardOnly = await DataRepository.fetchStockMovement(
        startDate: now,
        endDate: now,
        location: 'YARD',
      );
      expect(yardOnly.map((e) => e.txnId).toList(), ['TXN-YARD-1']);
    });

    testWidgets(
        'ReportsDashboardScreen Retry re-runs active tab fetch cleanly without false load error',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value = [];
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load report data. Please try again.'),
          findsNothing);
      expect(find.text('No stock movement for this period'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load report data. Please try again.'),
          findsNothing);
      expect(find.text('No stock movement for this period'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Low Stock'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Low Stock'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load report data. Please try again.'),
          findsNothing);
      expect(find.text('All items well stocked — no alerts in this period'),
          findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load report data. Please try again.'),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Summary & Detailed views render multi-column desktop grid (>=960px) and expandable General subtitle + Stock Movement Summary cards cleanly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dailyMovements = [
        DailyMovementEntry(
          category: 'MS Pipe',
          itemName: 'MS Pipe',
          size: '15 NB',
          openingQty: 0.0,
          inQty: 155.987,
          outQty: 0.0,
          closingQty: 155.987,
        ),
        DailyMovementEntry(
          category: 'MS Angle',
          itemName: 'MS Angle',
          size: '25x3',
          openingQty: 0.0,
          inQty: 42.310,
          outQty: 0.0,
          closingQty: 42.310,
        ),
        DailyMovementEntry(
          category: 'MS Channel',
          itemName: 'MS Channel',
          size: '75x40',
          openingQty: 0.0,
          inQty: 18.500,
          outQty: 0.0,
          closingQty: 18.500,
        ),
      ];

      // 1. Today's Summary — Summary desktop grid renders cards side-by-side
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: dailyMovements,
              selectedTab: 'Summary',
              selectedFlow: 'Inward',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MS Pipe'), findsOneWidget);
      expect(find.text('MS Angle'), findsOneWidget);
      expect(find.text('MS Channel'), findsOneWidget);
      expect(find.text('155.987'), findsWidgets);
      expect(
        tester.getTopLeft(find.text('MS Angle')).dy,
        equals(tester.getTopLeft(find.text('MS Pipe')).dy),
      );

      // 2. Today's Summary — Detailed desktop renders uppercase header + General subtitle + expand chevron
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodaySummaryTab(
              isLoading: false,
              filteredDailyMovement: dailyMovements,
              selectedTab: 'Detailed',
              selectedFlow: 'Inward',
              emptyState: const Text('Empty'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('General'), findsNWidgets(3));
      expect(find.text('155.987'), findsWidgets);
      expect(find.text('15 NB'), findsOneWidget);

      // Smooth collapse on tapping MS PIPE header
      await tester.tap(find.text('MS PIPE'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 3. EnterpriseStockMovementTable — Summary mode renders category cards across desktop
      final movementData = <String, Map<String, List<StockMovementEntry>>>{
        'MS Pipe': {
          'Pipe': [
            StockMovementEntry(
              category: 'MS Pipe',
              item: 'Pipe',
              sizes: [
                StockSizeMovement(
                  label: '1"',
                  opening: 10.0,
                  inQty: 5.0,
                  outQty: 2.0,
                  closing: 13.0,
                ),
              ],
            ),
          ],
        },
        'MS Angle': {
          'Angle': [
            StockMovementEntry(
              category: 'MS Angle',
              item: 'Angle',
              sizes: [
                StockSizeMovement(
                  label: '25x3',
                  opening: 20.0,
                  inQty: 1.0,
                  outQty: 3.0,
                  closing: 18.0,
                ),
              ],
            ),
          ],
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnterpriseStockMovementTable(
              groupedReport: movementData,
              isDetailed: false,
              expandedCategories: const {'MS Pipe', 'MS Angle'},
              onCategoryToggle: (_) {},
              onExportPdf: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MS Pipe'), findsOneWidget);
      expect(find.text('MS Angle'), findsOneWidget);
      expect(find.text('13.000'), findsWidgets);
      expect(find.text('18.000'), findsWidgets);
      expect(find.text('CATEGORIES'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'EdgeFadeChips renders ShaderMask when enabled and passes child cleanly when disabled, plus staged Reset/Apply in Report Filters',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EdgeFadeChips(
              enabled: true,
              child: Text('Chip Strip'),
            ),
          ),
        ),
      );
      expect(find.byType(ShaderMask), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EdgeFadeChips(
              enabled: false,
              child: Text('Chip Strip'),
            ),
          ),
        ),
      );
      expect(find.byType(ShaderMask), findsNothing);

      String appliedLocation = 'YARD';
      String appliedPreset = 'Yesterday';
      bool appliedDetailed = true;
      bool appliedHideZero = false;
      final searchCtrl = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportsExportToolbar(
              startDate: DateTime(2026, 9, 2),
              endDate: DateTime(2026, 9, 2),
              selectedDatePreset: appliedPreset,
              locationFilter: appliedLocation,
              searchController: searchCtrl,
              onSearch: (_) {},
              onDateRangeTap: () {},
              onLocationChanged: (_) {},
              onRefresh: () {},
              onExportPdf: () {},
              showViewToggle: true,
              isDetailedView: appliedDetailed,
              hideZeroRows: appliedHideZero,
              activeTabId: 'today',
              onApplyFilters: ({
                required String location,
                required String datePreset,
                DateTimeRange? customRange,
                bool? isDetailed,
                bool? hideZeroRows,
              }) {
                appliedLocation = location;
                appliedPreset = datePreset;
                if (isDetailed != null) appliedDetailed = isDetailed;
                if (hideZeroRows != null) appliedHideZero = hideZeroRows;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Location != ALL, Preset != Today, Detailed == true, hideZeroRows == false => 4 active
      expect(find.text('Filters •4'), findsOneWidget);
      await tester.tap(find.text('Filters •4'));
      await tester.pumpAndSettle();

      // Tap Reset then Apply -> restores defaults cleanly
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(appliedLocation, 'YARD');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(appliedLocation, 'ALL');
      expect(appliedPreset, 'Today');
      expect(appliedDetailed, isFalse);
      expect(appliedHideZero, isTrue);
    });
  });

  group('Stage B Mobile Responsive Reports Layout (<960px) Tests', () {
    setUp(() {
      StockLedgerScreen.debugFetchCount = 0;
      ReportsController.debugLoadingPdfExportCount = 0;
    });

    List<StockTransaction> buildSampleTransactions({
      required int categoryCount,
      int skusPerCategory = 1,
      bool includeToday = true,
    }) {
      final now = DateTime.now();
      final list = <StockTransaction>[];
      int counter = 1;
      for (int c = 0; c < categoryCount; c++) {
        final String cat = 'Test Cat ${c.toString().padLeft(2, '0')}';
        for (int s = 0; s < skusPerCategory; s++) {
          final String sku = 'SKU-${counter.toString().padLeft(3, '0')}';
          list.add(
            StockTransaction(
              txnId: 'TXN-B-$counter',
              dateTime:
                  includeToday ? now : now.subtract(const Duration(days: 45)),
              itemName: cat,
              size: sku,
              type: counter.isEven ? 'OUT' : 'IN',
              qtyMT: 2.5 + (s * 0.1),
              location: counter.isEven ? 'FACTORY' : 'YARD',
              category: cat,
            ),
          );
          counter++;
        }
      }
      return list;
    }

    testWidgets(
        'Default 800x600 shows single full KPI bar keys at offset 0 and hides non-applicable chips per tab',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildSampleTransactions(categoryCount: 3, skusPerCategory: 2);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      // Today's Summary: key present at offset 0 on full KPI card only, overlay hidden
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      final AnimatedOpacity overlayOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byKey(const Key('mobile_compact_kpi_strip')),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(overlayOpacity.opacity, 0.0);

      // Single PopupMenuButton export control in SliverAppBar (PDF + CSV)
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);

      // Switch to Low Stock -> date chip hidden, low_stock_total_qty_bottom_bar present
      await tester.ensureVisible(find.text('Low Stock'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Low Stock'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('low_stock_total_qty_bottom_bar')),
          findsOneWidget);
      expect(find.byIcon(Icons.calendar_today_rounded), findsNothing);

      // Switch to Stock Ledger -> view mode chip hidden, stock_ledger_total_qty_bottom_bar present
      await tester.ensureVisible(find.text('Stock Ledger'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stock Ledger'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stock_ledger_total_qty_bottom_bar')),
          findsOneWidget);
      expect(find.text('Summary'), findsNothing);
      expect(find.text('Detailed'), findsNothing);

      // Switch to Stock Movement & Loading & Labour -> keys at offset 0
      await tester.ensureVisible(find.text('Stock Movement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stock Movement'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          findsOneWidget);

      await tester.ensureVisible(find.text('Loading & Labour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Loading & Labour'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('loading_labour_total_qty_bottom_bar')),
          findsOneWidget);
    });

    testWidgets(
        'Mobile compact KPI strip stays hidden at offset 0, appears after scrolling past KPI card without shifting rows, and never overlaps pinned search bar',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildSampleTransactions(categoryCount: 12, skusPerCategory: 1);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      AnimatedOpacity getStripOpacity() => tester.widget<AnimatedOpacity>(
            find.ancestor(
              of: find.byKey(const Key('mobile_compact_kpi_strip')),
              matching: find.byType(AnimatedOpacity),
            ),
          );

      // Hidden at offset 0
      expect(getStripOpacity().opacity, 0.0);

      final ScrollableState scrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final ScrollController scrollCtrl = scrollable.widget.controller!;
      expect(scrollCtrl.offset, 0.0);
      expect(scrollCtrl.position.maxScrollExtent, greaterThan(200.0));

      // Scroll past the full KPI card cleanly while recording offset & row delta
      final double beforeOffset = scrollCtrl.offset;
      final double firstCatBeforeY =
          tester.getTopLeft(find.text('TEST CAT 00')).dy;

      const double scrollDelta = 420.0;
      scrollCtrl.jumpTo(beforeOffset + scrollDelta);
      await tester.pumpAndSettle();

      expect(getStripOpacity().opacity, 1.0);
      expect(scrollCtrl.offset, closeTo(beforeOffset + scrollDelta, 0.01));

      // If TEST CAT 00 is still built or scrolled up, check its exact delta matches
      // without any layout shift from toggling the non-sliver overlay strip.
      if (find.text('TEST CAT 00').evaluate().isNotEmpty) {
        final double firstCatAfterY =
            tester.getTopLeft(find.text('TEST CAT 00')).dy;
        expect(firstCatBeforeY - firstCatAfterY, closeTo(scrollDelta, 0.5));
      }

      // Assert pinned Filters header sits cleanly above compact strip (no overlap)
      final Rect filtersRect = tester.getRect(
        find.ancestor(
          of: find.byIcon(Icons.tune_rounded),
          matching: find.byType(OutlinedButton),
        ),
      );
      final Rect stripRect =
          tester.getRect(find.byKey(const Key('mobile_compact_kpi_strip')));
      expect(filtersRect.top, greaterThanOrEqualTo(0.0));
      expect(stripRect.top, greaterThanOrEqualTo(filtersRect.bottom - 1.0));

      // Scroll back to 0 -> overlay hides cleanly
      scrollCtrl.jumpTo(0.0);
      await tester.pumpAndSettle();
      expect(getStripOpacity().opacity, 0.0);
    });

    testWidgets(
        '119 SKUs in Detailed mode uses lazy SliverList.builder and builds far fewer than 119 row widgets',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildSampleTransactions(categoryCount: 4, skusPerCategory: 30)
              .take(119)
              .toList();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SliverList), findsWidgets);
      expect(find.text('119 items'), findsOneWidget);

      final int builtSkuRows = find
          .byWidgetPredicate(
            (w) => w is Text && (w.data ?? '').startsWith('SKU-'),
          )
          .evaluate()
          .length;
      expect(builtSkuRows, greaterThan(0));
      expect(builtSkuRows, lessThan(45));
    });

    testWidgets(
        'StockLedgerScreen embedded header scrolls away at 390x844 and filter/refresh triggers 1 RPC fetch',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildSampleTransactions(categoryCount: 12, skusPerCategory: 1);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      StockLedgerScreen.debugFetchCount = 0;

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'ledger'),
        ),
      );
      await tester.pumpAndSettle();

      // Single initial fetch
      expect(StockLedgerScreen.debugFetchCount, 1);
      expect(find.byKey(const Key('stock_ledger_total_qty_bottom_bar')),
          findsOneWidget);

      final ScrollableState scrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scrollable.position.maxScrollExtent, greaterThan(0.0));

      // Drag upward so floating SliverAppBar scrolls away cleanly
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, greaterThan(0.0));

      // Scroll back to top and change location filter via Filters sheet -> +1 fetch only
      scrollable.position.jumpTo(0.0);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(StockLedgerScreen.debugFetchCount, 2);

      // Search query filters locally with zero extra RPC fetch
      await tester.enterText(find.byType(TextField).first, 'Test');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(StockLedgerScreen.debugFetchCount, 2);

      // Manual refresh triggers +1 fetch only
      await tester.tap(find.byTooltip('Refresh Reports'));
      await tester.pumpAndSettle();
      expect(StockLedgerScreen.debugFetchCount, 3);
    });

    testWidgets(
        'Mobile viewports 360x640 (1.3x text scale), 412x915, 768 (<=720 centered), and 959 <-> 960 preserve filters without overflow',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildSampleTransactions(categoryCount: 4, skusPerCategory: 2);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 1. 360x640 with 1.3x text scaling
      await tester.binding.setSurfaceSize(const Size(360, 640));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: const ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. 412x915
      await tester.binding.setSurfaceSize(const Size(412, 915));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 3. 768 tablet centers content within maxWidth 720
      await tester.binding.setSurfaceSize(const Size(768, 1024));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      final double kpiWidth = tester
          .getSize(find.byKey(const Key('today_total_qty_bottom_bar')))
          .width;
      expect(kpiWidth, lessThanOrEqualTo(720.0));
      expect(tester.takeException(), isNull);

      // 4. 959 -> apply Yard filter -> resize to 960 -> filter state preserved
      await tester.binding.setSurfaceSize(const Size(959, 800));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);

      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Yard'), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(960, 800));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsNothing);
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      // Existing layout >= 960 shows YARD/Yard in active filter chip
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              ((w.data ?? '').contains('Yard') ||
                  (w.data ?? '').contains('YARD')),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(const Size(959, 800));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(find.text('Yard'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Stage C Desktop Responsive Reports Layout (>=960px) Tests', () {
    setUp(() {
      StockLedgerScreen.debugFetchCount = 0;
      ReportsController.debugLoadingPdfExportCount = 0;
    });

    List<StockTransaction> buildDesktopTransactions({
      required int categoryCount,
      int skusPerCategory = 2,
    }) {
      final now = DateTime.now();
      final list = <StockTransaction>[];
      int counter = 1;
      for (int c = 0; c < categoryCount; c++) {
        final String cat = 'Desktop Cat ${c.toString().padLeft(2, '0')}';
        for (int s = 0; s < skusPerCategory; s++) {
          final String sku = 'DSKU-${counter.toString().padLeft(3, '0')}';
          list.add(
            StockTransaction(
              txnId: 'TXN-C-$counter',
              dateTime: now,
              itemName: cat,
              size: sku,
              type: counter.isEven ? 'OUT' : 'IN',
              qtyMT: 4.0 + (s * 0.25),
              location: counter.isEven ? 'FACTORY' : 'YARD',
              category: cat,
              handMT: counter.isEven ? 0.0 : 2.0,
              craneMT: counter.isEven ? 4.0 : 0.0,
            ),
          );
          counter++;
        }
      }
      return list;
    }

    testWidgets(
        'Desktop 1280x720 and 1920x1080 keep sidebar + KPI row pinned while only the table scrolls',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildDesktopTransactions(categoryCount: 20, skusPerCategory: 2);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in const [Size(1280, 720), Size(1920, 1080)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          const MaterialApp(
            home: ReportsDashboardScreen(initialTabId: 'today'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DesktopReportsLayout), findsOneWidget);
        expect(find.byType(MobileReportsLayout), findsNothing);
        expect(find.byKey(const Key('today_total_qty_bottom_bar')),
            findsOneWidget);
        expect(find.text('Export PDF'), findsOneWidget);
        expect(find.text('Export CSV'), findsOneWidget);
        expect(find.byType(Scrollbar), findsOneWidget);

        // Verify pinned KPI card height is 72..88dp
        final Size kpiSize =
            tester.getSize(find.byKey(const Key('today_total_qty_bottom_bar')));
        expect(kpiSize.height, inInclusiveRange(72.0, 88.0));

        // Record pinned sidebar & KPI positions before table scroll
        final Rect sidebarResetBefore =
            tester.getRect(find.text('Reset filters'));
        final Rect kpiBefore =
            tester.getRect(find.byKey(const Key('today_total_qty_bottom_bar')));

        final Finder tableFinder =
            find.byKey(const PageStorageKey('desktop_table_today'));
        expect(tableFinder, findsOneWidget);
        await tester.drag(tableFinder, const Offset(0, -320));
        await tester.pumpAndSettle();

        final ScrollableState tableScrollable = tester.state<ScrollableState>(
          find.descendant(
            of: tableFinder,
            matching: find.byType(Scrollable),
          ),
        );
        expect(tableScrollable.position.pixels, greaterThan(0.0));

        // Sidebar and KPI row stay fixed while table scrolled
        expect(tester.getRect(find.text('Reset filters')), sidebarResetBefore);
        expect(
          tester.getRect(find.byKey(const Key('today_total_qty_bottom_bar'))),
          kpiBefore,
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
        'Desktop keyboard shortcuts (Ctrl+F and /) focus search and inline filters apply live with Reset filters',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildDesktopTransactions(categoryCount: 4, skusPerCategory: 2);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      final TextField searchField =
          tester.widget<TextField>(find.byType(TextField).first);
      final FocusNode searchFocus = searchField.focusNode!;
      expect(searchFocus.hasFocus, isFalse);

      // Ctrl+F focuses search
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(searchFocus.hasFocus, isTrue);

      // Unfocus then '/' fallback focuses search
      searchFocus.unfocus();
      await tester.pumpAndSettle();
      expect(searchFocus.hasFocus, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(searchFocus.hasFocus, isTrue);

      // Live filter chip in sidebar updates top summary immediately; Reset restores
      await tester.tap(find.text('Yard'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').contains('· Yard ·'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Reset filters'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text && (w.data ?? '').contains('All Locations · Summary'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Desktop 960x800 and 1280x720 (1.3x text scale) switch cleanly across all 6 tabs with zero overflow',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildDesktopTransactions(categoryCount: 4, skusPerCategory: 2);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
      });

      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 960x800 exact minimum desktop breakpoint across tabs
      await tester.binding.setSurfaceSize(const Size(960, 800));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: const ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final tabCheck in const [
        (
          label: 'Stock Movement',
          key: Key('stock_movement_total_qty_bottom_bar')
        ),
        (label: 'Stock Ledger', key: Key('stock_ledger_total_qty_bottom_bar')),
        (label: 'Low Stock', key: Key('low_stock_total_qty_bottom_bar')),
        (label: 'Non-Moving', key: Key('non_moving_total_qty_bottom_bar')),
        (
          label: 'Loading & Labour',
          key: Key('loading_labour_total_qty_bottom_bar')
        ),
      ]) {
        await tester.tap(find.text(tabCheck.label));
        await tester.pumpAndSettle();
        expect(find.byKey(tabCheck.key), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      // 1280x720 at 1.3x text scale
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Stage C Hardening Pass Verification Tests', () {
    setUp(() {
      StockLedgerScreen.debugFetchCount = 0;
      ReportsController.debugLoadingPdfExportCount = 0;
    });

    List<StockTransaction> buildHardeningTransactions() {
      final now = DateTime.now();
      return [
        StockTransaction(
          txnId: 'TXN-H-1',
          dateTime: now,
          itemName: 'Desktop Cat 00',
          size: 'DSKU-001',
          type: 'IN',
          qtyMT: 6.500,
          location: 'YARD',
          category: 'Desktop Cat 00',
          handMT: 3.000,
          craneMT: 3.500,
        ),
        StockTransaction(
          txnId: 'TXN-H-2',
          dateTime: now,
          itemName: 'Desktop Cat 01',
          size: 'DSKU-002',
          type: 'OUT',
          qtyMT: 2.250,
          location: 'FACTORY',
          category: 'Desktop Cat 01',
          handMT: 0.0,
          craneMT: 2.250,
        ),
        StockTransaction(
          txnId: 'TXN-H-3',
          dateTime: now.subtract(const Duration(days: 45)),
          itemName: 'Desktop Cat 02',
          size: 'DSKU-003',
          type: 'IN',
          qtyMT: 4.125,
          location: 'YARD',
          category: 'Desktop Cat 02',
          handMT: 1.125,
          craneMT: 3.000,
        ),
      ];
    }

    List<ItemVariant> buildHardeningInventory() {
      return [
        ItemVariant(
          itemName: 'Desktop Cat 00',
          category: 'Desktop Cat 00',
          size: 'DSKU-001',
          currentStockMT: 0.000,
          minStock: 2.000,
          location: 'YARD',
        ),
        ItemVariant(
          itemName: 'Desktop Cat 01',
          category: 'Desktop Cat 01',
          size: 'DSKU-002',
          currentStockMT: 0.850,
          minStock: 2.500,
          location: 'FACTORY',
        ),
      ];
    }

    String extractSingleKeyedText(WidgetTester tester, Key key) {
      final Finder texts = find.descendant(
        of: find.byKey(key),
        matching: find.byType(Text),
      );
      return texts
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .join(' | ');
    }

    testWidgets(
        'Numbers parity between MobileReportsLayout (800x600) and DesktopReportsLayout (1280x720) for fixed dataset across all 6 tabs',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      final prevInv =
          List<ItemVariant>.from(DataRepository.inventoryListNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildHardeningTransactions();
      DataRepository.inventoryListNotifier.value = buildHardeningInventory();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        DataRepository.inventoryListNotifier.value = prevInv;
        tester.binding.setSurfaceSize(null);
      });

      const tabs = [
        (
          id: 'today',
          label: "Today's Summary",
          key: Key('today_total_qty_bottom_bar')
        ),
        (
          id: 'movement',
          label: 'Stock Movement',
          key: Key('stock_movement_total_qty_bottom_bar')
        ),
        (
          id: 'ledger',
          label: 'Stock Ledger',
          key: Key('stock_ledger_total_qty_bottom_bar')
        ),
        (
          id: 'low',
          label: 'Low Stock',
          key: Key('low_stock_total_qty_bottom_bar')
        ),
        (
          id: 'nonmoving',
          label: 'Non-Moving',
          key: Key('non_moving_total_qty_bottom_bar')
        ),
        (
          id: 'loading',
          label: 'Loading & Labour',
          key: Key('loading_labour_total_qty_bottom_bar')
        ),
      ];

      // Collect mobile (800x600) KPI values & verify single Scaffold
      final Map<String, String> mobileTotals = {};
      await tester.binding.setSurfaceSize(const Size(800, 600));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(
            key: ValueKey('parity_mobile'),
            initialTabId: 'today',
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final t in tabs) {
        if (t.id != 'today') {
          await tester.ensureVisible(find.text(t.label));
          await tester.pumpAndSettle();
          await tester.tap(find.text(t.label));
          await tester.pumpAndSettle();
        }
        expect(find.byType(MobileReportsLayout), findsOneWidget);
        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byKey(t.key), findsOneWidget);
        mobileTotals[t.id] = extractSingleKeyedText(tester, t.key);
      }

      // Compare against desktop (1280x720) KPI values & verify single Scaffold
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(
            key: ValueKey('parity_desktop'),
            initialTabId: 'today',
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final t in tabs) {
        if (t.id != 'today') {
          await tester.tap(find.text(t.label));
          await tester.pumpAndSettle();
        }
        expect(find.byType(DesktopReportsLayout), findsOneWidget);
        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byKey(t.key), findsOneWidget);

        final String desktopCardText = extractSingleKeyedText(tester, t.key);
        final String mobileCardText = mobileTotals[t.id]!;
        if (t.id == 'today') {
          // 6.500 - 2.250 = 4.250 across 2 items (1 hidden)
          expect(mobileCardText, contains('4.250'));
          expect(desktopCardText, contains('4.250'));
          expect(mobileCardText, contains('2 items'));
          expect(find.text('2'), findsWidgets);
        } else if (t.id == 'movement') {
          expect(mobileCardText, contains('8.375'));
          expect(desktopCardText, contains('8.375'));
        } else if (t.id == 'low') {
          // Offline DataRepository fallback leaves inventory empty across both layouts
          expect(mobileCardText, contains('0.000'));
          expect(desktopCardText, contains('0.000'));
          expect(mobileCardText, contains('0 items'));
          expect(find.text('0'), findsWidgets);
        } else if (t.id == 'nonmoving') {
          expect(mobileCardText, contains('0.000'));
          expect(desktopCardText, contains('0.000'));
          expect(mobileCardText, contains('0 items'));
          expect(find.text('0'), findsWidgets);
        } else if (t.id == 'loading') {
          // Hand: 3.000 * 200 = 600, Crane: 5.750 * 100 = 575 -> ₹1,175
          expect(mobileCardText, contains('₹1,175'));
          expect(desktopCardText, contains('₹1,175'));
        } else if (t.id == 'ledger') {
          expect(mobileCardText, contains('8.375'));
          expect(desktopCardText, contains('8.375'));
        }
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Every active *_total_qty_bottom_bar key renders once at 360x640 mobile and Ledger desktop fits 960px without horizontal scroll at 1.0x',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      final prevInv =
          List<ItemVariant>.from(DataRepository.inventoryListNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildHardeningTransactions();
      DataRepository.inventoryListNotifier.value = buildHardeningInventory();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        DataRepository.inventoryListNotifier.value = prevInv;
        tester.binding.setSurfaceSize(null);
      });

      const tabs = [
        (label: "Today's Summary", key: Key('today_total_qty_bottom_bar')),
        (
          label: 'Stock Movement',
          key: Key('stock_movement_total_qty_bottom_bar')
        ),
        (label: 'Stock Ledger', key: Key('stock_ledger_total_qty_bottom_bar')),
        (label: 'Low Stock', key: Key('low_stock_total_qty_bottom_bar')),
        (label: 'Non-Moving', key: Key('non_moving_total_qty_bottom_bar')),
        (
          label: 'Loading & Labour',
          key: Key('loading_labour_total_qty_bottom_bar')
        ),
      ];

      await tester.binding.setSurfaceSize(const Size(360, 640));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      for (int i = 0; i < tabs.length; i++) {
        final t = tabs[i];
        if (i > 0) {
          await tester.ensureVisible(find.text(t.label));
          await tester.pumpAndSettle();
          await tester.tap(find.text(t.label));
          await tester.pumpAndSettle();
        }
        expect(find.byType(MobileReportsLayout), findsOneWidget);
        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byKey(t.key), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      // Ledger at 960px wide (1.0x text scale): compact mode fits without horizontal scroll
      await tester.binding.setSurfaceSize(const Size(960, 800));
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.0)),
          child: MaterialApp(
            home: ReportsDashboardScreen(initialTabId: 'ledger'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      expect(find.byKey(const Key('stock_ledger_total_qty_bottom_bar')),
          findsOneWidget);
      final horizontalLedgerScrolls = find.descendant(
        of: find.byType(StockLedgerScreen),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      );
      expect(horizontalLedgerScrolls, findsNothing);
      expect(tester.takeException(), isNull);

      // Standalone StockLedgerScreen at 1280px stays intact
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: StockLedgerScreen(isLoading: false, isDesktop: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Scaffold), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Desktop row hover highlight (MouseRegion), Scrollbar thumbVisibility, and non-applicable filters hidden per tab',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildHardeningTransactions();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'today'),
        ),
      );
      await tester.pumpAndSettle();

      // Scrollbar thumbVisibility is true on desktop table
      final Scrollbar scrollbar = tester.widget<Scrollbar>(
        find.byType(Scrollbar).last,
      );
      expect(scrollbar.thumbVisibility, isTrue);

      // Hover highlight on MouseRegion desktop row
      final Finder rowText = find.descendant(
        of: find.byKey(const PageStorageKey('desktop_table_today')),
        matching: find.text('DESKTOP CAT 00'),
      );
      expect(rowText, findsOneWidget);
      final Finder rowMaterialFinder = find.ancestor(
        of: rowText,
        matching: find.byType(Material),
      );
      // Detailed mode starts expanded so row resting color is #FAFAFC
      expect(tester.widget<Material>(rowMaterialFinder.first).color,
          const Color(0xFFFAFAFC));

      final TestGesture mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(rowText));
      await tester.pump();
      expect(tester.widget<Material>(rowMaterialFinder.first).color,
          ReportStyles.trackBg);
      await mouse.moveTo(const Offset(1, 1));
      await tester.pump();
      expect(tester.widget<Material>(rowMaterialFinder.first).color,
          const Color(0xFFFAFAFC));
      await mouse.removePointer();

      // Non-applicable filters hidden per tab on desktop
      expect(find.text('Date Range'), findsOneWidget);
      expect(find.text('View Mode'), findsOneWidget);

      await tester.tap(find.text('Low Stock'));
      await tester.pumpAndSettle();
      expect(find.text('Date Range'), findsNothing);
      expect(find.text('View Mode'), findsOneWidget);

      await tester.tap(find.text('Stock Ledger'));
      await tester.pumpAndSettle();
      expect(find.text('Date Range'), findsOneWidget);
      expect(find.text('View Mode'), findsNothing);

      await tester.tap(find.text('Non-Moving'));
      await tester.pumpAndSettle();
      expect(find.text('View Mode'), findsNothing);
    });

    testWidgets(
        'Slash shortcut ignored inside focused TextField, focuses search outside, and Ledger desktop triggers 1 RPC fetch per filter change and 0 on totals sync',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildHardeningTransactions();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      final FocusNode externalNode = FocusNode();
      addTearDown(externalNode.dispose);

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              Material(
                child: TextField(
                  key: const Key('other_focused_field'),
                  focusNode: externalNode,
                ),
              ),
              const Expanded(
                child: ReportsDashboardScreen(initialTabId: 'today'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Finder searchField = find.descendant(
        of: find.byType(DesktopReportsLayout),
        matching: find.byType(TextField),
      );
      expect(searchField, findsOneWidget);
      final FocusNode searchFocus =
          tester.widget<TextField>(searchField).focusNode!;

      // Focus another TextField, press '/' -> focus stays in that field (does not hijack to search)
      await tester.tap(find.byKey(const Key('other_focused_field')));
      await tester.pump();
      expect(externalNode.hasFocus, isTrue);
      expect(searchFocus.hasFocus, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pump();
      expect(externalNode.hasFocus, isTrue);
      expect(searchFocus.hasFocus, isFalse);

      // Focus inside DesktopReportsLayout (then unfocus EditableText), press '/' -> search field gains focus
      await tester.tap(searchField);
      await tester.pump();
      expect(searchFocus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pump();
      expect(searchFocus.hasFocus, isTrue);

      searchFocus.unfocus();
      await tester.pump();
      expect(searchFocus.hasFocus, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pump();
      expect(searchFocus.hasFocus, isTrue);

      // Ledger RPC fetch count verification on desktop
      StockLedgerScreen.debugFetchCount = 0;
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'ledger'),
        ),
      );
      await tester.pumpAndSettle();
      // Initial fetch = 1; updateLedgerTotals / onTotalsChanged triggers 0 refetches
      expect(StockLedgerScreen.debugFetchCount, 1);

      // Location change -> exactly 1 more RPC fetch
      await tester.tap(find.text('Yard'));
      await tester.pumpAndSettle();
      expect(StockLedgerScreen.debugFetchCount, 2);

      // Search input -> client-side filtering only (0 extra RPC fetches)
      final Finder ledgerSearch = find.descendant(
        of: find.byType(DesktopReportsLayout),
        matching: find.byType(TextField),
      );
      await tester.enterText(ledgerSearch, 'Cat');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(StockLedgerScreen.debugFetchCount, 2);
    });

    testWidgets(
        'Resize 959 -> 960 -> 959 round trip preserves active tab, filters, search text, and expanded categories',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildHardeningTransactions();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(959, 800));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'low'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);

      // Change active tab to Today's Summary
      await tester.ensureVisible(find.text("Today's Summary"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Today's Summary"));
      await tester.pumpAndSettle();

      // Enter search text
      final Finder mobileSearch = find.descendant(
        of: find.byType(MobileReportsLayout),
        matching: find.byType(TextField),
      );
      await tester.enterText(mobileSearch, '00');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // Apply location filter 'Yard' and switch to Summary so categories start collapsed
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yard').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Summary').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      // Expand 'Desktop Cat 00' category in Summary mode on Today's Summary
      final Finder summaryCat = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').toLowerCase() == 'desktop cat 00',
      );
      await tester.ensureVisible(summaryCat);
      await tester.pumpAndSettle();
      await tester.tap(summaryCat);
      await tester.pumpAndSettle();
      expect(find.textContaining('DSKU-001'), findsOneWidget);

      // 959 -> 960 (mobile -> desktop)
      await tester.binding.setSurfaceSize(const Size(960, 800));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      final Finder desktopSearch = find.descendant(
        of: find.byType(DesktopReportsLayout),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(desktopSearch).controller?.text, '00');
      expect(find.textContaining('Yard'), findsWidgets);
      expect(find.textContaining('DSKU-001'), findsWidgets);

      // 960 -> 959 (desktop -> mobile)
      await tester.binding.setSurfaceSize(const Size(959, 800));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(tester.widget<TextField>(mobileSearch).controller?.text, '00');
      expect(find.textContaining('Yard'), findsWidgets);
      expect(find.textContaining('DSKU-001'), findsWidgets);
    });
  });

  group('Desktop-Only Stock Movement & Non-Moving Alignment Tests (>=960px)',
      () {
    setUp(() {
      StockLedgerScreen.debugFetchCount = 0;
      ReportsController.debugLoadingPdfExportCount = 0;
    });

    List<StockTransaction> buildMovementAlignmentTransactions() {
      final now = DateTime.now();
      return [
        StockTransaction(
          txnId: 'TXN-M-1',
          dateTime: now,
          itemName: 'Cat Pos',
          size: 'SKU-M-001',
          type: 'IN',
          qtyMT: 5.000,
          location: 'YARD',
          category: 'Cat Pos',
        ),
        StockTransaction(
          txnId: 'TXN-M-2',
          dateTime: now,
          itemName: 'Cat Neg',
          size: 'SKU-M-002',
          type: 'OUT',
          qtyMT: 2.000,
          location: 'FACTORY',
          category: 'Cat Neg',
        ),
        StockTransaction(
          txnId: 'TXN-M-3',
          dateTime: now,
          itemName: 'Cat Zero',
          size: 'SKU-M-003',
          type: 'IN',
          qtyMT: 1.000,
          location: 'YARD',
          category: 'Cat Zero',
        ),
        StockTransaction(
          txnId: 'TXN-M-4',
          dateTime: now,
          itemName: 'Cat Zero',
          size: 'SKU-M-003',
          type: 'OUT',
          qtyMT: 1.000,
          location: 'YARD',
          category: 'Cat Zero',
        ),
      ];
    }

    testWidgets(
        'Desktop Stock Movement renders 2 columns (Item / Size + Closing (MT)), semantic colors, Period In / Out KPI, and hover height stability',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildMovementAlignmentTransactions();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'movement'),
        ),
      );
      await tester.pumpAndSettle();

      // Two-column header only; Period In / Out stays in top KPI card
      expect(find.text('Item / Size'), findsOneWidget);
      expect(find.text('Closing (MT)'), findsOneWidget);
      expect(find.text('Period In / Out (MT)'), findsOneWidget);
      expect(find.text('Opening (MT)'), findsNothing);
      expect(find.text('Inward (MT)'), findsNothing);
      expect(find.text('Outward (MT)'), findsNothing);
      expect(find.text('Category / Item'), findsNothing);

      // Collapsed by default in Summary view
      expect(find.textContaining('SKU-M-'), findsNothing);

      // Semantic colors & tabular figures on Closing (MT)
      final Text posText = tester.widget<Text>(find.text('5.000'));
      final Text negText = tester.widget<Text>(find.text('-2.000'));
      final Text zeroText = tester.widget<Text>(find.text('0.000'));
      expect(posText.style?.color, ReportStyles.inwardGreen);
      expect(negText.style?.color, ReportStyles.outwardRed);
      expect(zeroText.style?.color, ReportStyles.zeroMuted);
      expect(posText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()));
      expect(negText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()));
      expect(zeroText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()));

      // Hover highlight with no row height shift
      final Finder catPosText = find.descendant(
        of: find.byKey(const PageStorageKey('desktop_table_movement')),
        matching: find.text('CAT POS'),
      );
      final Finder catPosRowMaterial = find.ancestor(
        of: catPosText,
        matching: find.byType(Material),
      );
      final double heightBefore =
          tester.getSize(catPosRowMaterial.first).height;
      expect(tester.widget<Material>(catPosRowMaterial.first).color,
          ReportStyles.surface);

      final TestGesture mouse =
          await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(catPosText));
      await tester.pump();

      expect(tester.widget<Material>(catPosRowMaterial.first).color,
          ReportStyles.trackBg);
      expect(tester.getSize(catPosRowMaterial.first).height, heightBefore);
      await mouse.removePointer();
    });

    testWidgets(
        'Desktop Stock Movement defaults collapsed in Summary, expands on click and Detailed toggle, and preserves expansion across resize',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildMovementAlignmentTransactions();
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'movement'),
        ),
      );
      await tester.pumpAndSettle();

      // Summary default -> all collapsed
      expect(find.textContaining('SKU-M-'), findsNothing);

      // Expand CAT POS on click
      await tester.tap(find.text('CAT POS'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SKU-M-001'), findsOneWidget);
      expect(find.textContaining('SKU-M-002'), findsNothing);

      // Resize 1280 -> 959 -> 1280 preserves desktop Summary expansion state
      await tester.binding.setSurfaceSize(const Size(959, 800));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      expect(find.textContaining('SKU-M-001'), findsOneWidget);
      expect(find.textContaining('SKU-M-002'), findsNothing);

      // Switch to Detailed -> all categories expand
      await tester.tap(find.text('Detailed'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SKU-M-001'), findsOneWidget);
      expect(find.textContaining('SKU-M-002'), findsOneWidget);
      expect(find.textContaining('SKU-M-003'), findsOneWidget);

      // Switch back to Summary -> persisted Summary expansion (CAT POS) remains expanded, CAT NEG collapsed
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SKU-M-001'), findsOneWidget);
      expect(find.textContaining('SKU-M-002'), findsNothing);
    });

    testWidgets(
        'Desktop Non-Moving separates clean empty state (no Retry) from error state (shows Retry)',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value = [];
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'nonmoving'),
        ),
      );
      await tester.pumpAndSettle();

      // Empty state without error -> clean message, no Retry button
      expect(
        find.text('No non-moving items found for this period and location.'),
        findsOneWidget,
      );
      expect(find.text('No stock movement for this period'), findsNothing);
      expect(find.text('Retry'), findsNothing);

      // Fetch/load error -> shows Retry button
      final BuildContext desktopCtx =
          tester.element(find.byType(DesktopReportsLayout));
      final ReportsController controller = desktopCtx.read<ReportsController>();
      controller
          .setLoadErrorForTest('Could not load report data. Please try again.');
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load report data. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);

      // Clearing error returns clean empty state without Retry
      controller.setLoadErrorForTest(null);
      await tester.pumpAndSettle();
      expect(
        find.text('No non-moving items found for this period and location.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('Mobile-Only Non-Moving Empty vs. Error State Tests (<960px)', () {
    setUp(() {
      StockLedgerScreen.debugFetchCount = 0;
      ReportsController.debugLoadingPdfExportCount = 0;
    });

    testWidgets(
        'Mobile Non-Moving (390x844) separates clean empty state (no Retry) from error state (shows Retry)',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value = [];
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'nonmoving'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(
        find.text('No non-moving items found for this period and location.'),
        findsOneWidget,
      );
      expect(find.text('No stock movement for this period'), findsNothing);
      expect(find.text('Retry'), findsNothing);

      final BuildContext mobileCtx =
          tester.element(find.byType(MobileReportsLayout));
      final ReportsController controller = mobileCtx.read<ReportsController>();
      controller
          .setLoadErrorForTest('Could not load report data. Please try again.');
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load report data. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);

      controller.setLoadErrorForTest(null);
      await tester.pumpAndSettle();
      expect(
        find.text('No non-moving items found for this period and location.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('Loading & Labour Desktop Table & Shared Formatting Tests', () {
    setUp(() {
      StockLedgerScreen.debugFetchCount = 0;
      ReportsController.debugLoadingPdfExportCount = 0;
    });

    List<StockTransaction> buildLoadingParityTransactions({
      bool includeUnassigned = true,
      int extraMaterialCount = 0,
    }) {
      final now = DateTime.now();
      final list = <StockTransaction>[
        // Inward Hand: 10.000 MT -> ₹2,000, Crane: 0
        StockTransaction(
          txnId: 'TXN-L-1',
          dateTime: now,
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          qtyMT: 10.000,
          location: 'YARD',
          category: 'MS Pipe',
          handMT: 10.000,
          craneMT: 0.0,
        ),
        // Outward Crane (fractional charge: 0.125 * 100 = 12.5 -> rounds ₹13)
        StockTransaction(
          txnId: 'TXN-L-2',
          dateTime: now.subtract(const Duration(minutes: 10)),
          itemName: 'MS Angle',
          size: '25x3',
          type: 'OUT',
          qtyMT: 0.125,
          location: 'FACTORY',
          category: 'MS Angle',
          handMT: 0.0,
          craneMT: 0.125,
        ),
      ];
      if (includeUnassigned) {
        list.add(
          StockTransaction(
            txnId: 'TXN-L-UNSET',
            dateTime: now.subtract(const Duration(minutes: 20)),
            itemName: 'Sqr Bar',
            size: '12mm',
            type: 'IN',
            qtyMT: 4.500,
            location: 'YARD',
            category: 'Sqr Bar',
            handMT: 0.0,
            craneMT: 0.0,
          ),
        );
      }
      for (int i = 0; i < extraMaterialCount; i++) {
        list.add(
          StockTransaction(
            txnId: 'TXN-L-EXTRA-$i',
            dateTime: now.subtract(Duration(minutes: 30 + i)),
            itemName: 'Extra Mat ${i.toString().padLeft(2, '0')}',
            size: '20x20',
            type: i.isEven ? 'IN' : 'OUT',
            qtyMT: 1.000,
            location: 'YARD',
            category: 'Extra Mat ${i.toString().padLeft(2, '0')}',
            handMT: 1.000,
            craneMT: 0.0,
          ),
        );
      }
      return list;
    }

    testWidgets(
        'Parity (raw sums), Unassigned subline/card agreement, active Search filtering, and Mobile vs Desktop total match',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      final dataset = buildLoadingParityTransactions(includeUnassigned: true);
      DataRepository.allTransactionsNotifier.value = dataset;
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      final expected = LoadingLabourCalculator.calculate(dataset);
      // Verify calculator raw totals agree across Activity & Material sums
      expect(
        expected.inward.totalCharge + expected.outward.totalCharge,
        closeTo(expected.combined.totalCharge, 0.0001),
      );
      expect(
        expected.byMaterial.fold<double>(0.0, (s, m) => s + m.totalCharge),
        closeTo(expected.combined.totalCharge, 0.0001),
      );
      expect(
        expected.combined.totalMt,
        closeTo(expected.combined.handMt + expected.combined.craneMt, 0.0001),
      );
      expect(expected.notSpecifiedCount, 1);

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('loading_parity_desktop'),
          home: ReportsDashboardScreen(initialTabId: 'loading'),
        ),
      );
      await tester.pumpAndSettle();

      // KPI Total labour card & Unassigned card agreement
      final String formattedTotal =
          LoadingRates.formatRupees(expected.combined.totalCharge);
      final Finder totalCard =
          find.byKey(const Key('loading_labour_total_qty_bottom_bar'));
      expect(totalCard, findsOneWidget);
      expect(
        find.descendant(of: totalCard, matching: find.text('Total labour')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: totalCard, matching: find.text(formattedTotal)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: totalCard,
          matching: find.text('3 entries · 10.125 MT labour'),
        ),
        findsOneWidget,
      );

      // Unassigned method card shows amber warning state + agrees on 4.500 MT · 1 entries
      expect(find.text('Unassigned method'), findsOneWidget);
      expect(find.text('4.500 MT · 1 entries'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsWidgets);

      // Footer total matches KPI & raw sum
      expect(
        find.descendant(
          of: find.byKey(const Key('loading_desktop_footer_total')),
          matching: find.text(formattedTotal),
        ),
        findsOneWidget,
      );

      // Search filters rows & footer/KPI consistently
      final Finder desktopSearch = find.descendant(
        of: find.byType(DesktopReportsLayout),
        matching: find.byType(TextField),
      );
      await tester.enterText(desktopSearch, 'MS Pipe');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final filteredExpected = LoadingLabourCalculator.calculate(
        dataset,
        searchQuery: 'MS Pipe',
      );
      final String filteredRs =
          LoadingRates.formatRupees(filteredExpected.combined.totalCharge);
      expect(
        find.descendant(of: totalCard, matching: find.text(filteredRs)),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('loading_footer_total_rs')))
            .data,
        filteredRs,
      );
      expect(find.text('MS ANGLE'), findsNothing);

      // Mobile (< 960px) renders matching total for the full dataset
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('loading_parity_mobile'),
          home: ReportsDashboardScreen(initialTabId: 'loading'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(find.text(formattedTotal), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Unassigned method'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Unassigned method'), findsOneWidget);
      expect(find.text('Combined'), findsNothing);
      expect(find.text('Not specified'), findsNothing);
    });

    testWidgets(
        'Zero values render em-dash with zero semantics, MT/₹ appear in separate cells, group dots and Activity/Material labels render cleanly',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildLoadingParityTransactions(includeUnassigned: false);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      final SemanticsHandle semanticsHandle = tester.ensureSemantics();
      try {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        await tester.pumpWidget(
          const MaterialApp(
            home: ReportsDashboardScreen(initialTabId: 'loading'),
          ),
        );
        await tester.pumpAndSettle();

        // Section & group labels
        expect(find.text('BY ACTIVITY'), findsOneWidget);
        expect(find.text('Activity'), findsOneWidget);
        expect(find.text('BY MATERIAL'), findsOneWidget);
        expect(find.text('Material'), findsOneWidget);
        expect(find.text('Group / Material'), findsNothing);
        expect(find.text('Combined'), findsNothing);
        expect(find.text('Not specified'), findsNothing);
        expect(LoadingRates.rateLabel('Hand'), 'Hand (₹200/MT)');
        expect(find.text(LoadingRates.rateLabel('Hand')), findsWidgets);
        expect(find.text(LoadingRates.rateLabel('Crane')), findsWidgets);

        // Zero cells display '—' with 'zero' semantics; MS PIPE has Crane = 0 -> '—'
        expect(find.text('—'), findsWidgets);
        expect(find.bySemanticsLabel('zero'), findsWidgets);

        // MT & ₹ values appear in separate Text cells within the table with tabularFigures & neutral styling
        final Finder tableFinder =
            find.byKey(const Key('desktop_table_loading'));
        final Text msPipeMt = tester.widget<Text>(
          find.descendant(of: tableFinder, matching: find.text('10.000')).first,
        );
        final Text msPipeRs = tester.widget<Text>(
          find.descendant(of: tableFinder, matching: find.text('₹2,000')).first,
        );
        expect(msPipeMt.style?.color, ReportStyles.zeroMuted);
        expect(msPipeMt.style?.fontWeight, FontWeight.w400);
        expect(msPipeMt.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()));
        expect(msPipeRs.style?.color, ReportStyles.textPrimary);
        expect(msPipeRs.style?.fontWeight, FontWeight.w600);
        expect(msPipeRs.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()));

        // Unassigned card neutral at 0 count (no warning icon inside the Unassigned card)
        expect(find.text('0.000 MT · 0 entries'), findsOneWidget);
        final Finder unassignedCard = find.ancestor(
          of: find.text('Unassigned method'),
          matching: find.byType(Tooltip),
        );
        expect(
          find.descendant(
            of: unassignedCard,
            matching: find.byIcon(Icons.warning_amber_rounded),
          ),
          findsNothing,
        );
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        'Scroll & sticky footer with 40+ materials, shared right-edge alignment, wide/narrow threshold boundary, and 1.3x text scale zero overflow',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildLoadingParityTransactions(
              includeUnassigned: false, extraMaterialCount: 42);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'loading'),
        ),
      );
      await tester.pumpAndSettle();

      // Scrollbar thumbVisibility == true on desktop Loading table
      final Scrollbar loadingScrollbar =
          tester.widget<Scrollbar>(find.byType(Scrollbar).last);
      expect(loadingScrollbar.thumbVisibility, isTrue);

      // Right-edge alignment across header, first data row, and pinned footer Total ₹
      final double headerRight = tester
          .getTopRight(find.byKey(const Key('loading_header_total_rs')))
          .dx;
      final double footerRight = tester
          .getTopRight(find.byKey(const Key('loading_footer_total_rs')))
          .dx;
      final Finder firstRow = find.descendant(
        of: find.byKey(const Key('desktop_table_loading')),
        matching: find.byType(HoverTableRow),
      );
      final Finder firstRowTextFinder = find.descendant(
        of: firstRow.first,
        matching: find.byType(Text),
      );
      final double firstRowLastCellRight =
          tester.getTopRight(firstRowTextFinder.last).dx;
      expect(headerRight, closeTo(footerRight, 0.01));
      expect(firstRowLastCellRight, closeTo(footerRight, 0.01));

      // Sticky footer stays visible and pinned while scrolling 40+ materials
      final Rect footerRectBefore =
          tester.getRect(find.byKey(const Key('loading_desktop_footer_total')));
      await tester.drag(find.byKey(const Key('desktop_table_loading')),
          const Offset(0, -400));
      await tester.pumpAndSettle();
      final ScrollableState tableScrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('desktop_table_loading')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(tableScrollable.position.pixels, greaterThan(0.0));
      expect(
        tester.getRect(find.byKey(const Key('loading_desktop_footer_total'))),
        footerRectBefore,
      );

      // Wide (1920x1080) & threshold boundary check:
      // chrome width = 320 (sidebar) + 1 (divider) + 40 (margin) + 2 (border) = 363.0
      const double thresholdWindow =
          LoadingLabourDesktopTable.widePaneThreshold + 363.0;
      await tester.binding.setSurfaceSize(const Size(1920, 1080));
      await tester.pumpAndSettle();
      expect(find.text('MT'), findsNWidgets(3));
      expect(tester.takeException(), isNull);

      // Just above threshold -> 6 numeric columns (3 MT sub-headers)
      await tester.binding.setSurfaceSize(const Size(thresholdWindow + 2, 720));
      await tester.pumpAndSettle();
      expect(find.text('MT'), findsNWidgets(3));
      expect(tester.takeException(), isNull);

      // Just below threshold -> narrow 3-column two-line mode (no MT sub-headers)
      await tester.binding.setSurfaceSize(const Size(thresholdWindow - 2, 720));
      await tester.pumpAndSettle();
      expect(find.text('MT'), findsNothing);
      expect(tester.takeException(), isNull);

      // 960x800 at 1.3x and 1280x720 at 1.3x -> narrow two-line mode, 0 overflow
      for (final size in const [Size(960, 800), Size(1280, 720)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('loading_scaled_${size.width.toInt()}'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
              ),
              child: child!,
            ),
            home: const ReportsDashboardScreen(initialTabId: 'loading'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('MT'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
        'Loading sidebar uses ReportFilterChip for Movement, filters & Detailed toggle work, 959 <-> 960 preserves state, and Export PDF invokes PdfReportService callback',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      DataRepository.allTransactionsNotifier.value =
          buildLoadingParityTransactions(includeUnassigned: false);
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      await tester.pumpWidget(
        const MaterialApp(
          home: ReportsDashboardScreen(initialTabId: 'loading'),
        ),
      );
      await tester.pumpAndSettle();

      // Sidebar Movement control on Loading uses ReportFilterChip, not SegmentedButton
      expect(find.byType(SegmentedButton<String>), findsNothing);
      expect(find.byType(ReportFilterChip), findsWidgets);

      // Movement -> Inward filters Outward to zero while KPI shows ₹2,000
      await tester.tap(find.text('Inward'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('loading_labour_total_qty_bottom_bar')),
          matching: find.text('₹2,000'),
        ),
        findsOneWidget,
      );

      // Location -> Factory excludes YARD inward to ₹0; Yard restores ₹2,000
      await tester.tap(find.text('Factory'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('loading_labour_total_qty_bottom_bar')),
          matching: find.text('₹0'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Yard'));
      await tester.pumpAndSettle();

      // Switch View Mode -> Detailed shows transaction table with Material & Size
      await tester.tap(find.text('Detailed'));
      await tester.pumpAndSettle();
      expect(find.text('Material & Size'), findsOneWidget);
      expect(find.text('MS PIPE • 15 NB'), findsOneWidget);

      // 1280 -> 959 -> 960 preserves Movement (Inward), Location (Yard), Detailed mode
      await tester.binding.setSurfaceSize(const Size(959, 800));
      await tester.pumpAndSettle();
      expect(find.byType(MobileReportsLayout), findsOneWidget);
      expect(find.text('MS PIPE • 15 NB'), findsOneWidget);
      expect(find.textContaining('Yard'), findsWidgets);

      await tester.binding.setSurfaceSize(const Size(960, 800));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopReportsLayout), findsOneWidget);
      expect(find.text('Material & Size'), findsOneWidget);
      expect(find.text('MS PIPE • 15 NB'), findsOneWidget);

      // Switch back to Summary & export PDF -> invokes PdfReportService.generateLoadingReportPdf
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export PDF'));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();

      expect(ReportsController.debugLoadingPdfExportCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Canonical date parity: Today Summary and Loading & Labour exclude backdated row (date != created_at) identically on Desktop and Mobile',
        (tester) async {
      final prevTxns = List<StockTransaction>.from(
          DataRepository.allTransactionsNotifier.value);
      final now = DateTime.now();
      final todayIstMidnightUtc =
          DateTime.utc(now.year, now.month, now.day).subtract(
        const Duration(hours: 5, minutes: 30),
      );
      final yesterdayIstMidnightUtc =
          todayIstMidnightUtc.subtract(const Duration(days: 1));
      final todayCreatedAtUtc = todayIstMidnightUtc.add(
        const Duration(hours: 11, minutes: 20),
      );

      // Backdated row (like id=8892): created today IST, but business date = yesterday IST
      final backdatedOut = StockTransaction.fromJson({
        'id': 8892,
        'txn_id': 'TXN-BACKDATED-8892',
        'date': yesterdayIstMidnightUtc.toIso8601String(),
        'created_at': todayCreatedAtUtc.toIso8601String(),
        'item_name': 'Binding Wire',
        'size': '18G 25kg',
        'txn_type': 'OUT',
        'qty_mt': 2.000,
        'hand_mt': 2.000,
        'location': 'FACTORY',
      });

      // Today outward assigned + today outward unassigned = 23.121 MT total OUT
      final todayAssignedOut = StockTransaction.fromJson({
        'id': 8901,
        'txn_id': 'TXN-TODAY-8901',
        'date': todayCreatedAtUtc.toIso8601String(),
        'created_at': todayCreatedAtUtc.toIso8601String(),
        'item_name': 'MS Pipe',
        'size': '25 NB',
        'txn_type': 'OUT',
        'qty_mt': 21.121,
        'crane_mt': 21.121,
        'location': 'YARD',
      });
      final todayUnassignedOut = StockTransaction.fromJson({
        'id': 8902,
        'txn_id': 'TXN-TODAY-8902',
        'date': todayCreatedAtUtc.toIso8601String(),
        'created_at': todayCreatedAtUtc.toIso8601String(),
        'item_name': 'MS Angle',
        'size': '25x3',
        'txn_type': 'OUT',
        'qty_mt': 2.000,
        'location': 'YARD',
      });

      DataRepository.allTransactionsNotifier.value = [
        backdatedOut,
        todayAssignedOut,
        todayUnassignedOut,
      ];
      addTearDown(() {
        DataRepository.allTransactionsNotifier.value = prevTxns;
        tester.binding.setSurfaceSize(null);
      });

      Future<void> verifyViewport(Size size, Key key) async {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            key: key,
            home: const ReportsDashboardScreen(initialTabId: 'today'),
          ),
        );
        await tester.pumpAndSettle();

        // Today's Summary Outward mode -> 23.121 (backdated 2.000 excluded)
        await tester.tap(find.text('Outward').first);
        await tester.pumpAndSettle();
        expect(find.textContaining('23.121'), findsWidgets);
        expect(find.text('BINDING WIRE'), findsNothing);

        // Loading & Labour Outward -> 21.121 charged + 2.000 Unassigned method
        final loadingTab = find.text('Loading & Labour');
        await tester.ensureVisible(loadingTab);
        await tester.pumpAndSettle();
        await tester.tap(loadingTab);
        await tester.pumpAndSettle();
        expect(find.textContaining('21.121'), findsWidgets);
        if (size.width >= 960) {
          expect(find.text('Unassigned method'), findsOneWidget);
          expect(find.text('2.000 MT · 1 entries'), findsOneWidget);
        } else {
          await tester.scrollUntilVisible(
            find.text('Unassigned method'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('Unassigned method'), findsOneWidget);
          expect(find.text('2.000 MT'), findsWidgets);
          expect(
            find.text('1 entries have no loading method and are not charged.'),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      }

      await verifyViewport(const Size(1280, 720), const ValueKey('par_desk'));
      await verifyViewport(const Size(390, 844), const ValueKey('par_mob'));
    });
  });
}
