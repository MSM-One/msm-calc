import 'package:flutter/material.dart';
import '../../models/report_models.dart';
import '../../services/data_repository.dart';
import '../../utils/formatters.dart';
import '../../utils/item_order_util.dart';
import '../../utils/sorting_utils.dart';
import '../../widgets/reports/enterprise_stock_movement_table.dart';
import '../../widgets/reports/report_bottom_action_bar.dart';
import '../../widgets/reports/report_styles.dart';

enum TransactionFlowFilter { inward, outward, net }

/// Enterprise Data Models for Today's Summary Split View
class _TodaySizeRowData {
  final int index;
  final String itemName;
  final String sizeLabel;
  final double opening;
  final double inward;
  final double outward;
  final double closing;
  final double net;

  _TodaySizeRowData({
    required this.index,
    required this.itemName,
    required this.sizeLabel,
    required this.opening,
    required this.inward,
    required this.outward,
    required this.closing,
    required this.net,
  });

  double? get inwardMT => inward;
  double? get outwardMT => outward;

  bool get hasMovement =>
      opening.abs() > 0.0001 ||
      inward.abs() > 0.0001 ||
      outward.abs() > 0.0001 ||
      closing.abs() > 0.0001;

  _TodaySizeRowData copyWith({int? index}) {
    return _TodaySizeRowData(
      index: index ?? this.index,
      itemName: itemName,
      sizeLabel: sizeLabel,
      opening: opening,
      inward: inward,
      outward: outward,
      closing: closing,
      net: net,
    );
  }
}

class _CategorySummaryData {
  final String name;
  final double totalOpening;
  final double totalInward;
  final double totalOutward;
  final double totalClosing;
  final double totalNet;
  final List<_TodaySizeRowData> sizes;

  _CategorySummaryData({
    required this.name,
    required this.totalOpening,
    required this.totalInward,
    required this.totalOutward,
    required this.totalClosing,
    required this.totalNet,
    required this.sizes,
  });

  int get activeSizesCount => sizes.where((s) => s.hasMovement).length;
  bool get hasMovement =>
      totalOpening.abs() > 0.0001 ||
      totalInward.abs() > 0.0001 ||
      totalOutward.abs() > 0.0001 ||
      totalClosing.abs() > 0.0001;
}

/// Today's Summary Sub-Report Tab.
/// Modernized into an Enterprise 2-Pane Master-Detail Split View matching "Stock Movement":
/// 1. Desktop Split-View (Width >= 1024px): 300px Left Category Sidebar + Right High-Density Detail Pane.
/// 2. Mobile/Tablet Responsive View (Width < 1024px): High-density collapsible accordion table.
/// 3. Standardized High-Density Grid (38px row height):
///    Columns: [ # | SIZE & SECTION | OPENING | INWARD | OUTWARD | NET / CLOSING ]
class TodaySummaryTab extends StatefulWidget {
  final bool isLoading;
  final List<DailyMovementEntry> filteredDailyMovement;
  final Widget emptyState;
  final ValueChanged<String>? onTabChanged;
  final ValueChanged<String>? onFlowChanged;
  final String dateRangeLabel;
  final String selectedTab;
  final String selectedFlow;
  final Function(String category)? onExportCategoryPdf;
  final VoidCallback? onExportPdf;
  final bool isPdfLoading;
  final Map<String, bool> categoryDownloading;
  final bool activeOnly;

  const TodaySummaryTab({
    super.key,
    required this.isLoading,
    required this.filteredDailyMovement,
    required this.emptyState,
    this.onTabChanged,
    this.onFlowChanged,
    this.dateRangeLabel = 'today',
    this.selectedTab = 'Detailed',
    this.selectedFlow = 'Net Qty',
    this.onExportCategoryPdf,
    this.onExportPdf,
    this.isPdfLoading = false,
    this.categoryDownloading = const {},
    this.activeOnly = true,
  });

  @override
  State<TodaySummaryTab> createState() => _TodaySummaryTabState();
}

class _TodaySummaryTabState extends State<TodaySummaryTab> {
  TransactionFlowFilter _selectedFlow = TransactionFlowFilter.net;

  @override
  void initState() {
    super.initState();
    _syncFlowFilterFromWidget();
  }

  void _syncFlowFilterFromWidget() {
    final flow = widget.selectedFlow.toLowerCase().trim();
    if (flow == 'inward') {
      _selectedFlow = TransactionFlowFilter.inward;
    } else if (flow == 'outward') {
      _selectedFlow = TransactionFlowFilter.outward;
    } else {
      _selectedFlow = TransactionFlowFilter.net;
    }
  }

  @override
  void didUpdateWidget(covariant TodaySummaryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedFlow != widget.selectedFlow) {
      _syncFlowFilterFromWidget();
    }
  }

  List<_TodaySizeRowData> _filterSizesByFlow(List<_TodaySizeRowData> sizes) {
    if (!widget.activeOnly) return sizes;
    switch (_selectedFlow) {
      case TransactionFlowFilter.inward:
        return sizes.where((item) => (item.inwardMT ?? 0.0) > 0.0001).toList();
      case TransactionFlowFilter.outward:
        return sizes.where((item) => (item.outwardMT ?? 0.0) > 0.0001).toList();
      case TransactionFlowFilter.net:
        return sizes.where((item) => item.hasMovement).toList();
    }
  }

  List<_CategorySummaryData> _filterCategoriesByFlow(
      List<_CategorySummaryData> categories) {
    if (!widget.activeOnly) return categories;
    switch (_selectedFlow) {
      case TransactionFlowFilter.inward:
        return categories.where((c) => c.totalInward > 0.0001).toList();
      case TransactionFlowFilter.outward:
        return categories.where((c) => c.totalOutward > 0.0001).toList();
      case TransactionFlowFilter.net:
        return categories.where((c) => c.hasMovement).toList();
    }
  }

  double _getCategoryQty(_CategorySummaryData cat) {
    switch (_selectedFlow) {
      case TransactionFlowFilter.inward:
        return cat.totalInward;
      case TransactionFlowFilter.outward:
        return cat.totalOutward;
      case TransactionFlowFilter.net:
        return cat.totalNet;
    }
  }

  double _getSizeQty(_TodaySizeRowData size) {
    switch (_selectedFlow) {
      case TransactionFlowFilter.inward:
        return size.inward;
      case TransactionFlowFilter.outward:
        return size.outward;
      case TransactionFlowFilter.net:
        return size.net;
    }
  }

  Color _getFlowSemanticColor(double qty) {
    switch (_selectedFlow) {
      case TransactionFlowFilter.inward:
        return ReportStyles.inwardGreen;
      case TransactionFlowFilter.outward:
        return ReportStyles.outwardRed;
      case TransactionFlowFilter.net:
        return isNegativeDisplayMT(qty)
            ? ReportStyles.outwardRed
            : ReportStyles.inwardGreen;
    }
  }

  List<_CategorySummaryData> _processCategories() {
    final Map<String, Map<String, _TodaySizeRowData>> categoryMap = {};

    for (final e in widget.filteredDailyMovement) {
      final rawCat = e.itemName.isNotEmpty
          ? e.itemName
          : (e.category.isNotEmpty ? e.category : 'Other');
      final String categoryName = DataRepository.canonicalizeCategory(rawCat);
      categoryMap.putIfAbsent(categoryName, () => {});

      final sizeKey = e.size;
      if (categoryMap[categoryName]!.containsKey(sizeKey)) {
        final prev = categoryMap[categoryName]![sizeKey]!;
        categoryMap[categoryName]![sizeKey] = _TodaySizeRowData(
          index: 0,
          itemName: e.itemName.isNotEmpty ? e.itemName : prev.itemName,
          sizeLabel: sizeKey,
          opening: prev.opening + e.openingQty,
          inward: prev.inward + e.inQty,
          outward: prev.outward + e.outQty,
          closing: prev.closing + e.closingQty,
          net: (prev.inward + e.inQty) - (prev.outward + e.outQty),
        );
      } else {
        categoryMap[categoryName]![sizeKey] = _TodaySizeRowData(
          index: 0,
          itemName: e.itemName.isNotEmpty ? e.itemName : e.category,
          sizeLabel: sizeKey,
          opening: e.openingQty,
          inward: e.inQty,
          outward: e.outQty,
          closing: e.closingQty,
          net: e.inQty - e.outQty,
        );
      }
    }

    final List<_CategorySummaryData> categories = [];
    categoryMap.forEach((catName, sizeMap) {
      final sortedSizes = sizeMap.values.toList()
        ..sort((a, b) => SortingUtils.compareSizes(a.sizeLabel, b.sizeLabel));

      final reindexedSizes = <_TodaySizeRowData>[];
      for (int i = 0; i < sortedSizes.length; i++) {
        final s = sortedSizes[i];
        reindexedSizes.add(_TodaySizeRowData(
          index: i + 1,
          itemName: s.itemName,
          sizeLabel: s.sizeLabel,
          opening: s.opening,
          inward: s.inward,
          outward: s.outward,
          closing: s.closing,
          net: s.net,
        ));
      }

      final double totalOpen =
          reindexedSizes.fold(0.0, (sum, s) => sum + s.opening);
      final double totalIn =
          reindexedSizes.fold(0.0, (sum, s) => sum + s.inward);
      final double totalOut =
          reindexedSizes.fold(0.0, (sum, s) => sum + s.outward);
      final double totalClosing =
          reindexedSizes.fold(0.0, (sum, s) => sum + s.closing);
      final double totalNet = totalIn - totalOut;

      categories.add(_CategorySummaryData(
        name: catName,
        totalOpening: totalOpen,
        totalInward: totalIn,
        totalOutward: totalOut,
        totalClosing: totalClosing,
        totalNet: totalNet,
        sizes: reindexedSizes,
      ));
    });

    // Strictly sort categories canonically
    categories.sort((a, b) => ItemOrderUtil.compare(a.name, b.name));
    return categories;
  }

  double _computeTotalQty(List<_CategorySummaryData> filteredList) {
    return filteredList.fold<double>(
      0.0,
      (sum, item) => sum + _getCategoryQty(item),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) return ReportStyles.skeletonList();
    if (widget.filteredDailyMovement.isEmpty) return widget.emptyState;

    final categories = _processCategories();
    if (categories.isEmpty) return widget.emptyState;

    final filteredCategories = _filterCategoriesByFlow(categories);
    final double totalQty = _computeTotalQty(filteredCategories);

    return Column(
      children: [
        if (_selectedFlow == TransactionFlowFilter.net) _buildNetQtyLegend(),
        Expanded(
          child: widget.selectedTab == 'Summary'
              ? _buildSummaryCardListView(filteredCategories)
              : _buildDetailedCardListView(filteredCategories),
        ),
        _buildBottomActionBar(totalQty: totalQty),
      ],
    );
  }

  Widget _buildNetQtyLegend() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: ReportStyles.inwardGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          const Flexible(
            child: Text(
              'Green: Net Inward | Red: Net Outward',
              key: Key('net_qty_color_legend'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ReportStyles.captionStyle,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: ReportStyles.outwardRed,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFlowView() {
    final String emptyMsg = _selectedFlow == TransactionFlowFilter.inward
        ? 'No inward stock movements recorded on this date.'
        : (_selectedFlow == TransactionFlowFilter.outward
            ? 'No outward stock movements recorded on this date.'
            : 'No stock movements recorded on this date.');

    return ReportStyles.emptyCard(
      message: emptyMsg,
      icon: Icons.swap_vert_rounded,
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // UNIFIED CARD-BASED SUMMARY VIEW (All Viewports)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildSummaryCardListView(List<_CategorySummaryData> categories) {
    if (categories.isEmpty) {
      return _buildEmptyFlowView();
    }

    final bool isUnsignedFlow = _selectedFlow != TransactionFlowFilter.net;

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 2, bottom: 16),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final cat = categories[index];
        final double qty = _getCategoryQty(cat);
        final Color semanticColor = _getFlowSemanticColor(qty);
        final bool isZero = ReportStyles.isZeroMT(qty);

        return ReportStyles.card(
          padding: EdgeInsets.zero,
          clip: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(ReportStyles.cardRadius),
            hoverColor: ReportStyles.textPrimary.withValues(alpha: 0.02),
            onTap: () => widget.onTabChanged?.call('Detailed'),
            child: Padding(
              padding: const EdgeInsets.all(ReportStyles.cardPadding),
              child: Row(
                children: [
                  ReportStyles.accentBar(
                    isZero ? ReportStyles.textMuted : semanticColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cat.name.toUpperCase(),
                      style: ReportStyles.cardTitleStyle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ReportStyles.statusPill(
                    text: formatDisplayMT(qty, unsigned: isUnsignedFlow),
                    semanticColor: semanticColor,
                    isZero: isZero,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // UNIFIED CARD-BASED DETAILED VIEW (All Viewports)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildDetailedCardListView(List<_CategorySummaryData> categories) {
    if (categories.isEmpty) {
      return _buildEmptyFlowView();
    }

    final bool isUnsignedFlow = _selectedFlow != TransactionFlowFilter.net;

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 2, bottom: 16),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final categoryData = categories[index];
        final double qty = _getCategoryQty(categoryData);
        final displaySizes = _filterSizesByFlow(categoryData.sizes);
        final Color semanticColor = _getFlowSemanticColor(qty);
        final bool isZero = ReportStyles.isZeroMT(qty);

        return ReportStyles.card(
          clip: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Category Header
              Row(
                children: [
                  ReportStyles.accentBar(
                    isZero ? ReportStyles.textMuted : semanticColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      categoryData.name.toUpperCase(),
                      style: ReportStyles.cardTitleStyle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ReportStyles.statusPill(
                    text: formatDisplayMT(qty, unsigned: isUnsignedFlow),
                    semanticColor: semanticColor,
                    isZero: isZero,
                  ),
                ],
              ),

              // Size Rows (~40px min height with 1px #F1F5F9 dividers)
              if (displaySizes.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (int sIdx = 0; sIdx < displaySizes.length; sIdx++) ...[
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: ReportStyles.divider,
                  ),
                  Builder(
                    builder: (context) {
                      final size = displaySizes[sIdx];
                      final double sizeQty = _getSizeQty(size);
                      final bool sizeZero = ReportStyles.isZeroMT(sizeQty);
                      final Color sizeColor;
                      switch (_selectedFlow) {
                        case TransactionFlowFilter.inward:
                          sizeColor = ReportStyles.inwardGreen;
                          break;
                        case TransactionFlowFilter.outward:
                          sizeColor = ReportStyles.outwardRed;
                          break;
                        case TransactionFlowFilter.net:
                          sizeColor = isNegativeDisplayMT(sizeQty)
                              ? ReportStyles.outwardRed
                              : ReportStyles.inwardGreen;
                          break;
                      }

                      final String formattedLabel =
                          EnterpriseStockMovementTable.appendKgSuffix(
                              categoryData.name, size.sizeLabel);

                      return ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                formattedLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: ReportStyles.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 108,
                              child: Text(
                                formatDisplayMT(sizeQty,
                                    unsigned: isUnsignedFlow),
                                textAlign: TextAlign.right,
                                style: ReportStyles.figure(
                                  color: sizeColor,
                                  isZero: sizeZero,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PINNED BOTTOM BAR (Total Qty Summary Indicator + Export PDF Button)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildBottomActionBar({required double totalQty}) {
    final String flowTitle;
    final Color semanticColor;

    switch (_selectedFlow) {
      case TransactionFlowFilter.inward:
        flowTitle = 'Total Inward Qty';
        semanticColor = ReportStyles.inwardGreen;
        break;
      case TransactionFlowFilter.outward:
        flowTitle = 'Total Outward Qty';
        semanticColor = ReportStyles.outwardRed;
        break;
      case TransactionFlowFilter.net:
        flowTitle = 'Total Net Qty';
        semanticColor = isNegativeDisplayMT(totalQty)
            ? ReportStyles.outwardRed
            : ReportStyles.inwardGreen;
        break;
    }

    final palette = ReportStyles.pillColors(
      semanticColor: semanticColor,
      isZero: ReportStyles.isZeroMT(totalQty),
    );

    return ReportBottomActionBar(
      barKey: const Key('today_total_qty_bottom_bar'),
      label: flowTitle,
      totalQty: totalQty,
      unsignedQty: _selectedFlow != TransactionFlowFilter.net,
      onExportPdf: widget.onExportPdf,
      isPdfLoading: widget.isPdfLoading,
      badgeColor: palette.bg,
      badgeTextColor: palette.fg,
    );
  }
}
