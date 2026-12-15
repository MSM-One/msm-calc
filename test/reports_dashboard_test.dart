import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/models/report_models.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/services/data_repository.dart';
import 'package:msm_calc/utils/formatters.dart';
import 'package:msm_calc/utils/item_order_util.dart';
import 'package:msm_calc/widgets/reports/enterprise_stock_movement_table.dart';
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
      expect(find.text('-1.000 MT'), findsWidgets);
      expect(find.text('13.000 MT'), findsWidgets);
    });
  });

  group('TodaySummaryTab Unified Card View Tests', () {
    testWidgets(
        'renders unified detailed cards and bottom action bar on wide desktop (1280x800)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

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
      expect(find.text('Green: Net Inward | Red: Net Outward'), findsOneWidget);
      expect(find.text('10.000 MT'),
          findsWidgets); // MS Pipe Net = 15 - 5 = 10.000 MT and Flats Net = 10.000 MT
      expect(find.text('15.000 MT'), findsOneWidget);
      expect(find.text('-5.000 MT'), findsOneWidget);
      expect(find.text('+15.000 MT'), findsNothing);

      // Sticky bottom action bar displays Total Net Qty = 20.000 MT and Export PDF
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(find.text('Total Net Qty'), findsOneWidget);
      expect(find.text('20.000 MT'), findsOneWidget);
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

      // Verify Summary Cards and Bottom Bar
      expect(find.text('DAILY CATEGORY SUMMARY'), findsNothing);
      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('MS ANGLE'), findsOneWidget);
      expect(find.text('Total Net Qty'), findsOneWidget);
      expect(find.text('4.500 MT'), findsOneWidget);

      // Tap on MS ANGLE card to verify drill-down triggers onTabChanged('Detailed')
      await tester.tap(find.text('MS ANGLE'));
      await tester.pumpAndSettle();
      expect(changedTab, equals('Detailed'));
    });
  });

  group('ReportsExportToolbar View Mode Toggle Tests', () {
    testWidgets('renders [ Summary | Detailed ] toggle and triggers callback',
        (tester) async {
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

      // Verify Summary and Detailed options are rendered
      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('Detailed'), findsOneWidget);

      // Tap Summary
      await tester.tap(find.text('Summary'));
      await tester.pumpAndSettle();
      expect(toggledView, equals(false));

      // Re-pump with isDetailedView = false and tap Detailed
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

      await tester.tap(find.text('Detailed'));
      await tester.pumpAndSettle();
      expect(toggledView, equals(true));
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
                constraints: const BoxConstraints(maxWidth: 760),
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
      expect(find.text('Total Inward Qty'), findsOneWidget);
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

      // Tier 1: Compact search, location chip, refresh
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Search items, sizes...'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

      // Tier 2: Date pills & View toggle
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('Detailed'), findsOneWidget);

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

      // Verify Category Card Header
      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('3.000 MT'), findsWidgets);

      // Verify Bottom Action Bar
      expect(find.text('Export PDF'), findsOneWidget);

      // Tap Export PDF in Bottom Action Bar
      await tester.tap(find.text('Export PDF'));
      await tester.pumpAndSettle();
      expect(pdfExported, isTrue);

      // Tap category card to navigate to Detailed view
      await tester.tap(find.text('MS PIPE'));
      await tester.pumpAndSettle();
      expect(changedTab, equals('Detailed'));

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
      expect(find.text('3.000 MT'), findsWidgets);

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

      // Total Inward = 5.000 + 3.500 = 8.500 MT in bottom bar
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(find.text('Total Inward Qty'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('8.500 MT'),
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

      // Total Outward = 2.000 + 1.000 = 3.000 MT in bottom bar
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(find.text('Total Outward Qty'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('3.000 MT'),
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

      // Total Net = (5.000 - 2.000) + (3.500 - 1.000) = 3.000 + 2.500 = 5.500 MT
      expect(find.byKey(const Key('today_total_qty_banner')), findsNothing);
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(find.text('Total Net Qty'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('5.500 MT'),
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
      expect(
          find.byKey(const Key('today_total_qty_bottom_bar')), findsOneWidget);
      expect(find.text('Total Net Qty'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('5.500 MT'),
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

      // Total Closing Stock = 13.0 + 18.0 = 31.000 MT
      expect(find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          findsOneWidget);
      expect(find.text('Total Closing Stock'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('stock_movement_total_qty_bottom_bar')),
          matching: find.text('31.000 MT'),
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

      expect(find.text('MS PIPE'), findsOneWidget);
      expect(find.text('FLATS'), findsNothing);
      expect(find.text('Total Inward Qty'), findsOneWidget);
      expect(find.text('5.000 MT'), findsWidgets);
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
      expect(find.text('Total Outward Qty'), findsOneWidget);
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
      expect(find.text('Total Inward Qty'), findsOneWidget);
      expect(find.text('5.000 MT'), findsWidgets);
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

      expect(find.text('FLATS'), findsOneWidget);
      expect(find.text('MS PIPE'), findsNothing);
      expect(find.text('Total Outward Qty'), findsOneWidget);
      expect(find.text('4.000 MT'), findsWidgets);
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

      // Legend is visible in Net Qty mode
      expect(find.byKey(const Key('net_qty_color_legend')), findsOneWidget);
      expect(find.text('Green: Net Inward | Red: Net Outward'), findsOneWidget);

      // Positive rows use #16A34A green; zero rows mute to #94A3B8 (neutral zero muting)
      for (final w in tester.widgetList<Text>(find.text('4.000 MT'))) {
        expect(w.style?.color, const Color(0xFF16A34A));
      }
      expect(find.text('+4.000 MT'), findsNothing);
      final zeroRowText = tester.widget<Text>(find.text('0.000 MT'));
      expect(zeroRowText.style?.color, const Color(0xFF94A3B8));

      // Negative category/row and negative bottom total render leading '-' in #DC2626 red
      for (final w in tester.widgetList<Text>(find.text('-12.500 MT'))) {
        expect(w.style?.color, const Color(0xFFDC2626));
      }
      expect(tester.widgetList<Text>(find.text('-12.500 MT')).length, 2);
      final bottomTotalText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('today_total_qty_bottom_bar')),
          matching: find.text('-8.500 MT'),
        ),
      );
      expect(bottomTotalText.style?.color, const Color(0xFFDC2626));
    });
  });
}
