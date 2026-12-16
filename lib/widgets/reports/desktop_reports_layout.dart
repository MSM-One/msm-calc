import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../constants/loading_rates.dart';
import '../../providers/reports_controller.dart';
import '../../screens/reports/stock_ledger_screen.dart';
import '../../screens/reports/todays_summary_screen.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import 'enterprise_low_stock_table.dart';
import 'enterprise_stock_movement_table.dart';
import 'report_filters_panel.dart';
import 'report_styles.dart';
import 'reports_sub_tab_bar.dart';

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

/// Responsive Desktop & Web (>= 960px) Stock & Inventory Reports layout.
///
/// Renders a centered maxWidth 1440 workspace with:
/// - 320px independently scrolling left filter sidebar + flow selector
/// - Top tab bar (all 6 tabs visible), filter summary, and PDF/CSV export
/// - Pinned 3-4 card KPI summary row (72-88dp tall)
/// - Expanded scrollable data table with sticky header and visible scrollbar
class DesktopReportsLayout extends StatefulWidget {
  const DesktopReportsLayout({super.key});

  @override
  State<DesktopReportsLayout> createState() => _DesktopReportsLayoutState();
}

class _DesktopReportsLayoutState extends State<DesktopReportsLayout> {
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'desktop_search');
  final ScrollController _sidebarScrollController = ScrollController();
  final ScrollController _tableScrollController = ScrollController();

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _sidebarScrollController.dispose();
    _tableScrollController.dispose();
    super.dispose();
  }

  void _focusSearchField() {
    if (!_searchFocusNode.canRequestFocus) return;
    _searchFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReportsController>();

    final TodaySummaryComputedData? todayComputed =
        controller.activeTabId == 'today'
            ? TodaySummaryTab.computeSummaryData(
                filteredDailyMovement: controller.filteredDailyMovement,
                selectedFlow: controller.todaySummaryFlowMode,
                activeOnly: controller.showActiveOnly,
                hideZeroRows: controller.hideZeroRows,
              )
            : null;

    final StockMovementComputedData? movementComputed =
        controller.activeTabId == 'movement'
            ? EnterpriseStockMovementTable.computeData(
                groupedReport: controller.filteredGroupedReport,
                activeOnly: controller.showActiveOnly,
              )
            : null;

    final LowStockComputedData? lowStockComputed =
        controller.activeTabId == 'low'
            ? EnterpriseLowStockTable.computeData(controller.filteredLowStock)
            : null;

    final LoadingLabourResult? loadingResult =
        controller.activeTabId == 'loading'
            ? controller.computeLoadingResult()
            : null;

    final double totalNonMoving = controller.activeTabId == 'nonmoving'
        ? controller.totalNonMovingQty
        : 0.0;

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _FocusSearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _FocusSearchIntent(),
        SingleActivator(LogicalKeyboardKey.slash): _FocusSearchIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _FocusSearchIntent: _SlashSafeFocusAction(
            searchFocusNode: _searchFocusNode,
            onFocus: _focusSearchField,
          ),
        },
        child: FocusScope(
          autofocus: true,
          child: Scaffold(
            backgroundColor: ReportStyles.pageBg,
            appBar: _buildAppBar(context, controller),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1440),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildLeftSidebar(context, controller),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: ReportStyles.border,
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, rightConstraints) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildTopBar(context, controller),
                                if (!controller.isLoading &&
                                    (controller.loadError == null ||
                                        controller.activeTabId == 'ledger' ||
                                        controller.activeTabId == 'loading'))
                                  _buildPinnedKpiRow(
                                    context: context,
                                    controller: controller,
                                    todayComputed: todayComputed,
                                    movementComputed: movementComputed,
                                    lowStockComputed: lowStockComputed,
                                    loadingResult: loadingResult,
                                    totalNonMoving: totalNonMoving,
                                  ),
                                Expanded(
                                  child: _buildRightDataArea(
                                    context: context,
                                    controller: controller,
                                    rightWidth: rightConstraints.maxWidth,
                                    todayComputed: todayComputed,
                                    movementComputed: movementComputed,
                                    lowStockComputed: lowStockComputed,
                                    loadingResult: loadingResult,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    ReportsController controller,
  ) {
    return AppBar(
      leading: Semantics(
        button: true,
        label: 'Back to Dashboard',
        child: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: ReportStyles.textPrimary,
            size: 22,
          ),
          tooltip: 'Back to Dashboard',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushReplacementNamed('/home');
            }
          },
        ),
      ),
      title: const Text(
        'Stock & Inventory Reports',
        style: ReportStyles.pageTitleStyle,
      ),
      backgroundColor: ReportStyles.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: const Border(
        bottom: BorderSide(color: ReportStyles.border),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Semantics(
            button: true,
            label: 'Refresh Reports',
            child: IconButton(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: const Icon(
                Icons.refresh_rounded,
                color: ReportStyles.textPrimary,
                size: 22,
              ),
              tooltip: 'Refresh Reports',
              onPressed: () => controller.loadReports(forceRefresh: true),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLeftSidebar(
    BuildContext context,
    ReportsController controller,
  ) {
    final bool showFlow = controller.activeTabId == 'today' ||
        controller.activeTabId == 'loading';

    return SizedBox(
      width: 320,
      child: Material(
        color: ReportStyles.surface,
        child: SingleChildScrollView(
          controller: _sidebarScrollController,
          key: const PageStorageKey('desktop_reports_sidebar_scroll'),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Search', style: ReportStyles.captionStyle),
              const SizedBox(height: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller.searchController,
                builder: (context, value, _) {
                  return TextField(
                    focusNode: _searchFocusNode,
                    controller: controller.searchController,
                    onChanged: controller.onSearchChanged,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: ReportStyles.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search items, sizes... (Ctrl+F)',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: ReportStyles.textMuted,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: ReportStyles.textSecondary,
                      ),
                      suffixIcon: value.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: ReportStyles.textSecondary,
                              ),
                              onPressed: controller.clearSearch,
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: ReportStyles.trackBg,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(ReportStyles.controlRadius),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  );
                },
              ),
              if (showFlow) ...[
                const SizedBox(height: 16),
                const Text('Movement', style: ReportStyles.captionStyle),
                const SizedBox(height: 8),
                _buildDesktopFlowSegment(controller),
              ],
              const SizedBox(height: 16),
              ReportFiltersPanel(
                isStaged: false,
                minTouchTarget: 40.0,
                locationFilter: controller.locationFilter,
                selectedDatePreset: controller.selectedDatePreset,
                startDate: controller.startDate,
                endDate: controller.endDate,
                showDateFilter: controller.showDateFilterForActiveTab,
                showViewToggle: controller.showViewToggleForActiveTab,
                isDetailedView: controller.activeTabDetailedMode,
                showHideZeroRows: controller.showHideZeroOptionForActiveTab,
                hideZeroRows: controller.hideZeroRows,
                onPickCustomDateRange: (ctx, range) =>
                    controller.pickCustomDateRange(ctx, initialRange: range),
                onLocationChanged: controller.selectLocation,
                onDatePresetChanged: controller.selectDatePreset,
                onCustomDateRangeChanged: controller.setCustomDateRange,
                onViewToggleChanged: controller.setViewDetailed,
                onHideZeroRowsChanged: controller.setHideZeroRows,
                onReset: controller.resetFilters,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopFlowSegment(ReportsController controller) {
    final bool isLoadingTab = controller.activeTabId == 'loading';
    final List<String> options = isLoadingTab
        ? const ['All', 'Inward', 'Outward']
        : const ['Inward', 'Outward', 'Net Qty'];
    final String selected = isLoadingTab
        ? controller.loadingFlowMode
        : controller.todaySummaryFlowMode;

    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        segments: [
          for (final opt in options)
            ButtonSegment<String>(
              value: opt,
              label: Text(
                opt,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
        ],
        selected: <String>{selected},
        showSelectedIcon: false,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (states) => states.contains(WidgetState.selected)
                ? ReportStyles.activeControl
                : ReportStyles.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : ReportStyles.textPrimary,
          ),
          side: WidgetStateProperty.all(
            const BorderSide(color: ReportStyles.border, width: 1),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            ),
          ),
          minimumSize: WidgetStateProperty.all(const Size(0, 40)),
        ),
        onSelectionChanged: (selection) {
          if (selection.isEmpty) return;
          final next = selection.first;
          if (isLoadingTab) {
            controller.setLoadingFlowMode(next);
          } else {
            controller.setTodayFlowMode(next);
          }
        },
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ReportsController controller,
  ) {
    final List<String> parts = [
      if (controller.showDateFilterForActiveTab) controller.formattedDateLabel,
      controller.locationDisplayLabel,
      if (controller.showViewToggleForActiveTab)
        (controller.activeTabDetailedMode ? 'Detailed' : 'Summary'),
    ];
    final String filterSummary = parts.join(' · ');

    return Container(
      color: ReportStyles.pageBg,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportsSubTabBar(
            activeTabId: controller.activeTabId,
            tabs: controller.availableTabs,
            onTabSelected: controller.selectTab,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  filterSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: ReportStyles.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: controller.isPdfExporting
                    ? null
                    : () => controller.handleExportPdf(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ReportStyles.textPrimary,
                  backgroundColor: ReportStyles.surface,
                  side: const BorderSide(color: ReportStyles.border),
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(ReportStyles.controlRadius),
                  ),
                ),
                icon: controller.isPdfExporting
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: ReportStyles.textPrimary,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined, size: 16),
                label: const Text(
                  'Export PDF',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (controller.supportsCsvForActiveTab) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: controller.isCsvExporting
                      ? null
                      : () => controller.handleExportCsv(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ReportStyles.textPrimary,
                    backgroundColor: ReportStyles.surface,
                    side: const BorderSide(color: ReportStyles.border),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(ReportStyles.controlRadius),
                    ),
                  ),
                  icon: controller.isCsvExporting
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ReportStyles.textPrimary,
                          ),
                        )
                      : const Icon(Icons.table_chart_outlined, size: 16),
                  label: const Text(
                    'Export CSV',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPinnedKpiRow({
    required BuildContext context,
    required ReportsController controller,
    TodaySummaryComputedData? todayComputed,
    StockMovementComputedData? movementComputed,
    LowStockComputedData? lowStockComputed,
    LoadingLabourResult? loadingResult,
    required double totalNonMoving,
  }) {
    final List<Widget> cards = [];

    switch (controller.activeTabId) {
      case 'today':
        final c = todayComputed!;
        cards.add(_buildStatCard(
          cardKey: const Key('today_total_qty_bottom_bar'),
          label: c.kpiLabel,
          value: formatDisplayMT(c.totalQty,
              unsigned: c.isUnsignedFlow, includeUnit: false),
          valueColor: c.kpiColor,
          isZero: ReportStyles.isZeroMT(c.totalQty),
          onInfoTap: () => TodaySummaryTab.showColorCodingSheet(context),
        ));
        cards.add(_buildStatCard(
          label: 'SKUs',
          value: '${c.skuCount}',
          subtitle: c.flow == TransactionFlowFilter.net
              ? 'Visible active SKUs'
              : 'Matching SKUs',
        ));
        cards.add(_buildStatCard(
          label: 'Categories',
          value: '${c.categoryCount}',
          subtitle: 'Active categories',
        ));
        if (c.flow == TransactionFlowFilter.net) {
          cards.add(_buildStatCard(
            label: 'Hidden rows',
            value: '${c.hiddenZeroCount}',
            isZero: c.hiddenZeroCount == 0,
            subtitle: '|net| < 0.001 MT',
          ));
        }
        break;

      case 'movement':
        final c = movementComputed!;
        cards.add(_buildStatCard(
          cardKey: const Key('stock_movement_total_qty_bottom_bar'),
          label: 'Total Closing Stock (MT)',
          value: formatDisplayMT(c.grandClosing, includeUnit: false),
          valueColor: isNegativeDisplayMT(c.grandClosing)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroMT(c.grandClosing),
          onInfoTap: () =>
              EnterpriseStockMovementTable.showColorLegend(context),
        ));
        cards.add(_buildStatCard(
          label: 'SKUs',
          value: '${c.totalVisibleRows}',
          subtitle: controller.showActiveOnly ? 'Active rows' : 'All rows',
        ));
        cards.add(_buildStatCard(
          label: 'Categories',
          value: '${c.categories.length}',
          subtitle: 'Tracked groups',
        ));
        cards.add(_buildStatCard(
          label: 'Period In / Out (MT)',
          value: formatDisplayMT(c.grandInward,
              unsigned: true, includeUnit: false),
          valueColor: ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroMT(c.grandInward),
          subtitle:
              'Out: ${formatDisplayMT(c.grandOutward, unsigned: true, includeUnit: false)}',
        ));
        break;

      case 'ledger':
        final closing = controller.ledgerClosingTotal;
        cards.add(_buildStatCard(
          cardKey: const Key('stock_ledger_total_qty_bottom_bar'),
          label: 'Total Closing Stock (MT)',
          value: formatDisplayMT(closing, includeUnit: false),
          valueColor: isNegativeDisplayMT(closing)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroMT(closing),
        ));
        cards.add(_buildStatCard(
          label: 'SKUs',
          value: '${controller.ledgerSkuCount}',
          subtitle: 'Filtered sizes',
        ));
        cards.add(_buildStatCard(
          label: 'Categories',
          value: '${controller.ledgerCategoryCount}',
          subtitle: 'Ledger groups',
        ));
        break;

      case 'low':
        final c = lowStockComputed!;
        final int zeroOrDeficit = c.zeroOrDeficitCount;
        cards.add(_buildStatCard(
          cardKey: const Key('low_stock_total_qty_bottom_bar'),
          label: 'Total Low Stock (MT)',
          value: formatDisplayMT(c.grandTotal, includeUnit: false),
          valueColor: ReportStyles.outwardRed,
          isZero: ReportStyles.isZeroMT(c.grandTotal),
        ));
        cards.add(_buildStatCard(
          label: 'Items',
          value: '${c.totalItems}',
          subtitle: 'Low-stock alerts',
        ));
        cards.add(_buildStatCard(
          label: 'Categories',
          value: '${c.groups.length}',
          subtitle: 'Affected groups',
        ));
        cards.add(_buildStatCard(
          label: 'Deficit / Out of Stock',
          value: '$zeroOrDeficit',
          valueColor: ReportStyles.outwardRed,
          isZero: zeroOrDeficit == 0,
          subtitle: 'Qty <= 0.000 MT',
        ));
        break;

      case 'nonmoving':
        final dead = controller.filteredDeadStock;
        cards.add(_buildStatCard(
          cardKey: const Key('non_moving_total_qty_bottom_bar'),
          label: 'Total Non-Moving (MT)',
          value: formatDisplayMT(totalNonMoving, includeUnit: false),
          valueColor: ReportStyles.handWarning,
          isZero: ReportStyles.isZeroMT(totalNonMoving),
        ));
        cards.add(_buildStatCard(
          label: 'Items',
          value: '${dead.length}',
          subtitle: 'Inactive SKUs',
        ));
        cards.add(_buildStatCard(
          label: 'Location Scope',
          value: controller.locationDisplayLabel,
          subtitle: 'Current filter',
        ));
        break;

      case 'loading':
        final res = loadingResult ?? controller.computeLoadingResult();
        cards.add(_buildStatCard(
          cardKey: const Key('loading_labour_total_qty_bottom_bar'),
          label: 'Total Labour',
          value: LoadingRates.formatRupees(res.combined.totalCharge),
          valueColor: ReportStyles.textPrimary,
          isZero: ReportStyles.isZeroRupees(res.combined.totalCharge),
          subtitle: '${res.lines.length} entries',
        ));
        cards.add(_buildStatCard(
          label: LoadingRates.rateLabel('Hand'),
          value: LoadingRates.formatRupees(res.combined.handCharge),
          valueColor: ReportStyles.handWarning,
          isZero: ReportStyles.isZeroRupees(res.combined.handCharge),
          subtitle: formatDisplayMT(res.combined.handMt, unsigned: true),
        ));
        cards.add(_buildStatCard(
          label: LoadingRates.rateLabel('Crane'),
          value: LoadingRates.formatRupees(res.combined.craneCharge),
          valueColor: ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroRupees(res.combined.craneCharge),
          subtitle: formatDisplayMT(res.combined.craneMt, unsigned: true),
        ));
        cards.add(_buildStatCard(
          label: 'Not specified',
          value: formatDisplayMT(res.notSpecifiedMt,
              unsigned: true, includeUnit: false),
          isZero: ReportStyles.isZeroMT(res.notSpecifiedMt),
          subtitle: '${res.notSpecifiedCount} uncharged',
        ));
        break;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard({
    Key? cardKey,
    required String label,
    required String value,
    Color valueColor = ReportStyles.textPrimary,
    bool isZero = false,
    String? subtitle,
    VoidCallback? onInfoTap,
  }) {
    return Container(
      key: cardKey,
      constraints: const BoxConstraints(minHeight: 72, maxHeight: 88),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: ReportStyles.surface,
        borderRadius: BorderRadius.circular(ReportStyles.cardRadius),
        border: Border.all(color: ReportStyles.border, width: 1),
        boxShadow: ReportStyles.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ReportStyles.captionStyle,
                ),
              ),
              if (onInfoTap != null)
                Semantics(
                  button: true,
                  label: 'Color legend info',
                  child: InkWell(
                    onTap: onInfoTap,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: ReportStyles.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: ReportStyles.figure(
                  color: valueColor,
                  isZero: isZero,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 1),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: ReportStyles.zeroMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRightDataArea({
    required BuildContext context,
    required ReportsController controller,
    required double rightWidth,
    TodaySummaryComputedData? todayComputed,
    StockMovementComputedData? movementComputed,
    LowStockComputedData? lowStockComputed,
    LoadingLabourResult? loadingResult,
  }) {
    if (controller.isLoading && controller.activeTabId != 'ledger') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: ReportStyles.skeletonList(),
      );
    }

    if (controller.loadError != null && controller.activeTabId != 'ledger') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: ReportStyles.emptyCard(
          message: controller.loadError!,
          icon: Icons.error_outline_rounded,
          onRetry: () => controller.loadReports(forceRefresh: true),
        ),
      );
    }

    if (controller.activeTabId == 'ledger') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: StockLedgerScreen(
          isLoading: controller.isLoading,
          isDesktop: true,
          embedded: true,
          searchQuery: controller.searchQuery,
          startDate: controller.startDate,
          endDate: controller.endDate,
          locationFilter: controller.locationFilter,
          refreshTrigger: controller.ledgerRefreshTrigger,
          onTotalsChanged: ({
            required double closingTotal,
            required int skuCount,
            required int categoryCount,
          }) {
            controller.updateLedgerTotals(
              closingTotal: closingTotal,
              skuCount: skuCount,
              categoryCount: categoryCount,
            );
          },
        ),
      );
    }

    final _DesktopTableSpec? tableSpec = _buildTableSpec(
      controller: controller,
      rightWidth: rightWidth,
      todayComputed: todayComputed,
      movementComputed: movementComputed,
      lowStockComputed: lowStockComputed,
      loadingResult: loadingResult,
    );

    if (tableSpec == null) {
      return const SizedBox.shrink();
    }

    if (tableSpec.emptyMessage != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: ReportStyles.emptyCard(
          message: tableSpec.emptyMessage!,
          icon: tableSpec.emptyIcon,
          onRetry: tableSpec.onRetry,
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: ReportStyles.surface,
        borderRadius: BorderRadius.circular(ReportStyles.cardRadius),
        border: Border.all(color: ReportStyles.border, width: 1),
        boxShadow: ReportStyles.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              color: ReportStyles.pageBg,
              border: Border(
                bottom: BorderSide(color: ReportStyles.border, width: 1),
              ),
            ),
            child: tableSpec.headerRow,
          ),
          Expanded(
            child: Scrollbar(
              controller: _tableScrollController,
              thumbVisibility: true,
              child: ListView.separated(
                key: PageStorageKey('desktop_table_${controller.activeTabId}'),
                controller: _tableScrollController,
                itemCount: tableSpec.rows.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  thickness: 1,
                  color: ReportStyles.divider,
                ),
                itemBuilder: (context, index) {
                  final row = tableSpec.rows[index];
                  return _HoverTableRow(
                    key: row.rowKey,
                    onTap: row.onTap,
                    backgroundColor: row.backgroundColor,
                    child: row.child,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  _DesktopTableSpec? _buildTableSpec({
    required ReportsController controller,
    required double rightWidth,
    TodaySummaryComputedData? todayComputed,
    StockMovementComputedData? movementComputed,
    LowStockComputedData? lowStockComputed,
    LoadingLabourResult? loadingResult,
  }) {
    final double wideNumCol = rightWidth >= 760 ? 140.0 : 108.0;
    final double narrowNumCol = rightWidth >= 780 ? 124.0 : 88.0;

    switch (controller.activeTabId) {
      case 'today':
        if (controller.filteredDailyMovement.isEmpty ||
            todayComputed == null ||
            todayComputed.allCategories.isEmpty) {
          return _DesktopTableSpec.empty(
            message: 'No stock movement for this period',
            icon: Icons.analytics_outlined,
            onRetry: () => controller.loadReports(forceRefresh: true),
          );
        }
        if (todayComputed.filteredCategories.isEmpty) {
          final msg = todayComputed.flow == TransactionFlowFilter.inward
              ? 'No inward stock movements recorded on this date.'
              : (todayComputed.flow == TransactionFlowFilter.outward
                  ? 'No outward stock movements recorded on this date.'
                  : 'No stock movements recorded on this date.');
          return _DesktopTableSpec.empty(
            message: msg,
            icon: Icons.swap_vert_rounded,
          );
        }
        final bool isSummary = controller.todaySummaryTabMode == 'Summary';
        final bool isNet = todayComputed.flow == TransactionFlowFilter.net;
        final List<_DesktopRowSpec> rows = [];

        for (final cat in todayComputed.filteredCategories) {
          final bool isExpanded = isSummary
              ? controller.expandedSummaryCategories.contains(cat.name)
              : !controller.collapsedDetailedSummaryCategories
                  .contains(cat.name);
          final double qty =
              TodaySummaryTab.categoryQty(cat, todayComputed.flow);
          final Color qtyColor = TodaySummaryComputedData.flowSemanticColor(
              todayComputed.flow, qty);

          rows.add(_DesktopRowSpec(
            rowKey: PageStorageKey('dt_today_cat_${isSummary}_${cat.name}'),
            backgroundColor: isExpanded ? const Color(0xFFFAFAFC) : null,
            onTap: () => isSummary
                ? controller.toggleSummaryCategory(cat.name)
                : controller.toggleDetailedSummaryCategory(cat.name),
            child: Row(
              children: [
                Icon(
                  isExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.chevron_right_rounded,
                  size: 18,
                  color: ReportStyles.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isSummary ? cat.name : cat.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: ReportStyles.textPrimary,
                    ),
                  ),
                ),
                if (isNet) ...[
                  _numCell(
                    wideNumCol,
                    formatDisplayMT(cat.totalInward,
                        unsigned: true, includeUnit: false),
                    color: ReportStyles.inwardGreen,
                    isZero: ReportStyles.isZeroMT(cat.totalInward),
                  ),
                  _numCell(
                    wideNumCol,
                    formatDisplayMT(cat.totalOutward,
                        unsigned: true, includeUnit: false),
                    color: ReportStyles.textPrimary,
                    isZero: ReportStyles.isZeroMT(cat.totalOutward),
                  ),
                ],
                _numCell(
                  wideNumCol,
                  formatDisplayMT(
                    qty,
                    unsigned: todayComputed.isUnsignedFlow,
                    includeUnit: false,
                  ),
                  color: qtyColor,
                  isZero: ReportStyles.isZeroMT(qty),
                  fontWeight: FontWeight.w700,
                ),
              ],
            ),
          ));

          if (isExpanded) {
            final sizes = TodaySummaryTab.filterSizesByFlow(
              sizes: cat.sizes,
              flow: todayComputed.flow,
              activeOnly: controller.showActiveOnly,
              hideZeroRows: controller.hideZeroRows,
            );
            for (final size in sizes) {
              final double sQty =
                  TodaySummaryTab.sizeQty(size, todayComputed.flow);
              final Color sColor = TodaySummaryComputedData.flowSemanticColor(
                  todayComputed.flow, sQty);
              final label = EnterpriseStockMovementTable.appendKgSuffix(
                  cat.name, size.sizeLabel);

              rows.add(_DesktopRowSpec(
                child: Row(
                  children: [
                    const SizedBox(width: 26),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ReportStyles.bodyStyle,
                      ),
                    ),
                    if (isNet) ...[
                      _numCell(
                        wideNumCol,
                        formatDisplayMT(size.inward,
                            unsigned: true, includeUnit: false),
                        color: ReportStyles.inwardGreen,
                        isZero: ReportStyles.isZeroMT(size.inward),
                      ),
                      _numCell(
                        wideNumCol,
                        formatDisplayMT(size.outward,
                            unsigned: true, includeUnit: false),
                        color: ReportStyles.textPrimary,
                        isZero: ReportStyles.isZeroMT(size.outward),
                      ),
                    ],
                    _numCell(
                      wideNumCol,
                      formatDisplayMT(
                        sQty,
                        unsigned: todayComputed.isUnsignedFlow,
                        includeUnit: false,
                      ),
                      color: sColor,
                      isZero: ReportStyles.isZeroMT(sQty),
                    ),
                  ],
                ),
              ));
            }
          }
        }

        return _DesktopTableSpec(
          headerRow: Row(
            children: [
              const Expanded(
                child:
                    Text('Category / Item', style: ReportStyles.captionStyle),
              ),
              if (isNet) ...[
                _headerNumCell(wideNumCol, 'Inward (MT)'),
                _headerNumCell(wideNumCol, 'Outward (MT)'),
                _headerNumCell(wideNumCol, 'Net Qty (MT)'),
              ] else
                _headerNumCell(
                  wideNumCol,
                  todayComputed.flow == TransactionFlowFilter.inward
                      ? 'Inward (MT)'
                      : 'Outward (MT)',
                ),
            ],
          ),
          rows: rows,
        );

      case 'movement':
        if (controller.filteredGroupedReport.isEmpty ||
            movementComputed == null ||
            movementComputed.categories.isEmpty) {
          return _DesktopTableSpec.empty(
            message: 'No stock movement for this period',
            icon: Icons.analytics_outlined,
            onRetry: () => controller.loadReports(forceRefresh: true),
          );
        }
        const double closingColWidth = 140.0;
        final List<_DesktopRowSpec> rows = [];
        for (final cat in movementComputed.categories) {
          final bool isExpanded =
              controller.isDesktopMovementCategoryExpanded(cat.name);
          final Color closeColor = isNegativeDisplayMT(cat.totalClosing)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen;
          rows.add(_DesktopRowSpec(
            rowKey: PageStorageKey('dt_mov_cat_${cat.name}'),
            backgroundColor: isExpanded ? const Color(0xFFFAFAFC) : null,
            onTap: () => controller.toggleDesktopMovementCategory(cat.name),
            child: Row(
              children: [
                Icon(
                  isExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.chevron_right_rounded,
                  size: 18,
                  color: ReportStyles.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cat.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: ReportStyles.textPrimary,
                    ),
                  ),
                ),
                _numCell(
                  closingColWidth,
                  formatDisplayMT(cat.totalClosing, includeUnit: false),
                  color: closeColor,
                  isZero: ReportStyles.isZeroMT(cat.totalClosing),
                  fontWeight: FontWeight.w700,
                ),
              ],
            ),
          ));

          if (isExpanded) {
            for (final r in cat.rows) {
              rows.add(_DesktopRowSpec(
                child: Row(
                  children: [
                    const SizedBox(width: 26),
                    Expanded(
                      child: Text(
                        EnterpriseStockMovementTable.appendKgSuffix(
                            r.itemName, r.sizeLabel),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ReportStyles.bodyStyle,
                      ),
                    ),
                    _numCell(
                      closingColWidth,
                      formatDisplayMT(r.closing, includeUnit: false),
                      color: isNegativeDisplayMT(r.closing)
                          ? ReportStyles.outwardRed
                          : ReportStyles.inwardGreen,
                      isZero: ReportStyles.isZeroMT(r.closing),
                    ),
                  ],
                ),
              ));
            }
          }
        }

        return _DesktopTableSpec(
          headerRow: Row(
            children: [
              const Expanded(
                child: Text('Item / Size', style: ReportStyles.captionStyle),
              ),
              _headerNumCell(closingColWidth, 'Closing (MT)'),
            ],
          ),
          rows: rows,
        );

      case 'low':
        if (controller.filteredLowStock.isEmpty || lowStockComputed == null) {
          return _DesktopTableSpec.empty(
            message: 'All items well stocked — no alerts in this period',
            icon: Icons.analytics_outlined,
            onRetry: () => controller.loadReports(forceRefresh: true),
          );
        }
        final List<_DesktopRowSpec> rows = [];
        for (final group in lowStockComputed.groups) {
          final bool isExpanded = controller.isDetailedView ||
              controller.expandedLowStockCategories.contains(group.category);
          rows.add(_DesktopRowSpec(
            rowKey: PageStorageKey('dt_low_cat_${group.category}'),
            backgroundColor: isExpanded ? const Color(0xFFFAFAFC) : null,
            onTap: controller.isDetailedView
                ? null
                : () => controller.toggleLowStockCategory(group.category),
            child: Row(
              children: [
                if (!controller.isDetailedView) ...[
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.chevron_right_rounded,
                    size: 18,
                    color: ReportStyles.textSecondary,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    group.category.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: ReportStyles.textPrimary,
                    ),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: Text(
                    '${group.items.length} low',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: ReportStyles.outwardRed,
                    ),
                  ),
                ),
                _numCell(
                  wideNumCol,
                  formatDisplayMT(group.totalQty, includeUnit: false),
                  color: group.totalQty <= 0.0001
                      ? ReportStyles.outwardRed
                      : ReportStyles.textPrimary,
                  isZero: false,
                  fontWeight: FontWeight.w700,
                ),
              ],
            ),
          ));

          if (isExpanded) {
            for (final item in group.items) {
              final double q = item.currentStockMT;
              final st = EnterpriseLowStockTable.statusForQty(q);
              final bool isDef = st.isDeficit;
              final bool isZ = st.isZero;
              final String status = st.label;
              rows.add(_DesktopRowSpec(
                child: Row(
                  children: [
                    const SizedBox(width: 26),
                    Expanded(
                      child: Text(
                        getFormattedSizeDisplay(item.size, null),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ReportStyles.bodyStyle,
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: Text(
                        item.location.isEmpty
                            ? status
                            : '$status · ${item.location}',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: (isDef || isZ)
                              ? ReportStyles.outwardRed
                              : ReportStyles.handWarning,
                        ),
                      ),
                    ),
                    _numCell(
                      wideNumCol,
                      formatDisplayMT(q, includeUnit: false),
                      color: (isDef || isZ)
                          ? ReportStyles.outwardRed
                          : ReportStyles.textPrimary,
                      isZero: false,
                    ),
                  ],
                ),
              ));
            }
          }
        }

        return _DesktopTableSpec(
          headerRow: Row(
            children: [
              const Expanded(
                child:
                    Text('Category / Item', style: ReportStyles.captionStyle),
              ),
              const SizedBox(
                width: 140,
                child: Text(
                  'Status / Location',
                  textAlign: TextAlign.right,
                  style: ReportStyles.captionStyle,
                ),
              ),
              _headerNumCell(wideNumCol, 'Qty (MT)'),
            ],
          ),
          rows: rows,
        );

      case 'nonmoving':
        final dead = controller.filteredDeadStock;
        if (dead.isEmpty) {
          return const _DesktopTableSpec.empty(
            message: 'No non-moving items found for this period and location.',
            icon: Icons.hourglass_empty_rounded,
          );
        }
        final df = DateFormat('dd MMM yyyy');
        final List<_DesktopRowSpec> rows = [
          for (final item in dead)
            _DesktopRowSpec(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.itemName} - ${item.size}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ReportStyles.textPrimary,
                          ),
                        ),
                        if (item.lastMovementDate != null)
                          Text(
                            'Last moved: ${df.format(item.lastMovementDate!)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ReportStyles.captionStyle,
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: Text(
                      '${item.category} · ${item.daysSinceLastMovement}d',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ReportStyles.captionStyle,
                    ),
                  ),
                  _numCell(
                    wideNumCol,
                    formatDisplayMT(item.currentQty, includeUnit: false),
                    color: isNegativeDisplayMT(item.currentQty)
                        ? ReportStyles.outwardRed
                        : ReportStyles.textPrimary,
                    isZero: ReportStyles.isZeroMT(item.currentQty),
                    fontWeight: FontWeight.w700,
                  ),
                ],
              ),
            ),
        ];
        return _DesktopTableSpec(
          headerRow: Row(
            children: [
              const Expanded(
                child: Text('Item / Size', style: ReportStyles.captionStyle),
              ),
              const SizedBox(
                width: 170,
                child: Text(
                  'Category · Inactive',
                  textAlign: TextAlign.right,
                  style: ReportStyles.captionStyle,
                ),
              ),
              _headerNumCell(wideNumCol, 'Qty (MT)'),
            ],
          ),
          rows: rows,
        );

      case 'loading':
        final res = loadingResult ?? controller.computeLoadingResult();
        if (res.lines.isEmpty) {
          return const _DesktopTableSpec.empty(
            message: 'No loading entries for this period.',
            icon: Icons.engineering_outlined,
          );
        }
        final List<_DesktopRowSpec> rows = [];
        if (controller.loadingDetailedView) {
          final df = DateFormat('dd MMM, hh:mm a');
          for (final line in res.lines) {
            final double mt =
                line.isNotSpecified ? line.qtyMt : (line.handMt + line.craneMt);
            rows.add(_DesktopRowSpec(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${line.materialName.toUpperCase()} • ${line.size}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ReportStyles.textPrimary,
                          ),
                        ),
                        Text(
                          '${df.format(line.dateTime.toLocal())} • ${line.location}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ReportStyles.captionStyle,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Text(
                      '${line.direction} · ${line.methodLabel}',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: line.isNotSpecified
                            ? ReportStyles.textMuted
                            : (line.direction == 'IN'
                                ? ReportStyles.inwardGreen
                                : ReportStyles.textPrimary),
                      ),
                    ),
                  ),
                  _numCell(
                    narrowNumCol,
                    formatDisplayMT(mt, unsigned: true, includeUnit: false),
                    color: ReportStyles.textSecondary,
                    isZero: ReportStyles.isZeroMT(mt),
                  ),
                  _numCell(
                    narrowNumCol,
                    line.isNotSpecified
                        ? '—'
                        : LoadingRates.formatRupees(line.totalCharge),
                    color: ReportStyles.textPrimary,
                    isZero: line.isNotSpecified ||
                        ReportStyles.isZeroRupees(line.totalCharge),
                    fontWeight: FontWeight.w600,
                  ),
                ],
              ),
            ));
          }
          return _DesktopTableSpec(
            headerRow: Row(
              children: [
                const Expanded(
                  child:
                      Text('Material & Size', style: ReportStyles.captionStyle),
                ),
                const SizedBox(
                  width: 110,
                  child: Text(
                    'Flow / Method',
                    textAlign: TextAlign.right,
                    style: ReportStyles.captionStyle,
                  ),
                ),
                _headerNumCell(narrowNumCol, 'Qty (MT)'),
                _headerNumCell(narrowNumCol, 'Labour (₹)'),
              ],
            ),
            rows: rows,
          );
        }

        // Loading & Labour Summary rows (Inward / Outward / Combined + By Material)
        final normMove = controller.loadingFlowMode.trim().toLowerCase();
        void addBreakdownRow(String title, LoadingMethodBreakdown b) {
          rows.add(_DesktopRowSpec(
            backgroundColor: const Color(0xFFFAFAFC),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: ReportStyles.textPrimary,
                    ),
                  ),
                ),
                _numCell(
                  wideNumCol,
                  LoadingRates.formatRupees(b.handCharge),
                  color: ReportStyles.handWarning,
                  isZero: ReportStyles.isZeroRupees(b.handCharge),
                ),
                _numCell(
                  wideNumCol,
                  LoadingRates.formatRupees(b.craneCharge),
                  color: ReportStyles.inwardGreen,
                  isZero: ReportStyles.isZeroRupees(b.craneCharge),
                ),
                _numCell(
                  wideNumCol,
                  LoadingRates.formatRupees(b.totalCharge),
                  color: ReportStyles.textPrimary,
                  isZero: ReportStyles.isZeroRupees(b.totalCharge),
                  fontWeight: FontWeight.w700,
                ),
              ],
            ),
          ));
        }

        if (normMove == 'all' || normMove == 'inward') {
          addBreakdownRow('Material Inward (Unloading)', res.inward);
        }
        if (normMove == 'all' || normMove == 'outward') {
          addBreakdownRow('Material Outward (Loading)', res.outward);
        }
        if (normMove == 'all') {
          addBreakdownRow('Combined', res.combined);
        }
        if (res.notSpecifiedCount > 0) {
          rows.add(_DesktopRowSpec(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Not specified',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: ReportStyles.textSecondary,
                        ),
                      ),
                      Text(
                        '${res.notSpecifiedCount} entries have no loading method and are not charged.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ReportStyles.captionStyle,
                      ),
                    ],
                  ),
                ),
                _numCell(
                  wideNumCol,
                  formatDisplayMT(res.notSpecifiedMt,
                      unsigned: true, includeUnit: false),
                  color: ReportStyles.textSecondary,
                  isZero: ReportStyles.isZeroMT(res.notSpecifiedMt),
                ),
              ],
            ),
          ));
        }
        for (final mat in res.byMaterial) {
          rows.add(_DesktopRowSpec(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    mat.materialName.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ReportStyles.bodyStyle,
                  ),
                ),
                _numCell(
                  wideNumCol,
                  '${formatDisplayMT(mat.handMt, unsigned: true, includeUnit: false)} · ${LoadingRates.formatRupees(mat.handCharge)}',
                  color: ReportStyles.handWarning,
                  isZero: ReportStyles.isZeroRupees(mat.handCharge),
                ),
                _numCell(
                  wideNumCol,
                  '${formatDisplayMT(mat.craneMt, unsigned: true, includeUnit: false)} · ${LoadingRates.formatRupees(mat.craneCharge)}',
                  color: ReportStyles.inwardGreen,
                  isZero: ReportStyles.isZeroRupees(mat.craneCharge),
                ),
                _numCell(
                  wideNumCol,
                  LoadingRates.formatRupees(mat.totalCharge),
                  color: ReportStyles.textPrimary,
                  isZero: ReportStyles.isZeroRupees(mat.totalCharge),
                  fontWeight: FontWeight.w600,
                ),
              ],
            ),
          ));
        }
        return _DesktopTableSpec(
          headerRow: Row(
            children: [
              const Expanded(
                child:
                    Text('Group / Material', style: ReportStyles.captionStyle),
              ),
              _headerNumCell(wideNumCol, 'Hand'),
              _headerNumCell(wideNumCol, 'Crane'),
              _headerNumCell(wideNumCol, 'Total (₹)'),
            ],
          ),
          rows: rows,
        );

      default:
        return null;
    }
  }

  Widget _headerNumCell(double width, String label) {
    return SizedBox(
      width: width,
      child: Text(
        label,
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ReportStyles.captionStyle,
      ),
    );
  }

  Widget _numCell(
    double width,
    String text, {
    required Color color,
    bool isZero = false,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ReportStyles.figure(
          color: color,
          isZero: isZero,
          fontSize: 13.5,
          fontWeight: fontWeight,
        ),
      ),
    );
  }
}

class _SlashSafeFocusAction extends Action<_FocusSearchIntent> {
  final FocusNode searchFocusNode;
  final VoidCallback onFocus;

  _SlashSafeFocusAction({
    required this.searchFocusNode,
    required this.onFocus,
  });

  @override
  bool isEnabled(_FocusSearchIntent intent) {
    if (HardwareKeyboard.instance
        .isLogicalKeyPressed(LogicalKeyboardKey.slash)) {
      final BuildContext? focusCtx =
          FocusManager.instance.primaryFocus?.context;
      if (focusCtx != null &&
          (focusCtx.widget is EditableText ||
              focusCtx.findAncestorStateOfType<EditableTextState>() != null)) {
        return false;
      }
    }
    return true;
  }

  @override
  Object? invoke(_FocusSearchIntent intent) {
    onFocus();
    return null;
  }
}

class _DesktopTableSpec {
  final Widget headerRow;
  final List<_DesktopRowSpec> rows;
  final String? emptyMessage;
  final IconData emptyIcon;
  final VoidCallback? onRetry;

  const _DesktopTableSpec({
    required this.headerRow,
    required this.rows,
  })  : emptyMessage = null,
        emptyIcon = Icons.inbox_outlined,
        onRetry = null;

  const _DesktopTableSpec.empty({
    required String message,
    required IconData icon,
    this.onRetry,
  })  : headerRow = const SizedBox.shrink(),
        rows = const [],
        emptyMessage = message,
        emptyIcon = icon;
}

class _DesktopRowSpec {
  final Key? rowKey;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final Widget child;

  const _DesktopRowSpec({
    this.rowKey,
    this.backgroundColor,
    this.onTap,
    required this.child,
  });
}

class _HoverTableRow extends StatefulWidget {
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final Widget child;

  const _HoverTableRow({
    super.key,
    this.backgroundColor,
    this.onTap,
    required this.child,
  });

  @override
  State<_HoverTableRow> createState() => _HoverTableRowState();
}

class _HoverTableRowState extends State<_HoverTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color bg = _hovered
        ? ReportStyles.trackBg
        : (widget.backgroundColor ?? ReportStyles.surface);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: Material(
        color: bg,
        child: InkWell(
          onTap: widget.onTap,
          hoverColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
