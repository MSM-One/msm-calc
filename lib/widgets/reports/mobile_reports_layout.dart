import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../constants/loading_rates.dart';
import '../../models/report_models.dart';
import '../../providers/reports_controller.dart';
import '../../screens/reports/loading_labour_screen.dart';
import '../../screens/reports/stock_ledger_screen.dart';
import '../../screens/reports/todays_summary_screen.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import 'enterprise_low_stock_table.dart';
import 'enterprise_stock_movement_table.dart';
import 'report_filters_panel.dart';
import 'report_styles.dart';
import 'reports_sub_tab_bar.dart';
import 'stock_reports_kpi_banner.dart';

/// Responsive mobile & tablet (< 960px) Stock & Inventory Reports layout.
/// Tablets 600–959px center content within [maxWidth: 720].
///
/// Uses a single [CustomScrollView] inside [RefreshIndicator] with a constant
/// 56dp pinned search/filter header and a non-sliver 40dp compact KPI strip
/// overlay driven by [ValueNotifier] with 16dp hysteresis.
class MobileReportsLayout extends StatefulWidget {
  const MobileReportsLayout({super.key});

  @override
  State<MobileReportsLayout> createState() => _MobileReportsLayoutState();
}

class _MobileReportsLayoutState extends State<MobileReportsLayout> {
  static const double _pinnedHeaderHeight = 56.0;
  static const double _compactStripHeight = 40.0;
  static const double _hysteresisPx = 16.0;
  static const double _tabletMaxWidth = 720.0;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _stackKey = GlobalKey(debugLabel: 'mobile_reports_stack');
  final GlobalKey _pinnedHeaderKey =
      GlobalKey(debugLabel: 'mobile_pinned_search_header');
  final GlobalKey _kpiCardKey = GlobalKey(debugLabel: 'mobile_full_kpi_card');

  final ValueNotifier<double> _headerTopNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _showCompactKpiNotifier =
      ValueNotifier<bool>(false);

  bool _postFrameScheduled = false;
  double? _lastWidth;
  double? _lastTextScale;
  String? _lastTabId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollChanged);
    _schedulePostFrameMeasure();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedulePostFrameMeasure();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _headerTopNotifier.dispose();
    _showCompactKpiNotifier.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    _measureAndSyncOverlay();
    _schedulePostFrameMeasure();
  }

  void _schedulePostFrameMeasure() {
    if (_postFrameScheduled) return;
    _postFrameScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _postFrameScheduled = false;
      if (!mounted) return;
      _measureAndSyncOverlay();
    });
  }

  void _measureAndSyncOverlay() {
    if (!mounted || !_scrollController.hasClients) return;

    final stackCtx = _stackKey.currentContext;
    final headerCtx = _pinnedHeaderKey.currentContext;
    if (stackCtx == null || headerCtx == null) return;

    final stackObj = stackCtx.findRenderObject();
    final headerObj = headerCtx.findRenderObject();
    if (stackObj is! RenderBox ||
        headerObj is! RenderBox ||
        !stackObj.attached ||
        !headerObj.attached) {
      return;
    }

    final double stackTop = stackObj.localToGlobal(Offset.zero).dy;
    final double headerTopGlobal = headerObj.localToGlobal(Offset.zero).dy;
    final double relativeHeaderTop =
        (headerTopGlobal - stackTop).clamp(0.0, 200.0);

    if ((_headerTopNotifier.value - relativeHeaderTop).abs() > 0.25) {
      _headerTopNotifier.value = relativeHeaderTop;
    }

    final double offset = _scrollController.offset;
    if (offset <= 0.5) {
      if (_showCompactKpiNotifier.value) {
        _showCompactKpiNotifier.value = false;
      }
      return;
    }

    final kpiCtx = _kpiCardKey.currentContext;
    final kpiObj = kpiCtx?.findRenderObject();
    if (kpiObj is RenderBox && kpiObj.attached) {
      final double kpiBottomGlobal =
          kpiObj.localToGlobal(Offset(0, kpiObj.size.height)).dy;
      final double pinnedBottomGlobal = headerTopGlobal + _pinnedHeaderHeight;
      final double gapBelowHeader = kpiBottomGlobal - pinnedBottomGlobal;

      if (!_showCompactKpiNotifier.value && gapBelowHeader <= 0.0) {
        _showCompactKpiNotifier.value = true;
      } else if (_showCompactKpiNotifier.value &&
          gapBelowHeader >= _hysteresisPx) {
        _showCompactKpiNotifier.value = false;
      }
    } else if (offset > _pinnedHeaderHeight) {
      // KPI card has scrolled past the viewport cacheExtent while offset > 0.
      if (!_showCompactKpiNotifier.value) {
        _showCompactKpiNotifier.value = true;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReportsController>();
    final double textScale = MediaQuery.textScalerOf(context).scale(1.0);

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

    return Scaffold(
      backgroundColor: ReportStyles.pageBg,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double width = constraints.maxWidth;
            final double tabletSidePad =
                width > _tabletMaxWidth ? (width - _tabletMaxWidth) / 2 : 0.0;
            final double contentPad = tabletSidePad + 12.0;

            if (_lastWidth != width ||
                _lastTextScale != textScale ||
                _lastTabId != controller.activeTabId) {
              _lastWidth = width;
              _lastTextScale = textScale;
              _lastTabId = controller.activeTabId;
              _schedulePostFrameMeasure();
            }

            return Stack(
              key: _stackKey,
              children: [
                RefreshIndicator(
                  color: ReportStyles.brandRed,
                  onRefresh: () => controller.loadReports(forceRefresh: true),
                  child: CustomScrollView(
                    key: PageStorageKey(
                        'mobile_reports_scroll_${controller.activeTabId}'),
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      _buildSliverAppBar(context, controller),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _MobilePinnedSearchHeaderDelegate(
                          headerKey: _pinnedHeaderKey,
                          horizontalPadding: contentPad,
                          searchController: controller.searchController,
                          onSearchChanged: controller.onSearchChanged,
                          onClearSearch: controller.clearSearch,
                          activeFilterCount: controller.activeFilterCount,
                          onOpenFilters: () =>
                              _openFiltersSheet(context, controller),
                        ),
                      ),
                      SliverPadding(
                        padding:
                            EdgeInsets.fromLTRB(contentPad, 8, contentPad, 8),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ReportsSubTabBar(
                                activeTabId: controller.activeTabId,
                                tabs: controller.availableTabs,
                                onTabSelected: controller.selectTab,
                              ),
                              const SizedBox(height: 8),
                              _buildMetadataChipsRow(context, controller),
                              if (controller.activeTabId == 'today' ||
                                  controller.activeTabId == 'loading') ...[
                                const SizedBox(height: 8),
                                _buildFlowSegmentedControl(controller),
                              ],
                              if (!controller.isLoading &&
                                  (controller.loadError == null ||
                                      controller.activeTabId == 'ledger' ||
                                      controller.activeTabId == 'loading')) ...[
                                const SizedBox(height: 8),
                                KeyedSubtree(
                                  key: _kpiCardKey,
                                  child: _buildFullKpiCard(
                                    context: context,
                                    controller: controller,
                                    todayComputed: todayComputed,
                                    movementComputed: movementComputed,
                                    lowStockComputed: lowStockComputed,
                                    loadingResult: loadingResult,
                                    totalNonMoving: totalNonMoving,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          contentPad,
                          0,
                          contentPad,
                          24 + MediaQuery.paddingOf(context).bottom,
                        ),
                        sliver: _buildBodySliver(
                          context: context,
                          controller: controller,
                          todayComputed: todayComputed,
                          movementComputed: movementComputed,
                          lowStockComputed: lowStockComputed,
                          loadingResult: loadingResult,
                        ),
                      ),
                    ],
                  ),
                ),
                // Non-sliver 40dp compact KPI strip overlay positioned strictly below
                // the constant 56dp pinned search header without shifting scroll items.
                ValueListenableBuilder<double>(
                  valueListenable: _headerTopNotifier,
                  builder: (context, headerTop, _) {
                    return ValueListenableBuilder<bool>(
                      valueListenable: _showCompactKpiNotifier,
                      builder: (context, showStrip, _) {
                        return Positioned(
                          top: headerTop + _pinnedHeaderHeight,
                          left: 0,
                          right: 0,
                          height: _compactStripHeight,
                          child: IgnorePointer(
                            ignoring: !showStrip,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 140),
                              opacity: showStrip ? 1.0 : 0.0,
                              child: _buildCompactKpiStrip(
                                contentPad: contentPad,
                                controller: controller,
                                todayComputed: todayComputed,
                                movementComputed: movementComputed,
                                lowStockComputed: lowStockComputed,
                                loadingResult: loadingResult,
                                totalNonMoving: totalNonMoving,
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSliverAppBar(
    BuildContext context,
    ReportsController controller,
  ) {
    final bool isBusy = controller.isPdfExporting || controller.isCsvExporting;

    return SliverAppBar(
      floating: true,
      snap: true,
      pinned: false,
      backgroundColor: ReportStyles.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: Semantics(
        button: true,
        label: 'Back to Dashboard',
        child: IconButton(
          constraints: const BoxConstraints(
            minWidth: ReportStyles.minTouchTarget,
            minHeight: ReportStyles.minTouchTarget,
          ),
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
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        Semantics(
          button: true,
          label: 'Refresh Reports',
          child: IconButton(
            constraints: const BoxConstraints(
              minWidth: ReportStyles.minTouchTarget,
              minHeight: ReportStyles.minTouchTarget,
            ),
            icon: const Icon(
              Icons.refresh_rounded,
              color: ReportStyles.textPrimary,
              size: 22,
            ),
            tooltip: 'Refresh Reports',
            onPressed: () => controller.loadReports(forceRefresh: true),
          ),
        ),
        Semantics(
          button: true,
          label: 'Export Report',
          child: PopupMenuButton<String>(
            tooltip: 'Export PDF',
            enabled: !isBusy,
            icon: isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ReportStyles.textPrimary,
                    ),
                  )
                : const Icon(
                    Icons.ios_share_rounded,
                    color: ReportStyles.textPrimary,
                    size: 22,
                  ),
            onSelected: (value) {
              if (value == 'pdf') {
                controller.handleExportPdf(context);
              } else if (value == 'csv') {
                controller.handleExportCsv(context);
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem<String>(
                value: 'pdf',
                child: Row(
                  children: [
                    Icon(Icons.picture_as_pdf_outlined,
                        size: 18, color: ReportStyles.textPrimary),
                    SizedBox(width: 10),
                    Text('Export PDF'),
                  ],
                ),
              ),
              if (controller.supportsCsvForActiveTab)
                const PopupMenuItem<String>(
                  value: 'csv',
                  child: Row(
                    children: [
                      Icon(Icons.table_chart_outlined,
                          size: 18, color: ReportStyles.textPrimary),
                      SizedBox(width: 10),
                      Text('Export CSV'),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: ReportStyles.border),
      ),
    );
  }

  Widget _buildMetadataChipsRow(
    BuildContext context,
    ReportsController controller,
  ) {
    final bool showDate = controller.showDateFilterForActiveTab;
    final bool showView = controller.showViewToggleForActiveTab;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (showDate)
          _metadataChip(
            icon: Icons.calendar_today_rounded,
            label: controller.formattedDateLabel,
            onTap: () => _openFiltersSheet(context, controller),
          ),
        _metadataChip(
          icon: Icons.location_on_outlined,
          label: controller.locationDisplayLabel,
          onTap: () => _openFiltersSheet(context, controller),
        ),
        if (showView)
          _metadataChip(
            icon: controller.activeTabDetailedMode
                ? Icons.view_list_rounded
                : Icons.view_agenda_outlined,
            label: controller.activeTabDetailedMode ? 'Detailed' : 'Summary',
            onTap: () =>
                controller.setViewDetailed(!controller.activeTabDetailedMode),
          ),
      ],
    );
  }

  Widget _metadataChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: ReportStyles.surface,
      borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        child: Container(
          constraints:
              const BoxConstraints(minHeight: ReportStyles.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            border: Border.all(color: ReportStyles.border, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: ReportStyles.textSecondary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ReportStyles.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFlowSegmentedControl(ReportsController controller) {
    final bool isLoadingTab = controller.activeTabId == 'loading';
    final List<String> options = isLoadingTab
        ? const ['All', 'Inward', 'Outward']
        : const ['Inward', 'Outward', 'Net Qty'];
    final String selected = isLoadingTab
        ? controller.loadingFlowMode
        : controller.todaySummaryFlowMode;

    return SegmentedButton<String>(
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
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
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
        minimumSize: WidgetStateProperty.all(
          const Size(0, ReportStyles.minTouchTarget),
        ),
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
    );
  }

  Widget _buildFullKpiCard({
    required BuildContext context,
    required ReportsController controller,
    TodaySummaryComputedData? todayComputed,
    StockMovementComputedData? movementComputed,
    LowStockComputedData? lowStockComputed,
    LoadingLabourResult? loadingResult,
    required double totalNonMoving,
  }) {
    switch (controller.activeTabId) {
      case 'today':
        final computed = todayComputed!;
        final bool isSummary = controller.todaySummaryTabMode == 'Summary';
        return Container(
          key: const Key('today_total_qty_bottom_bar'),
          child: ReportStyles.kpiHeader(
            label: computed.kpiLabel,
            valueText: formatDisplayMT(
              computed.totalQty,
              unsigned: computed.isUnsignedFlow,
              includeUnit: false,
            ),
            countLabel: computed.headerCountLabel(isSummaryMode: isSummary),
            onInfoTap: () => TodaySummaryTab.showColorCodingSheet(context),
            valueColor: computed.kpiColor,
            isZero: ReportStyles.isZeroMT(computed.totalQty),
            margin: EdgeInsets.zero,
          ),
        );

      case 'movement':
        final computed = movementComputed!;
        return Container(
          key: const Key('stock_movement_total_qty_bottom_bar'),
          child: ReportStyles.kpiHeader(
            label: 'Total Closing Stock (MT)',
            valueText:
                formatDisplayMT(computed.grandClosing, includeUnit: false),
            countLabel: computed.headerCountLabel(
                isDetailed: controller.isDetailedView),
            onInfoTap: () =>
                EnterpriseStockMovementTable.showColorLegend(context),
            valueColor: isNegativeDisplayMT(computed.grandClosing)
                ? ReportStyles.outwardRed
                : ReportStyles.inwardGreen,
            isZero: ReportStyles.isZeroMT(computed.grandClosing),
            margin: EdgeInsets.zero,
          ),
        );

      case 'ledger':
        final double closing = controller.ledgerClosingTotal;
        final int skus = controller.ledgerSkuCount;
        final int cats = controller.ledgerCategoryCount;
        final String countLabel =
            '$skus ${skus == 1 ? 'SKU' : 'SKUs'} · $cats ${cats == 1 ? 'category' : 'categories'}';
        return Container(
          key: const Key('stock_ledger_total_qty_bottom_bar'),
          child: ReportStyles.kpiHeader(
            label: 'Total Closing Stock (MT)',
            valueText: formatDisplayMT(closing, includeUnit: false),
            countLabel: countLabel,
            valueColor: isNegativeDisplayMT(closing)
                ? ReportStyles.outwardRed
                : ReportStyles.inwardGreen,
            isZero: ReportStyles.isZeroMT(closing),
            margin: EdgeInsets.zero,
          ),
        );

      case 'low':
        final computed = lowStockComputed!;
        return Container(
          key: const Key('low_stock_total_qty_bottom_bar'),
          child: ReportStyles.kpiHeader(
            label: 'Total Low Stock (MT)',
            valueText: formatDisplayMT(computed.grandTotal, includeUnit: false),
            countLabel:
                '${computed.totalItems} ${computed.totalItems == 1 ? 'item' : 'items'} · ${computed.groups.length} ${computed.groups.length == 1 ? 'category' : 'categories'}',
            valueColor: ReportStyles.outwardRed,
            isZero: ReportStyles.isZeroMT(computed.grandTotal),
            margin: EdgeInsets.zero,
          ),
        );

      case 'nonmoving':
        final count = controller.filteredDeadStock.length;
        return Container(
          key: const Key('non_moving_total_qty_bottom_bar'),
          child: ReportStyles.kpiHeader(
            label: 'Total Non-Moving (MT)',
            valueText: formatDisplayMT(totalNonMoving, includeUnit: false),
            countLabel: '$count ${count == 1 ? 'item' : 'items'}',
            valueColor: ReportStyles.handWarning,
            isZero: ReportStyles.isZeroMT(totalNonMoving),
            margin: EdgeInsets.zero,
          ),
        );

      case 'loading':
        final res = loadingResult ?? controller.computeLoadingResult();
        return Container(
          key: const Key('loading_labour_total_qty_bottom_bar'),
          child: StockReportsKpiBanner.loadingLabour(result: res),
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCompactKpiStrip({
    required double contentPad,
    required ReportsController controller,
    TodaySummaryComputedData? todayComputed,
    StockMovementComputedData? movementComputed,
    LowStockComputedData? lowStockComputed,
    LoadingLabourResult? loadingResult,
    required double totalNonMoving,
  }) {
    String label = '';
    String valueText = '';
    String countText = '';
    Color valueColor = ReportStyles.textPrimary;

    switch (controller.activeTabId) {
      case 'today':
        final c = todayComputed!;
        label = c.flow == TransactionFlowFilter.inward
            ? 'Inward (MT)'
            : (c.flow == TransactionFlowFilter.outward
                ? 'Outward (MT)'
                : 'Net Qty (MT)');
        valueText = formatDisplayMT(c.totalQty,
            unsigned: c.isUnsignedFlow, includeUnit: false);
        countText = '${c.skuCount} SKUs';
        valueColor = ReportStyles.isZeroMT(c.totalQty)
            ? ReportStyles.zeroMuted
            : c.kpiColor;
        break;
      case 'movement':
        final c = movementComputed!;
        label = 'Closing (MT)';
        valueText = formatDisplayMT(c.grandClosing, includeUnit: false);
        countText = '${c.totalVisibleRows} SKUs';
        valueColor = ReportStyles.isZeroMT(c.grandClosing)
            ? ReportStyles.zeroMuted
            : (isNegativeDisplayMT(c.grandClosing)
                ? ReportStyles.outwardRed
                : ReportStyles.inwardGreen);
        break;
      case 'ledger':
        label = 'Closing (MT)';
        valueText =
            formatDisplayMT(controller.ledgerClosingTotal, includeUnit: false);
        countText = '${controller.ledgerSkuCount} SKUs';
        valueColor = ReportStyles.isZeroMT(controller.ledgerClosingTotal)
            ? ReportStyles.zeroMuted
            : (isNegativeDisplayMT(controller.ledgerClosingTotal)
                ? ReportStyles.outwardRed
                : ReportStyles.inwardGreen);
        break;
      case 'low':
        final c = lowStockComputed!;
        label = 'Low Stock (MT)';
        valueText = formatDisplayMT(c.grandTotal, includeUnit: false);
        countText = '${c.totalItems} items';
        valueColor = ReportStyles.isZeroMT(c.grandTotal)
            ? ReportStyles.zeroMuted
            : ReportStyles.outwardRed;
        break;
      case 'nonmoving':
        label = 'Non-Moving (MT)';
        valueText = formatDisplayMT(totalNonMoving, includeUnit: false);
        countText = '${controller.filteredDeadStock.length} items';
        valueColor = ReportStyles.isZeroMT(totalNonMoving)
            ? ReportStyles.zeroMuted
            : ReportStyles.handWarning;
        break;
      case 'loading':
        final r = loadingResult ?? controller.computeLoadingResult();
        label = 'Total Labour';
        valueText = LoadingRates.formatRupees(r.combined.totalCharge);
        countText = '${r.lines.length} entries';
        valueColor = ReportStyles.textPrimary;
        break;
    }

    return Container(
      key: const Key('mobile_compact_kpi_strip'),
      height: _compactStripHeight,
      padding: EdgeInsets.symmetric(horizontal: contentPad),
      decoration: const BoxDecoration(
        color: ReportStyles.surface,
        border: Border(
          bottom: BorderSide(color: ReportStyles.border, width: 1),
        ),
        boxShadow: ReportStyles.cardShadow,
      ),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ReportStyles.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            valueText,
            style: ReportStyles.figure(
              color: valueColor,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '· $countText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: ReportStyles.zeroMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBodySliver({
    required BuildContext context,
    required ReportsController controller,
    TodaySummaryComputedData? todayComputed,
    StockMovementComputedData? movementComputed,
    LowStockComputedData? lowStockComputed,
    LoadingLabourResult? loadingResult,
  }) {
    if (controller.isLoading && controller.activeTabId != 'ledger') {
      return ReportStyles.skeletonSliver();
    }

    if (controller.loadError != null && controller.activeTabId != 'ledger') {
      return SliverToBoxAdapter(
        child: ReportStyles.emptyCard(
          message: controller.loadError!,
          icon: Icons.error_outline_rounded,
          onRetry: () => controller.loadReports(forceRefresh: true),
        ),
      );
    }

    switch (controller.activeTabId) {
      case 'today':
        if (controller.filteredDailyMovement.isEmpty ||
            todayComputed == null ||
            todayComputed.allCategories.isEmpty) {
          return SliverToBoxAdapter(
            child: ReportStyles.emptyCard(
              message: 'No stock movement for this period',
              icon: Icons.analytics_outlined,
              onRetry: () => controller.loadReports(forceRefresh: true),
            ),
          );
        }
        final bool isSummary = controller.todaySummaryTabMode == 'Summary';
        final String emptyFlowMsg =
            todayComputed.flow == TransactionFlowFilter.inward
                ? 'No inward stock movements recorded on this date.'
                : (todayComputed.flow == TransactionFlowFilter.outward
                    ? 'No outward stock movements recorded on this date.'
                    : 'No stock movements recorded on this date.');
        return TodaySummaryTab.buildMobileSliverList(
          computed: todayComputed,
          isSummaryMode: isSummary,
          activeOnly: controller.showActiveOnly,
          hideZeroRows: controller.hideZeroRows,
          expandedSummaryCategories: controller.expandedSummaryCategories,
          collapsedDetailedCategories:
              controller.collapsedDetailedSummaryCategories,
          onCategoryToggle: isSummary
              ? controller.toggleSummaryCategory
              : controller.toggleDetailedSummaryCategory,
          emptyFlowWidget: ReportStyles.emptyCard(
            message: emptyFlowMsg,
            icon: Icons.swap_vert_rounded,
          ),
        );

      case 'movement':
        if (controller.filteredGroupedReport.isEmpty ||
            movementComputed == null ||
            movementComputed.categories.isEmpty) {
          return SliverToBoxAdapter(
            child: ReportStyles.emptyCard(
              message: 'No stock movement for this period',
              icon: Icons.analytics_outlined,
              onRetry: () => controller.loadReports(forceRefresh: true),
            ),
          );
        }
        return EnterpriseStockMovementTable.buildMobileSliverList(
          computed: movementComputed,
          isDetailed: controller.isDetailedView,
          activeOnly: controller.showActiveOnly,
          expandedCategories: controller.expandedMovementCategories,
          onCategoryToggle: controller.toggleMovementCategory,
          emptyWidget: ReportStyles.emptyCard(
            message: 'No stock movement for this period',
            icon: Icons.analytics_outlined,
            onRetry: () => controller.loadReports(forceRefresh: true),
          ),
        );

      case 'ledger':
        return StockLedgerScreen(
          isLoading: controller.isLoading,
          isDesktop: false,
          searchQuery: controller.searchQuery,
          startDate: controller.startDate,
          endDate: controller.endDate,
          locationFilter: controller.locationFilter,
          refreshTrigger: controller.ledgerRefreshTrigger,
          embedded: true,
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
        );

      case 'low':
        if (controller.filteredLowStock.isEmpty || lowStockComputed == null) {
          return SliverToBoxAdapter(
            child: ReportStyles.emptyCard(
              message: 'All items well stocked — no alerts in this period',
              icon: Icons.analytics_outlined,
              onRetry: () => controller.loadReports(forceRefresh: true),
            ),
          );
        }
        return EnterpriseLowStockTable.buildMobileSliverList(
          computed: lowStockComputed,
          isDetailed: controller.isDetailedView,
          expandedCategories: controller.expandedLowStockCategories,
          onCategoryToggle: controller.toggleLowStockCategory,
          locationFilter: controller.locationFilter,
          onExportCategoryPdf: (cat, items) =>
              controller.exportCategoryLowStockPdf(context, cat, items),
          categoryDownloading: controller.categoryDownloading,
          emptyWidget: ReportStyles.emptyCard(
            message: 'All items well stocked — no alerts in this period',
            icon: Icons.analytics_outlined,
          ),
        );

      case 'nonmoving':
        final deadStock = controller.filteredDeadStock;
        if (deadStock.isEmpty) {
          return SliverToBoxAdapter(
            child: ReportStyles.emptyCard(
              message:
                  'No non-moving items found for this period and location.',
              icon: Icons.hourglass_empty_rounded,
            ),
          );
        }
        final df = DateFormat('dd MMM yyyy');
        return SliverList.builder(
          itemCount: deadStock.length,
          itemBuilder: (context, index) =>
              _buildNonMovingCard(deadStock[index], df),
        );

      case 'loading':
        return LoadingLabourTab.buildMobileSliverList(
          result: loadingResult ?? controller.computeLoadingResult(),
          isDetailed: controller.loadingDetailedView,
          movementFilter: controller.loadingFlowMode,
        );

      default:
        return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
  }

  Widget _buildNonMovingCard(DeadStockEntry item, DateFormat df) {
    final bool qtyZero = ReportStyles.isZeroMT(item.currentQty);
    final bool qtyNeg = isNegativeDisplayMT(item.currentQty);
    return ReportStyles.card(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: ReportStyles.trackBg,
              borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            ),
            child: const Icon(
              Icons.hourglass_empty_rounded,
              size: 18,
              color: ReportStyles.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.itemName} - ${item.size}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ReportStyles.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Category: ${item.category} • Inactive for ${item.daysSinceLastMovement} days',
                  style: ReportStyles.captionStyle,
                ),
                if (item.lastMovementDate != null)
                  Text(
                    'Last moved: ${df.format(item.lastMovementDate!)}',
                    style: ReportStyles.captionStyle,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatDisplayMT(item.currentQty, includeUnit: false),
                style: ReportStyles.figure(
                  color: qtyNeg
                      ? ReportStyles.outwardRed
                      : ReportStyles.textPrimary,
                  isZero: qtyZero,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              const Text('Qty (MT)', style: ReportStyles.captionStyle),
            ],
          ),
        ],
      ),
    );
  }

  void _openFiltersSheet(BuildContext context, ReportsController controller) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ReportStyles.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Report Filters',
                  style: ReportStyles.cardTitleStyle,
                ),
                const SizedBox(height: 12),
                ReportFiltersPanel(
                  isStaged: true,
                  locationFilter: controller.locationFilter,
                  selectedDatePreset: controller.selectedDatePreset,
                  startDate: controller.startDate,
                  endDate: controller.endDate,
                  showDateFilter: controller.showDateFilterForActiveTab,
                  showViewToggle: controller.showViewToggleForActiveTab,
                  isDetailedView: controller.activeTabDetailedMode,
                  showHideZeroRows: controller.showHideZeroOptionForActiveTab,
                  hideZeroRows: controller.hideZeroRows,
                  onPickCustomDateRange: (pickerCtx, range) => controller
                      .pickCustomDateRange(pickerCtx, initialRange: range),
                  onReset: () {
                    controller.resetFilters();
                  },
                  onApply: ({
                    required String location,
                    required String datePreset,
                    DateTimeRange? customRange,
                    bool? isDetailed,
                    bool? hideZeroRows,
                  }) {
                    Navigator.of(ctx).pop();
                    controller.applyFilters(
                      location: location,
                      datePreset: datePreset,
                      customRange: customRange,
                      isDetailed: isDetailed,
                      hideZeroRows: hideZeroRows,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobilePinnedSearchHeaderDelegate extends SliverPersistentHeaderDelegate {
  final GlobalKey headerKey;
  final double horizontalPadding;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final int activeFilterCount;
  final VoidCallback onOpenFilters;

  const _MobilePinnedSearchHeaderDelegate({
    required this.headerKey,
    required this.horizontalPadding,
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.activeFilterCount,
    required this.onOpenFilters,
  });

  @override
  double get minExtent => 56.0;

  @override
  double get maxExtent => 56.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final String filterLabel =
        activeFilterCount > 0 ? 'Filters •$activeFilterCount' : 'Filters';

    return Container(
      key: headerKey,
      height: 56.0,
      decoration: const BoxDecoration(
        color: ReportStyles.surface,
        border: Border(
          bottom: BorderSide(color: ReportStyles.border, width: 1),
        ),
      ),
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: searchController,
              builder: (context, value, _) {
                return ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: 40, maxHeight: 48),
                  child: TextField(
                    controller: searchController,
                    onChanged: onSearchChanged,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: ReportStyles.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search items, sizes...',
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
                              onPressed: onClearSearch,
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: ReportStyles.trackBg,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(ReportStyles.controlRadius),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Report Filters',
            child: OutlinedButton.icon(
              onPressed: onOpenFilters,
              style: OutlinedButton.styleFrom(
                foregroundColor: activeFilterCount > 0
                    ? Colors.white
                    : ReportStyles.textPrimary,
                backgroundColor: activeFilterCount > 0
                    ? ReportStyles.activeControl
                    : ReportStyles.surface,
                side: BorderSide(
                  color: activeFilterCount > 0
                      ? ReportStyles.activeControl
                      : ReportStyles.border,
                ),
                minimumSize: const Size(0, 48),
                maximumSize: const Size(double.infinity, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(ReportStyles.controlRadius),
                ),
              ),
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: Text(
                filterLabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _MobilePinnedSearchHeaderDelegate oldDelegate) {
    return headerKey != oldDelegate.headerKey ||
        horizontalPadding != oldDelegate.horizontalPadding ||
        searchController != oldDelegate.searchController ||
        activeFilterCount != oldDelegate.activeFilterCount;
  }
}
