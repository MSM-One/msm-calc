import 'package:flutter/material.dart';
import '../../models/stock_models.dart';
import '../../services/data_repository.dart';
import '../../utils/formatters.dart';
import '../../utils/item_order_util.dart';
import '../../utils/sorting_utils.dart';
import 'report_styles.dart';

class LowStockCategoryGroup {
  final String category;
  final List<ItemVariant> items;
  final double totalQty;

  const LowStockCategoryGroup({
    required this.category,
    required this.items,
    required this.totalQty,
  });
}

class LowStockComputedData {
  final List<LowStockCategoryGroup> groups;
  final double grandTotal;
  final int totalItems;
  final int zeroOrDeficitCount;

  const LowStockComputedData({
    required this.groups,
    required this.grandTotal,
    required this.totalItems,
    required this.zeroOrDeficitCount,
  });
}

sealed class _LowStockSliverEntry {
  const _LowStockSliverEntry();
}

class _LowStockHeaderEntry extends _LowStockSliverEntry {
  final LowStockCategoryGroup group;
  final bool isExpanded;

  const _LowStockHeaderEntry({
    required this.group,
    required this.isExpanded,
  });
}

class _LowStockSubHeaderEntry extends _LowStockSliverEntry {
  const _LowStockSubHeaderEntry();
}

class _LowStockItemEntry extends _LowStockSliverEntry {
  final ItemVariant item;
  final bool isLastInCategory;

  const _LowStockItemEntry({
    required this.item,
    required this.isLastInCategory,
  });
}

/// Enterprise Expandable Table for Low Stock Inventory Alerts.
/// Supports:
/// 1. "Summary" view with clean category cards & aggregated subtotal tonnage.
/// 2. Inline Accordion expansion revealing detailed nested sizes.
/// 3. "Detailed" view expanding all categories for a continuous scroll.
/// 4. Canonical category sorting & zero/deficit priority within each category.
class EnterpriseLowStockTable extends StatelessWidget {
  final List<ItemVariant> items;
  final bool isDetailed;
  final Set<String> expandedCategories;
  final ValueChanged<String> onCategoryToggle;
  final Function(String category, List<ItemVariant> items)? onExportCategoryPdf;
  final VoidCallback? onExportPdf;
  final bool isPdfLoading;
  final Map<String, bool> categoryDownloading;
  final String locationFilter;
  final Widget? emptyState;
  final bool activeOnly;
  final Future<void> Function()? onRefresh;

  const EnterpriseLowStockTable({
    super.key,
    required this.items,
    this.isDetailed = false,
    required this.expandedCategories,
    required this.onCategoryToggle,
    this.onExportCategoryPdf,
    this.onExportPdf,
    this.isPdfLoading = false,
    this.categoryDownloading = const {},
    this.locationFilter = 'ALL',
    this.emptyState,
    this.activeOnly = true,
    this.onRefresh,
  });

  static LowStockComputedData computeData(List<ItemVariant> items) {
    final Map<String, List<ItemVariant>> grouped = {};
    for (final item in items) {
      final rawCat = item.category.isNotEmpty ? item.category : item.itemName;
      final category = DataRepository.canonicalizeCategory(rawCat);
      grouped.putIfAbsent(category, () => []).add(item);
    }

    final List<String> sortedCategories = grouped.keys.toList()
      ..sort(ItemOrderUtil.compare);

    final List<LowStockCategoryGroup> groups = [];
    for (final category in sortedCategories) {
      final catItems = grouped[category]!;
      catItems.sort((a, b) {
        final double qtyA = a.currentStockMT;
        final double qtyB = b.currentStockMT;

        final bool aZeroOrDeficit = qtyA <= 0.0001;
        final bool bZeroOrDeficit = qtyB <= 0.0001;
        if (aZeroOrDeficit && !bZeroOrDeficit) return -1;
        if (!aZeroOrDeficit && bZeroOrDeficit) return 1;

        final int qtyComp = qtyA.compareTo(qtyB);
        if (qtyComp != 0) return qtyComp;

        return SortingUtils.compareSizes(a.size, b.size);
      });

      final double catTotal = catItems.fold(
        0.0,
        (sum, item) => sum + item.currentStockMT,
      );
      groups.add(LowStockCategoryGroup(
        category: category,
        items: catItems,
        totalQty: catTotal,
      ));
    }

    final double grandLowStockTotal = items.fold<double>(
      0.0,
      (sum, item) => sum + item.currentStockMT,
    );
    final int zeroOrDeficitCount =
        items.where((item) => item.currentStockMT <= 0.0001).length;

    return LowStockComputedData(
      groups: groups,
      grandTotal: grandLowStockTotal,
      totalItems: items.length,
      zeroOrDeficitCount: zeroOrDeficitCount,
    );
  }

  static ({bool isDeficit, bool isZero, String label}) statusForQty(
      double qty) {
    final bool isDeficit = qty < -0.0001;
    final bool isZero = !isDeficit && qty.abs() <= 0.0001;
    final String label =
        isDeficit ? 'DEFICIT' : (isZero ? 'OUT OF STOCK' : 'CRITICAL LOW');
    return (isDeficit: isDeficit, isZero: isZero, label: label);
  }

  static Widget buildCategoryHeader({
    required LowStockCategoryGroup group,
    required bool isExpanded,
    required bool isDetailed,
    required VoidCallback? onTap,
    Function(String category, List<ItemVariant> items)? onExportCategoryPdf,
    bool isDownloading = false,
  }) {
    final category = group.category;
    final categoryItems = group.items;
    final double categoryTotal = group.totalQty;

    return InkWell(
      onTap: isDetailed ? null : onTap,
      child: Container(
        constraints:
            const BoxConstraints(minHeight: ReportStyles.minTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        color: isExpanded ? const Color(0xFFFFF7F7) : const Color(0xFFF8FAFC),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFECACA), width: 0.5),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: ReportStyles.outwardRed,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    category.toUpperCase(),
                    style: ReportStyles.cardTitleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                              color: const Color(0xFFFECACA), width: 0.5),
                        ),
                        child: Text(
                          '${categoryItems.length} ${categoryItems.length == 1 ? 'item' : 'items'} low',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ReportStyles.outwardRed,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatDisplayMT(categoryTotal, includeUnit: false),
                  style: ReportStyles.figure(
                    color: categoryTotal <= 0.0001
                        ? ReportStyles.outwardRed
                        : ReportStyles.textPrimary,
                    isZero: false,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text('Qty (MT)', style: ReportStyles.captionStyle),
              ],
            ),
            if (onExportCategoryPdf != null) ...[
              const SizedBox(width: 4),
              if (isDownloading)
                const SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ReportStyles.outwardRed,
                      ),
                    ),
                  ),
                )
              else
                IconButton(
                  icon: const Icon(
                    Icons.picture_as_pdf_outlined,
                    size: 20,
                    color: ReportStyles.outwardRed,
                  ),
                  tooltip: 'Export $category Summary',
                  constraints: const BoxConstraints(
                    minWidth: ReportStyles.minTouchTarget,
                    minHeight: ReportStyles.minTouchTarget,
                  ),
                  onPressed: () => onExportCategoryPdf(category, categoryItems),
                ),
            ],
            if (!isDetailed) ...[
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: isExpanded ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 22,
                  color: ReportStyles.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Flattened lazy [SliverList.builder] for mobile (< 960px).
  static Widget buildMobileSliverList({
    required LowStockComputedData computed,
    required bool isDetailed,
    required Set<String> expandedCategories,
    required ValueChanged<String> onCategoryToggle,
    required String locationFilter,
    Function(String category, List<ItemVariant> items)? onExportCategoryPdf,
    Map<String, bool> categoryDownloading = const {},
    required Widget emptyWidget,
  }) {
    if (computed.groups.isEmpty) {
      return SliverToBoxAdapter(child: emptyWidget);
    }

    final List<_LowStockSliverEntry> flat = [];
    for (final group in computed.groups) {
      final bool isExpanded =
          isDetailed || expandedCategories.contains(group.category);
      flat.add(_LowStockHeaderEntry(group: group, isExpanded: isExpanded));
      if (isExpanded && group.items.isNotEmpty) {
        flat.add(const _LowStockSubHeaderEntry());
        for (int i = 0; i < group.items.length; i++) {
          flat.add(_LowStockItemEntry(
            item: group.items[i],
            isLastInCategory: i == group.items.length - 1,
          ));
        }
      }
    }

    return SliverList.builder(
      itemCount: flat.length,
      itemBuilder: (context, index) {
        final entry = flat[index];
        if (entry is _LowStockHeaderEntry) {
          final bool hasBody = entry.isExpanded && entry.group.items.isNotEmpty;
          final Color borderColor =
              entry.isExpanded ? const Color(0xFFFECACA) : ReportStyles.border;
          return Container(
            key: PageStorageKey('low_cat_${entry.group.category}'),
            margin: EdgeInsets.only(bottom: hasBody ? 0 : 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: hasBody
                  ? const BorderRadius.vertical(
                      top: Radius.circular(ReportStyles.cardRadius),
                    )
                  : BorderRadius.circular(ReportStyles.cardRadius),
              border: Border(
                top: BorderSide(color: borderColor, width: 1),
                left: BorderSide(color: borderColor, width: 1),
                right: BorderSide(color: borderColor, width: 1),
                bottom: hasBody
                    ? BorderSide(
                        color: borderColor,
                        width: 0,
                        style: BorderStyle.none,
                      )
                    : BorderSide(color: borderColor, width: 1),
              ),
              boxShadow: ReportStyles.cardShadow,
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: buildCategoryHeader(
                group: entry.group,
                isExpanded: entry.isExpanded,
                isDetailed: isDetailed,
                onTap: () => onCategoryToggle(entry.group.category),
                onExportCategoryPdf: onExportCategoryPdf,
                isDownloading:
                    categoryDownloading[entry.group.category] == true,
              ),
            ),
          );
        }

        if (entry is _LowStockSubHeaderEntry) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: ReportStyles.border, width: 1),
                left: BorderSide(color: Color(0xFFFECACA), width: 1),
                right: BorderSide(color: Color(0xFFFECACA), width: 1),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Item / Size', style: ReportStyles.captionStyle),
                Text('Qty (MT)', style: ReportStyles.captionStyle),
              ],
            ),
          );
        }

        final itemEntry = entry as _LowStockItemEntry;
        return Container(
          margin: EdgeInsets.only(bottom: itemEntry.isLastInCategory ? 8 : 0),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: itemEntry.isLastInCategory
                ? const BorderRadius.vertical(
                    bottom: Radius.circular(ReportStyles.cardRadius),
                  )
                : BorderRadius.zero,
            border: Border(
              top: const BorderSide(
                color: Color(0xFFFECACA),
                width: 0,
                style: BorderStyle.none,
              ),
              left: const BorderSide(color: Color(0xFFFECACA), width: 1),
              right: const BorderSide(color: Color(0xFFFECACA), width: 1),
              bottom: itemEntry.isLastInCategory
                  ? const BorderSide(color: Color(0xFFFECACA), width: 1)
                  : const BorderSide(
                      color: Color(0xFFFECACA),
                      width: 0,
                      style: BorderStyle.none,
                    ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              0,
              14,
              itemEntry.isLastInCategory ? 4 : 0,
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
                buildSizeRow(itemEntry.item, locationFilter),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return emptyState ??
          const Center(
            child: Padding(
              padding: EdgeInsets.all(48.0),
              child: Text(
                'No low stock items found',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          );
    }

    final computed = computeData(items);

    final Widget list = ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.only(top: 2, bottom: 16),
      itemCount: computed.groups.length,
      itemBuilder: (context, index) {
        final group = computed.groups[index];
        final bool isExpanded =
            isDetailed || expandedCategories.contains(group.category);

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(ReportStyles.cardRadius),
            border: Border.all(
              color: isExpanded ? const Color(0xFFFECACA) : ReportStyles.border,
              width: 1.0,
            ),
            boxShadow: ReportStyles.cardShadow,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCategoryHeader(
                group: group,
                isExpanded: isExpanded,
                isDetailed: isDetailed,
                onTap: () => onCategoryToggle(group.category),
                onExportCategoryPdf: onExportCategoryPdf,
                isDownloading: categoryDownloading[group.category] == true,
              ),
              if (isExpanded) ...[
                const Divider(
                    height: 1, thickness: 1, color: ReportStyles.border),
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 8, 14, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Item / Size', style: ReportStyles.captionStyle),
                      Text('Qty (MT)', style: ReportStyles.captionStyle),
                    ],
                  ),
                ),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  itemCount: group.items.length,
                  separatorBuilder: (context, idx) => const Divider(
                      height: 1, thickness: 1, color: ReportStyles.divider),
                  itemBuilder: (context, idx) =>
                      buildSizeRow(group.items[idx], locationFilter),
                ),
              ],
            ],
          ),
        );
      },
    );

    final Widget refreshableList = onRefresh != null
        ? RefreshIndicator(
            color: ReportStyles.brandRed,
            onRefresh: onRefresh!,
            child: list,
          )
        : list;

    return Column(
      children: [
        ReportStyles.kpiHeader(
          label: 'Total Low Stock',
          valueText: formatDisplayMT(computed.grandTotal),
          itemCount: items.length,
          itemNoun: 'items',
          valueColor: ReportStyles.outwardRed,
          isZero: ReportStyles.isZeroMT(computed.grandTotal),
        ),
        Expanded(child: refreshableList),
      ],
    );
  }

  static Widget buildSizeRow(ItemVariant item, String locationFilter) {
    final String formattedSize = getFormattedSizeDisplay(item.size, null);
    final bool showItemName = item.itemName.isNotEmpty &&
        item.itemName.trim().toLowerCase() !=
            item.category.trim().toLowerCase();

    final double qty = item.currentStockMT;
    final status = statusForQty(qty);
    final bool isZeroOrDeficit = status.isDeficit || status.isZero;

    // Status mapping:
    // DEFICIT (< 0 MT) | OUT OF STOCK (0.000 MT) | CRITICAL LOW (> 0 MT)
    final Color badgeBg =
        isZeroOrDeficit ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7);
    final Color badgeText =
        isZeroOrDeficit ? ReportStyles.outwardRed : ReportStyles.handWarning;
    final IconData statusIcon = status.isDeficit
        ? Icons.error_outline_rounded
        : (status.isZero ? Icons.cancel_outlined : Icons.warning_amber_rounded);
    final String statusLabel = status.label;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: ReportStyles.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Status Icon
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: badgeBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                statusIcon,
                size: 14,
                color: badgeText,
              ),
            ),
            const SizedBox(width: 10),

            // Size Details & Status Badge
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showItemName)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        item.itemName,
                        style: ReportStyles.captionStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Text(
                    formattedSize,
                    style: ReportStyles.bodyStyle
                        .copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: badgeText,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      if (locationFilter == 'ALL' &&
                          item.location.isNotEmpty &&
                          item.location != 'ALL') ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: ReportStyles.trackBg,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                                color: ReportStyles.border, width: 0.5),
                          ),
                          child: Text(
                            item.location,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: ReportStyles.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Exact Item Tonnage Metric (unit moved to Qty (MT) header)
            Text(
              formatDisplayMT(qty, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: isZeroOrDeficit
                    ? ReportStyles.outwardRed
                    : ReportStyles.textPrimary,
                isZero: false,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
