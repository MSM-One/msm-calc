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

/// Public computed summary models shared between standalone [TodaySummaryTab],
/// mobile sliver views, and desktop views.
class TodaySummarySizeData {
  final int index;
  final String itemName;
  final String sizeLabel;
  final double opening;
  final double inward;
  final double outward;
  final double closing;
  final double net;

  const TodaySummarySizeData({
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
}

class TodaySummaryCategoryData {
  final String name;
  final double totalOpening;
  final double totalInward;
  final double totalOutward;
  final double totalClosing;
  final double totalNet;
  final List<TodaySummarySizeData> sizes;

  const TodaySummaryCategoryData({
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

class TodaySummaryComputedData {
  final TransactionFlowFilter flow;
  final List<TodaySummaryCategoryData> allCategories;
  final List<TodaySummaryCategoryData> filteredCategories;
  final int hiddenZeroCount;
  final double totalQty;
  final int skuCount;
  final int categoryCount;

  const TodaySummaryComputedData({
    required this.flow,
    required this.allCategories,
    required this.filteredCategories,
    required this.hiddenZeroCount,
    required this.totalQty,
    required this.skuCount,
    required this.categoryCount,
  });

  bool get isUnsignedFlow => flow != TransactionFlowFilter.net;

  String get kpiLabel {
    switch (flow) {
      case TransactionFlowFilter.inward:
        return 'Total Inward (MT)';
      case TransactionFlowFilter.outward:
        return 'Total Outward (MT)';
      case TransactionFlowFilter.net:
        return 'Total Net Qty (MT)';
    }
  }

  Color get kpiColor => flowSemanticColor(flow, totalQty);

  String headerCountLabel({required bool isSummaryMode}) {
    final String skuText = '$skuCount ${skuCount == 1 ? 'SKU' : 'SKUs'}';
    final String catText =
        '$categoryCount ${categoryCount == 1 ? 'category' : 'categories'}';
    final String hiddenSuffix =
        hiddenZeroCount > 0 ? ' ($hiddenZeroCount hidden)' : '';
    return isSummaryMode
        ? '$skuText · $catText$hiddenSuffix'
        : '$skuCount ${skuCount == 1 ? 'item' : 'items'}$hiddenSuffix';
  }

  static Color flowSemanticColor(TransactionFlowFilter flow, double qty) {
    switch (flow) {
      case TransactionFlowFilter.inward:
        return ReportStyles.inwardGreen;
      case TransactionFlowFilter.outward:
        // Outward values render in neutral charcoal (#1F2937); red is reserved for negatives.
        return ReportStyles.textPrimary;
      case TransactionFlowFilter.net:
        return isNegativeDisplayMT(qty)
            ? ReportStyles.outwardRed
            : ReportStyles.inwardGreen;
    }
  }
}

sealed class _SummarySliverEntry {
  const _SummarySliverEntry();
}

class _SummaryCategoryHeaderEntry extends _SummarySliverEntry {
  final TodaySummaryCategoryData category;
  final int visibleSizeCount;
  final bool isExpanded;
  final bool isSummaryMode;

  const _SummaryCategoryHeaderEntry({
    required this.category,
    required this.visibleSizeCount,
    required this.isExpanded,
    required this.isSummaryMode,
  });
}

class _SummarySizeSubHeaderEntry extends _SummarySliverEntry {
  const _SummarySizeSubHeaderEntry();
}

class _SummarySizeRowEntry extends _SummarySliverEntry {
  final String categoryName;
  final TodaySummarySizeData size;
  final bool isLastInCategory;

  const _SummarySizeRowEntry({
    required this.categoryName,
    required this.size,
    required this.isLastInCategory,
  });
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
  final bool hideZeroRows;
  final Future<void> Function()? onRefresh;
  final Set<String>? expandedSummaryCategories;
  final Set<String>? collapsedDetailedCategories;
  final ValueChanged<String>? onSummaryCategoryToggle;
  final ValueChanged<String>? onDetailedCategoryToggle;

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
    this.hideZeroRows = true,
    this.onRefresh,
    this.expandedSummaryCategories,
    this.collapsedDetailedCategories,
    this.onSummaryCategoryToggle,
    this.onDetailedCategoryToggle,
  });

  static TransactionFlowFilter parseFlow(String selectedFlow) {
    final flow = selectedFlow.toLowerCase().trim();
    if (flow == 'inward') return TransactionFlowFilter.inward;
    if (flow == 'outward') return TransactionFlowFilter.outward;
    return TransactionFlowFilter.net;
  }

  static double categoryQty(
      TodaySummaryCategoryData cat, TransactionFlowFilter flow) {
    switch (flow) {
      case TransactionFlowFilter.inward:
        return cat.totalInward;
      case TransactionFlowFilter.outward:
        return cat.totalOutward;
      case TransactionFlowFilter.net:
        return cat.totalNet;
    }
  }

  static double sizeQty(TodaySummarySizeData size, TransactionFlowFilter flow) {
    switch (flow) {
      case TransactionFlowFilter.inward:
        return size.inward;
      case TransactionFlowFilter.outward:
        return size.outward;
      case TransactionFlowFilter.net:
        return size.net;
    }
  }

  static List<TodaySummarySizeData> filterSizesByFlow({
    required List<TodaySummarySizeData> sizes,
    required TransactionFlowFilter flow,
    required bool activeOnly,
    required bool hideZeroRows,
  }) {
    final List<TodaySummarySizeData> flowFiltered;
    if (!activeOnly) {
      flowFiltered = sizes;
    } else {
      switch (flow) {
        case TransactionFlowFilter.inward:
          flowFiltered =
              sizes.where((item) => (item.inwardMT ?? 0.0) > 0.0001).toList();
          break;
        case TransactionFlowFilter.outward:
          flowFiltered =
              sizes.where((item) => (item.outwardMT ?? 0.0) > 0.0001).toList();
          break;
        case TransactionFlowFilter.net:
          flowFiltered = sizes.where((item) => item.hasMovement).toList();
          break;
      }
    }
    if (flow == TransactionFlowFilter.net && hideZeroRows) {
      return flowFiltered.where((item) => item.net.abs() >= 0.001).toList();
    }
    return flowFiltered;
  }

  static TodaySummaryComputedData computeSummaryData({
    required List<DailyMovementEntry> filteredDailyMovement,
    required String selectedFlow,
    required bool activeOnly,
    required bool hideZeroRows,
  }) {
    final TransactionFlowFilter flow = parseFlow(selectedFlow);
    final Map<String, Map<String, TodaySummarySizeData>> categoryMap = {};

    for (final e in filteredDailyMovement) {
      final rawCat = e.itemName.isNotEmpty
          ? e.itemName
          : (e.category.isNotEmpty ? e.category : 'Other');
      final String categoryName = DataRepository.canonicalizeCategory(rawCat);
      categoryMap.putIfAbsent(categoryName, () => {});

      final sizeKey = e.size;
      if (categoryMap[categoryName]!.containsKey(sizeKey)) {
        final prev = categoryMap[categoryName]![sizeKey]!;
        categoryMap[categoryName]![sizeKey] = TodaySummarySizeData(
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
        categoryMap[categoryName]![sizeKey] = TodaySummarySizeData(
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

    final List<TodaySummaryCategoryData> categories = [];
    categoryMap.forEach((catName, sizeMap) {
      final sortedSizes = sizeMap.values.toList()
        ..sort((a, b) => SortingUtils.compareSizes(a.sizeLabel, b.sizeLabel));

      final reindexedSizes = <TodaySummarySizeData>[];
      for (int i = 0; i < sortedSizes.length; i++) {
        final s = sortedSizes[i];
        reindexedSizes.add(TodaySummarySizeData(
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

      categories.add(TodaySummaryCategoryData(
        name: catName,
        totalOpening: totalOpen,
        totalInward: totalIn,
        totalOutward: totalOut,
        totalClosing: totalClosing,
        totalNet: totalNet,
        sizes: reindexedSizes,
      ));
    });

    categories.sort((a, b) => ItemOrderUtil.compare(a.name, b.name));

    // Active categories for this flow BEFORE hiding zero net rows
    final List<TodaySummaryCategoryData> activeCategories =
        categories.where((c) {
      if (!activeOnly) return true;
      switch (flow) {
        case TransactionFlowFilter.inward:
          return c.totalInward > 0.0001;
        case TransactionFlowFilter.outward:
          return c.totalOutward > 0.0001;
        case TransactionFlowFilter.net:
          return c.hasMovement;
      }
    }).toList();

    int hiddenZeroCount = 0;
    if (flow == TransactionFlowFilter.net && hideZeroRows) {
      for (final cat in activeCategories) {
        final iterable =
            activeOnly ? cat.sizes.where((s) => s.hasMovement) : cat.sizes;
        for (final s in iterable) {
          if (s.net.abs() < 0.001) hiddenZeroCount++;
        }
      }
    }

    final List<TodaySummaryCategoryData> filteredCategories =
        activeCategories.where((c) {
      if (flow == TransactionFlowFilter.net && hideZeroRows) {
        return filterSizesByFlow(
              sizes: c.sizes,
              flow: flow,
              activeOnly: activeOnly,
              hideZeroRows: hideZeroRows,
            ).isNotEmpty ||
            c.totalNet.abs() >= 0.001;
      }
      return true;
    }).toList();

    final double totalQty = filteredCategories.fold<double>(
      0.0,
      (sum, item) => sum + categoryQty(item, flow),
    );
    final int skuCount = filteredCategories.fold<int>(
      0,
      (sum, c) =>
          sum +
          filterSizesByFlow(
            sizes: c.sizes,
            flow: flow,
            activeOnly: activeOnly,
            hideZeroRows: hideZeroRows,
          ).length,
    );

    return TodaySummaryComputedData(
      flow: flow,
      allCategories: categories,
      filteredCategories: filteredCategories,
      hiddenZeroCount: hiddenZeroCount,
      totalQty: totalQty,
      skuCount: skuCount,
      // Keep category count reflecting all active categories even when zero rows are hidden.
      categoryCount: activeCategories.length,
    );
  }

  static void showColorCodingSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: ReportStyles.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Quantity Color Coding',
                style: ReportStyles.cardTitleStyle,
              ),
              const SizedBox(height: 12),
              _buildLegendSheetRow(
                color: ReportStyles.inwardGreen,
                title: 'Inward / Net Positive',
                subtitle: 'Green values show stock added or net inward.',
              ),
              const SizedBox(height: 10),
              _buildLegendSheetRow(
                color: ReportStyles.outwardRed,
                title: 'Net Negative',
                subtitle: 'Red values highlight negative net movement.',
              ),
              const SizedBox(height: 10),
              _buildLegendSheetRow(
                color: ReportStyles.textPrimary,
                title: 'Outward',
                subtitle:
                    'Charcoal values show stock dispatched in Outward mode.',
              ),
              const SizedBox(height: 10),
              _buildLegendSheetRow(
                color: ReportStyles.zeroMuted,
                title: 'Zero (0.000)',
                subtitle: 'Grey values indicate balanced or zero quantity.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildLegendSheetRow({
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ReportStyles.bodyStyle),
              Text(subtitle, style: ReportStyles.captionStyle),
            ],
          ),
        ),
      ],
    );
  }

  static IconData flowIconFor(TransactionFlowFilter flow) {
    switch (flow) {
      case TransactionFlowFilter.inward:
        return Icons.arrow_downward_rounded;
      case TransactionFlowFilter.outward:
        return Icons.arrow_upward_rounded;
      case TransactionFlowFilter.net:
        return Icons.swap_vert_rounded;
    }
  }

  static Widget buildSizeColumnHeader() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Item / Size',
              style: ReportStyles.captionStyle,
            ),
          ),
          SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Text(
              'Qty (MT)',
              textAlign: TextAlign.right,
              style: ReportStyles.captionStyle,
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildSizeRowContent({
    required String categoryName,
    required TodaySummarySizeData size,
    required TransactionFlowFilter flow,
    required bool isUnsignedFlow,
  }) {
    final double qty = sizeQty(size, flow);
    final bool isZero = ReportStyles.isZeroMT(qty);
    final Color sizeColor =
        TodaySummaryComputedData.flowSemanticColor(flow, qty);
    final String formattedLabel = EnterpriseStockMovementTable.appendKgSuffix(
        categoryName, size.sizeLabel);

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: ReportStyles.minTouchTarget,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              formattedLabel,
              style: ReportStyles.bodyStyle,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Text(
              formatDisplayMT(
                qty,
                unsigned: isUnsignedFlow,
                includeUnit: false,
              ),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: sizeColor,
                isZero: isZero,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Flattened lazy [SliverList.builder] for MobileReportsLayout (< 960px).
  /// Builds only visible category headers and visible SKU rows so 119+ SKUs
  /// stay lazy without shrinkWrap.
  static Widget buildMobileSliverList({
    required TodaySummaryComputedData computed,
    required bool isSummaryMode,
    required bool activeOnly,
    required bool hideZeroRows,
    required Set<String> expandedSummaryCategories,
    required Set<String> collapsedDetailedCategories,
    required ValueChanged<String> onCategoryToggle,
    required Widget emptyFlowWidget,
  }) {
    if (computed.filteredCategories.isEmpty) {
      return SliverToBoxAdapter(child: emptyFlowWidget);
    }

    final List<_SummarySliverEntry> flat = [];
    for (final cat in computed.filteredCategories) {
      final sizes = filterSizesByFlow(
        sizes: cat.sizes,
        flow: computed.flow,
        activeOnly: activeOnly,
        hideZeroRows: hideZeroRows,
      );
      final bool isExpanded = isSummaryMode
          ? expandedSummaryCategories.contains(cat.name)
          : !collapsedDetailedCategories.contains(cat.name);

      flat.add(_SummaryCategoryHeaderEntry(
        category: cat,
        visibleSizeCount: sizes.length,
        isExpanded: isExpanded,
        isSummaryMode: isSummaryMode,
      ));

      if (isExpanded && sizes.isNotEmpty) {
        flat.add(const _SummarySizeSubHeaderEntry());
        for (int i = 0; i < sizes.length; i++) {
          flat.add(_SummarySizeRowEntry(
            categoryName: cat.name,
            size: sizes[i],
            isLastInCategory: i == sizes.length - 1,
          ));
        }
      }
    }

    final IconData flowIcon = flowIconFor(computed.flow);

    return SliverList.builder(
      itemCount: flat.length,
      itemBuilder: (context, index) {
        final entry = flat[index];
        if (entry is _SummaryCategoryHeaderEntry) {
          final cat = entry.category;
          final double qty = categoryQty(cat, computed.flow);
          final Color semanticColor =
              TodaySummaryComputedData.flowSemanticColor(computed.flow, qty);
          final bool isZero = ReportStyles.isZeroMT(qty);
          final bool hasBody = entry.isExpanded && entry.visibleSizeCount > 0;

          final BorderRadius cardShape = hasBody
              ? const BorderRadius.vertical(
                  top: Radius.circular(ReportStyles.cardRadius),
                )
              : BorderRadius.circular(ReportStyles.cardRadius);

          return Container(
            key: PageStorageKey('today_cat_${entry.isSummaryMode}_${cat.name}'),
            margin: EdgeInsets.only(bottom: hasBody ? 0 : ReportStyles.cardGap),
            decoration: BoxDecoration(
              color: ReportStyles.surface,
              borderRadius: cardShape,
              border: Border(
                top: const BorderSide(color: ReportStyles.border, width: 1),
                left: const BorderSide(color: ReportStyles.border, width: 1),
                right: const BorderSide(color: ReportStyles.border, width: 1),
                bottom: hasBody
                    ? const BorderSide(
                        color: ReportStyles.border,
                        width: 0,
                        style: BorderStyle.none,
                      )
                    : const BorderSide(color: ReportStyles.border, width: 1),
              ),
              boxShadow: ReportStyles.cardShadow,
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onCategoryToggle(cat.name),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        entry.isSummaryMode ? 54 : ReportStyles.minTouchTarget,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: entry.isSummaryMode ? 14 : 12,
                    ),
                    child: Row(
                      children: [
                        if (!entry.isSummaryMode) ...[
                          ReportStyles.movementIconBadge(
                            icon: flowIcon,
                            semanticColor: semanticColor,
                            isZero: isZero,
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: entry.isSummaryMode
                              ? Text(
                                  cat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: ReportStyles.textPrimary,
                                    letterSpacing: -0.1,
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      cat.name.toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ReportStyles.cardTitleStyle,
                                    ),
                                    const SizedBox(height: 1),
                                    const Text(
                                      'General',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ReportStyles.captionStyle,
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatDisplayMT(
                            qty,
                            unsigned: computed.isUnsignedFlow,
                            includeUnit: false,
                          ),
                          textAlign: TextAlign.right,
                          style: ReportStyles.figure(
                            color: semanticColor,
                            isZero: isZero,
                            fontSize: entry.isSummaryMode ? 14.5 : 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: entry.isExpanded
                              ? (entry.isSummaryMode ? 0.25 : 0.5)
                              : 0.0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            entry.isSummaryMode
                                ? Icons.chevron_right_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: ReportStyles.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        if (entry is _SummarySizeSubHeaderEntry) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              color: ReportStyles.surface,
              border: Border(
                top: BorderSide(color: ReportStyles.border, width: 1),
                left: BorderSide(color: ReportStyles.border, width: 1),
                right: BorderSide(color: ReportStyles.border, width: 1),
              ),
            ),
            child: buildSizeColumnHeader(),
          );
        }

        final rowEntry = entry as _SummarySizeRowEntry;
        return Container(
          margin: EdgeInsets.only(
            bottom: rowEntry.isLastInCategory ? ReportStyles.cardGap : 0,
          ),
          decoration: BoxDecoration(
            color: ReportStyles.surface,
            borderRadius: rowEntry.isLastInCategory
                ? const BorderRadius.vertical(
                    bottom: Radius.circular(ReportStyles.cardRadius),
                  )
                : BorderRadius.zero,
            border: Border(
              top: const BorderSide(
                color: ReportStyles.border,
                width: 0,
                style: BorderStyle.none,
              ),
              left: const BorderSide(color: ReportStyles.border, width: 1),
              right: const BorderSide(color: ReportStyles.border, width: 1),
              bottom: rowEntry.isLastInCategory
                  ? const BorderSide(color: ReportStyles.border, width: 1)
                  : const BorderSide(
                      color: ReportStyles.border,
                      width: 0,
                      style: BorderStyle.none,
                    ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              rowEntry.isLastInCategory ? 12 : 0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: ReportStyles.divider,
                ),
                buildSizeRowContent(
                  categoryName: rowEntry.categoryName,
                  size: rowEntry.size,
                  flow: computed.flow,
                  isUnsignedFlow: computed.isUnsignedFlow,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  State<TodaySummaryTab> createState() => _TodaySummaryTabState();
}

class _TodaySummaryTabState extends State<TodaySummaryTab> {
  final Set<String> _collapsedCategories = {};
  final Set<String> _expandedSummaryCategories = {};

  Set<String> get _effectiveExpandedSummary =>
      widget.expandedSummaryCategories ?? _expandedSummaryCategories;

  Set<String> get _effectiveCollapsedDetailed =>
      widget.collapsedDetailedCategories ?? _collapsedCategories;

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) return ReportStyles.skeletonList();
    if (widget.filteredDailyMovement.isEmpty) return widget.emptyState;

    final computed = TodaySummaryTab.computeSummaryData(
      filteredDailyMovement: widget.filteredDailyMovement,
      selectedFlow: widget.selectedFlow,
      activeOnly: widget.activeOnly,
      hideZeroRows: widget.hideZeroRows,
    );
    if (computed.allCategories.isEmpty) return widget.emptyState;

    final bool isSummaryMode = widget.selectedTab == 'Summary';
    final String headerCountLabel =
        computed.headerCountLabel(isSummaryMode: isSummaryMode);

    final Widget listBody = isSummaryMode
        ? _buildSummaryCardListView(computed)
        : _buildDetailedCardListView(computed);

    final Widget refreshableList = widget.onRefresh != null
        ? RefreshIndicator(
            color: ReportStyles.brandRed,
            onRefresh: widget.onRefresh!,
            child: listBody,
          )
        : listBody;

    return Column(
      children: [
        if (computed.filteredCategories.isNotEmpty ||
            computed.hiddenZeroCount > 0)
          ReportStyles.kpiHeader(
            label: computed.kpiLabel,
            valueText: formatDisplayMT(
              computed.totalQty,
              unsigned: computed.isUnsignedFlow,
              includeUnit: false,
            ),
            countLabel: headerCountLabel,
            onInfoTap: () => TodaySummaryTab.showColorCodingSheet(context),
            valueColor: computed.kpiColor,
            isZero: ReportStyles.isZeroMT(computed.totalQty),
          ),
        Expanded(child: refreshableList),
        _buildBottomActionBar(
          skuCount: computed.skuCount,
          categoryCount: computed.categoryCount,
        ),
      ],
    );
  }

  Widget _buildEmptyFlowView(TransactionFlowFilter flow) {
    final String emptyMsg = flow == TransactionFlowFilter.inward
        ? 'No inward stock movements recorded on this date.'
        : (flow == TransactionFlowFilter.outward
            ? 'No outward stock movements recorded on this date.'
            : 'No stock movements recorded on this date.');

    return ReportStyles.emptyCard(
      message: emptyMsg,
      icon: Icons.swap_vert_rounded,
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // RESPONSIVE CARD-BASED SUMMARY VIEW (< 960px: 1 col | >= 960px: 2-3 cols)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildSummaryCardListView(TodaySummaryComputedData computed) {
    if (computed.filteredCategories.isEmpty) {
      return _buildEmptyFlowView(computed.flow);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isWide =
            constraints.maxWidth >= ReportStyles.desktopBreakpoint;
        final cards = [
          for (final cat in computed.filteredCategories)
            Builder(
              builder: (context) {
                final double qty =
                    TodaySummaryTab.categoryQty(cat, computed.flow);
                final Color semanticColor =
                    TodaySummaryComputedData.flowSemanticColor(
                        computed.flow, qty);
                final bool isZero = ReportStyles.isZeroMT(qty);
                final bool isExpanded =
                    _effectiveExpandedSummary.contains(cat.name);
                final displaySizes = TodaySummaryTab.filterSizesByFlow(
                  sizes: cat.sizes,
                  flow: computed.flow,
                  activeOnly: widget.activeOnly,
                  hideZeroRows: widget.hideZeroRows,
                );

                return ReportStyles.summaryCategoryCard(
                  title: cat.name,
                  valueText: formatDisplayMT(
                    qty,
                    unsigned: computed.isUnsignedFlow,
                    includeUnit: false,
                  ),
                  semanticColor: semanticColor,
                  isZero: isZero,
                  hasDrillDown: true,
                  isExpanded: isExpanded,
                  margin: isWide
                      ? EdgeInsets.zero
                      : const EdgeInsets.only(bottom: ReportStyles.cardGap),
                  onTap: () {
                    if (widget.onSummaryCategoryToggle != null) {
                      widget.onSummaryCategoryToggle!(cat.name);
                    } else {
                      setState(() {
                        if (isExpanded) {
                          _expandedSummaryCategories.remove(cat.name);
                        } else {
                          _expandedSummaryCategories.add(cat.name);
                        }
                      });
                    }
                  },
                  expandedChild: displaySizes.isEmpty
                      ? null
                      : _buildSizeBreakdownRows(
                          categoryName: cat.name,
                          displaySizes: displaySizes,
                          flow: computed.flow,
                          isUnsignedFlow: computed.isUnsignedFlow,
                        ),
                );
              },
            ),
        ];

        return ReportStyles.responsiveCardGridList(
          availableWidth: constraints.maxWidth,
          items: cards,
          tabletColumns: 2,
          desktopColumns: 3,
          spacing: 12,
        );
      },
    );
  }

  Widget _buildSizeBreakdownRows({
    required String categoryName,
    required List<TodaySummarySizeData> displaySizes,
    required TransactionFlowFilter flow,
    required bool isUnsignedFlow,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(
            height: 1,
            thickness: 1,
            color: ReportStyles.border,
          ),
          TodaySummaryTab.buildSizeColumnHeader(),
          for (int sIdx = 0; sIdx < displaySizes.length; sIdx++) ...[
            const Divider(
              height: 1,
              thickness: 1,
              color: ReportStyles.divider,
            ),
            TodaySummaryTab.buildSizeRowContent(
              categoryName: categoryName,
              size: displaySizes[sIdx],
              flow: flow,
              isUnsignedFlow: isUnsignedFlow,
            ),
          ],
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // RESPONSIVE EXPANDABLE DETAILED VIEW (< 960px: 1 col | >= 960px: 2 cols)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildDetailedCardListView(TodaySummaryComputedData computed) {
    if (computed.filteredCategories.isEmpty) {
      return _buildEmptyFlowView(computed.flow);
    }

    final IconData flowIcon = TodaySummaryTab.flowIconFor(computed.flow);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isWide =
            constraints.maxWidth >= ReportStyles.desktopBreakpoint;

        final cards = [
          for (final categoryData in computed.filteredCategories)
            _buildDetailedCategoryCard(
              categoryData: categoryData,
              flow: computed.flow,
              isUnsignedFlow: computed.isUnsignedFlow,
              flowIcon: flowIcon,
              isWide: isWide,
            ),
        ];

        return ReportStyles.responsiveCardGridList(
          availableWidth: constraints.maxWidth,
          items: cards,
          tabletColumns: 2,
          desktopColumns: 2,
          spacing: 12,
        );
      },
    );
  }

  Widget _buildDetailedCategoryCard({
    required TodaySummaryCategoryData categoryData,
    required TransactionFlowFilter flow,
    required bool isUnsignedFlow,
    required IconData flowIcon,
    required bool isWide,
  }) {
    final double qty = TodaySummaryTab.categoryQty(categoryData, flow);
    final displaySizes = TodaySummaryTab.filterSizesByFlow(
      sizes: categoryData.sizes,
      flow: flow,
      activeOnly: widget.activeOnly,
      hideZeroRows: widget.hideZeroRows,
    );
    final Color semanticColor =
        TodaySummaryComputedData.flowSemanticColor(flow, qty);
    final bool isZero = ReportStyles.isZeroMT(qty);
    final bool isExpanded =
        !_effectiveCollapsedDetailed.contains(categoryData.name);

    return ReportStyles.card(
      margin: isWide
          ? EdgeInsets.zero
          : const EdgeInsets.only(bottom: ReportStyles.cardGap),
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () {
              if (widget.onDetailedCategoryToggle != null) {
                widget.onDetailedCategoryToggle!(categoryData.name);
              } else {
                setState(() {
                  if (isExpanded) {
                    _collapsedCategories.add(categoryData.name);
                  } else {
                    _collapsedCategories.remove(categoryData.name);
                  }
                });
              }
            },
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(minHeight: ReportStyles.minTouchTarget),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    ReportStyles.movementIconBadge(
                      icon: flowIcon,
                      semanticColor: semanticColor,
                      isZero: isZero,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            categoryData.name.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ReportStyles.cardTitleStyle,
                          ),
                          const SizedBox(height: 1),
                          const Text(
                            'General',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ReportStyles.captionStyle,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatDisplayMT(
                        qty,
                        unsigned: isUnsignedFlow,
                        includeUnit: false,
                      ),
                      textAlign: TextAlign.right,
                      style: ReportStyles.figure(
                        color: semanticColor,
                        isZero: isZero,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: ReportStyles.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState: isExpanded && displaySizes.isNotEmpty
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: _buildSizeBreakdownRows(
              categoryName: categoryData.name,
              displaySizes: displaySizes,
              flow: flow,
              isUnsignedFlow: isUnsignedFlow,
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PINNED BOTTOM BAR (Live SKU/Category Summary + Export PDF Button)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildBottomActionBar({
    required int skuCount,
    required int categoryCount,
  }) {
    final String skuText = '$skuCount ${skuCount == 1 ? 'SKU' : 'SKUs'}';
    final String catText =
        '$categoryCount ${categoryCount == 1 ? 'category' : 'categories'}';

    return ReportBottomActionBar(
      barKey: const Key('today_total_qty_bottom_bar'),
      summaryText: '$skuText · $catText',
      onExportPdf: widget.onExportPdf,
      isPdfLoading: widget.isPdfLoading,
    );
  }
}
