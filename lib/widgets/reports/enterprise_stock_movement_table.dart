import 'package:flutter/material.dart';
import '../../models/report_models.dart';
import '../../utils/item_order_util.dart';
import '../../utils/formatters.dart';
import 'report_bottom_action_bar.dart';
import 'report_styles.dart';

/// Enterprise Data Table for Stock Movement & Inventory Analytics.
/// Modernized into a compact, high-density ERP layout:
/// 1. Desktop Split-View (Width >= 1024px): 320px Left Category Sidebar + Right High-Density Pane.
/// 2. Mobile/Tablet Single Table (Width < 1024px): High-density vertical table.
/// 3. Streamlined Table Data Density: 38px row heights, 6px padding, zebra striping,
///    Columns: [ # | SIZE & SECTION | OPENING | INWARD | OUTWARD | NET / CLOSING ]
class EnterpriseStockMovementTable extends StatefulWidget {
  final Map<String, Map<String, List<StockMovementEntry>>> groupedReport;
  final bool isDetailed;
  final Set<String> expandedCategories;
  final ValueChanged<String> onCategoryToggle;
  final Function(String category, Map<String, List<StockMovementEntry>> items)?
      onExportCategoryPdf;
  final VoidCallback? onExportPdf;
  final bool isPdfLoading;
  final Map<String, bool> categoryDownloading;
  final String locationFilter;
  final Widget? emptyState;
  final bool activeOnly;
  final Future<void> Function()? onRefresh;

  const EnterpriseStockMovementTable({
    super.key,
    required this.groupedReport,
    this.isDetailed = true,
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

  static double extractUnitWeight(String sizeLabel) {
    return lookupSizeWeight(sizeLabel);
  }

  static String appendKgSuffix(String category, String sizeLabel,
      [dynamic unitWeight]) {
    return getFormattedSizeDisplay(sizeLabel, unitWeight);
  }

  static void showColorLegend(BuildContext context) {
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
                title: 'Positive Closing / Inward',
                subtitle: 'Green values indicate net positive stock.',
              ),
              const SizedBox(height: 10),
              _buildLegendSheetRow(
                color: ReportStyles.outwardRed,
                title: 'Negative / Deficit Closing',
                subtitle: 'Red values indicate negative balance.',
              ),
              const SizedBox(height: 10),
              _buildLegendSheetRow(
                color: ReportStyles.zeroMuted,
                title: 'Zero (0.000)',
                subtitle: 'Grey values indicate zero balance.',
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

  static StockMovementComputedData computeData({
    required Map<String, Map<String, List<StockMovementEntry>>> groupedReport,
    required bool activeOnly,
  }) {
    final List<String> sortedCategories = groupedReport.keys.toList()
      ..sort(ItemOrderUtil.compare);

    final List<StockMovementCategoryComputed> categories = [];
    double grandOpening = 0.0;
    double grandInward = 0.0;
    double grandOutward = 0.0;
    double grandClosing = 0.0;
    int totalVisibleRows = 0;

    for (final category in sortedCategories) {
      final categoryItems = groupedReport[category] ?? {};
      final rawRows = _flattenItemsStatic(categoryItems);
      final displayRows =
          activeOnly ? rawRows.where((r) => r.hasMovement).toList() : rawRows;
      final reindexedRows = [
        for (int i = 0; i < displayRows.length; i++)
          activeOnly ? displayRows[i].copyWith(index: i + 1) : displayRows[i],
      ];

      final entries = categoryItems.values.expand((list) => list).toList();
      final double totalOpen = entries.fold(0.0, (s, e) => s + e.opening);
      final double totalIn = entries.fold(0.0, (s, e) => s + e.inQty);
      final double totalOut = entries.fold(0.0, (s, e) => s + e.outQty);
      final double totalClosing = entries.fold(0.0, (s, e) => s + e.closing);

      grandOpening += totalOpen;
      grandInward += totalIn;
      grandOutward += totalOut;
      grandClosing += totalClosing;
      totalVisibleRows += reindexedRows.length;

      categories.add(StockMovementCategoryComputed(
        name: category,
        rawRowCount: rawRows.length,
        rows: reindexedRows,
        totalOpening: totalOpen,
        totalInward: totalIn,
        totalOutward: totalOut,
        totalClosing: totalClosing,
      ));
    }

    return StockMovementComputedData(
      categories: categories,
      grandOpening: grandOpening,
      grandInward: grandInward,
      grandOutward: grandOutward,
      grandClosing: grandClosing,
      totalVisibleRows: totalVisibleRows,
    );
  }

  static List<MovementRowData> _flattenItemsStatic(
      Map<String, List<StockMovementEntry>> items) {
    final List<MovementRowData> list = [];
    int idx = 1;
    items.forEach((_, entryList) {
      for (final entry in entryList) {
        if (entry.sizes.isNotEmpty) {
          for (final size in entry.sizes) {
            list.add(MovementRowData(
              index: idx++,
              itemName: entry.item,
              sizeLabel: size.label,
              opening: size.opening,
              inward: size.inQty,
              outward: size.outQty,
              closing: size.closing,
            ));
          }
        } else {
          list.add(MovementRowData(
            index: idx++,
            itemName: entry.item,
            sizeLabel: entry.size,
            opening: entry.opening,
            inward: entry.inQty,
            outward: entry.outQty,
            closing: entry.closing,
          ));
        }
      }
    });
    return list;
  }

  static Widget buildSummarySubHeader() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text('Item / Size', style: ReportStyles.captionStyle),
          ),
          SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Text(
              'Closing (MT)',
              textAlign: TextAlign.right,
              style: ReportStyles.captionStyle,
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildSummaryRowTile(MovementRowData row) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: ReportStyles.minTouchTarget),
      child: Row(
        children: [
          Expanded(
            child: Text(
              appendKgSuffix(row.itemName, row.sizeLabel),
              style: ReportStyles.bodyStyle,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Text(
              formatDisplayMT(row.closing, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: isNegativeDisplayMT(row.closing)
                    ? ReportStyles.outwardRed
                    : ReportStyles.inwardGreen,
                isZero: ReportStyles.isZeroMT(row.closing),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Flattened lazy [SliverList.builder] for mobile (< 960px).
  /// In Summary mode, uses simple category cards with expandable closing rows.
  /// In Detailed mode, renders compact stacked SKU rows so 360dp needs zero
  /// horizontal scrolling and 119+ SKUs stay lazily built.
  static Widget buildMobileSliverList({
    required StockMovementComputedData computed,
    required bool isDetailed,
    required bool activeOnly,
    required Set<String> expandedCategories,
    required ValueChanged<String> onCategoryToggle,
    required Widget emptyWidget,
  }) {
    if (computed.categories.isEmpty) {
      return SliverToBoxAdapter(child: emptyWidget);
    }

    final List<_MovementSliverEntry> flat = [];
    for (final cat in computed.categories) {
      final bool isExpanded = expandedCategories.contains(cat.name);
      flat.add(_MovementCategoryHeaderEntry(
        category: cat,
        isExpanded: isExpanded,
        isDetailed: isDetailed,
      ));

      if (isExpanded) {
        if (cat.rows.isEmpty) {
          flat.add(_MovementEmptyCategoryEntry(categoryName: cat.name));
        } else if (!isDetailed) {
          flat.add(const _MovementSummarySubHeaderEntry());
          for (int i = 0; i < cat.rows.length; i++) {
            flat.add(_MovementSummaryRowEntry(
              row: cat.rows[i],
              isLastInCategory: i == cat.rows.length - 1,
            ));
          }
        } else {
          for (int i = 0; i < cat.rows.length; i++) {
            flat.add(_MovementDetailedRowEntry(
              row: cat.rows[i],
              isEven: i % 2 == 0,
            ));
          }
          flat.add(_MovementDetailedFooterEntry(category: cat));
        }
      }
    }

    return SliverList.builder(
      itemCount: flat.length,
      itemBuilder: (context, index) {
        final entry = flat[index];
        if (entry is _MovementCategoryHeaderEntry) {
          final cat = entry.category;
          final bool isZero = ReportStyles.isZeroMT(cat.totalClosing);
          final Color semanticColor = isNegativeDisplayMT(cat.totalClosing)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen;
          final bool hasBody = entry.isExpanded;

          return Container(
            key: PageStorageKey('movement_cat_${entry.isDetailed}_${cat.name}'),
            margin: EdgeInsets.only(bottom: hasBody ? 0 : ReportStyles.cardGap),
            decoration: BoxDecoration(
              color: ReportStyles.surface,
              borderRadius: hasBody
                  ? const BorderRadius.vertical(
                      top: Radius.circular(ReportStyles.cardRadius),
                    )
                  : BorderRadius.circular(ReportStyles.cardRadius),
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
                        entry.isDetailed ? ReportStyles.minTouchTarget : 54,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: entry.isDetailed ? 14 : 16,
                      vertical: entry.isDetailed ? 10 : 14,
                    ),
                    child: Row(
                      children: [
                        if (entry.isDetailed) ...[
                          ReportStyles.movementIconBadge(
                            icon: Icons.swap_vert_rounded,
                            semanticColor: semanticColor,
                            isZero: isZero,
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: entry.isDetailed
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      cat.name.toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ReportStyles.cardTitleStyle,
                                    ),
                                    const SizedBox(height: 2),
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 2,
                                      children: [
                                        const Text('General',
                                            style: ReportStyles.captionStyle),
                                        const Text('·',
                                            style: ReportStyles.captionStyle),
                                        Text(
                                          activeOnly
                                              ? '${cat.rows.length} active / ${cat.rawRowCount} sizes'
                                              : '${cat.rawRowCount} sizes',
                                          style: ReportStyles.captionStyle,
                                        ),
                                      ],
                                    ),
                                  ],
                                )
                              : Text(
                                  cat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: ReportStyles.textPrimary,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatDisplayMT(cat.totalClosing, includeUnit: false),
                          textAlign: TextAlign.right,
                          style: ReportStyles.figure(
                            color: semanticColor,
                            isZero: isZero,
                            fontSize: entry.isDetailed ? 14 : 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: entry.isExpanded
                              ? (entry.isDetailed ? 0.5 : 0.25)
                              : 0.0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            entry.isDetailed
                                ? Icons.keyboard_arrow_down_rounded
                                : Icons.chevron_right_rounded,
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

        if (entry is _MovementEmptyCategoryEntry) {
          return Container(
            margin: const EdgeInsets.only(bottom: ReportStyles.cardGap),
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: ReportStyles.surface,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(ReportStyles.cardRadius),
              ),
              border: Border(
                top: BorderSide(color: ReportStyles.border, width: 1),
                left: BorderSide(color: ReportStyles.border, width: 1),
                right: BorderSide(color: ReportStyles.border, width: 1),
                bottom: BorderSide(color: ReportStyles.border, width: 1),
              ),
            ),
            child: Center(
              child: Text(
                'No stock movements recorded for ${entry.categoryName} on this date.',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ReportStyles.textSecondary,
                ),
              ),
            ),
          );
        }

        if (entry is _MovementSummarySubHeaderEntry) {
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
            child: buildSummarySubHeader(),
          );
        }

        if (entry is _MovementSummaryRowEntry) {
          return Container(
            margin: EdgeInsets.only(
              bottom: entry.isLastInCategory ? ReportStyles.cardGap : 0,
            ),
            decoration: BoxDecoration(
              color: ReportStyles.surface,
              borderRadius: entry.isLastInCategory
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
                bottom: entry.isLastInCategory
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
                entry.isLastInCategory ? 12 : 0,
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
                  buildSummaryRowTile(entry.row),
                ],
              ),
            ),
          );
        }

        if (entry is _MovementDetailedRowEntry) {
          final row = entry.row;
          final bool closingZero = (row.closing * 1000).round() == 0;
          final bool inZero = (row.inward.abs() * 1000).round() == 0;
          final bool outZero = (row.outward.abs() * 1000).round() == 0;

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: entry.isEven ? Colors.white : const Color(0xFFFAFAFA),
              border: const Border(
                top: BorderSide(color: ReportStyles.divider, width: 1),
                left: BorderSide(color: ReportStyles.border, width: 1),
                right: BorderSide(color: ReportStyles.border, width: 1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${row.index}.',
                      style: ReportStyles.figure(
                        color: ReportStyles.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        appendKgSuffix(row.itemName, row.sizeLabel),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: ReportStyles.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatDisplayMT(row.closing, includeUnit: false),
                          style: ReportStyles.figure(
                            color: isNegativeDisplayMT(row.closing)
                                ? ReportStyles.outwardRed
                                : ReportStyles.inwardGreen,
                            isZero: closingZero,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text('Closing', style: ReportStyles.captionStyle),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Open: ${formatDisplayMT(row.opening, includeUnit: false)}',
                      style: ReportStyles.figure(
                        color: ReportStyles.textSecondary,
                        isZero: ReportStyles.isZeroMT(row.opening),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      inZero
                          ? 'In: -'
                          : 'In: ${formatDisplayMT(row.inward, unsigned: true, includeUnit: false)}',
                      style: ReportStyles.figure(
                        color: ReportStyles.inwardGreen,
                        isZero: inZero,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      outZero
                          ? 'Out: -'
                          : 'Out: ${formatDisplayMT(row.outward, unsigned: true, includeUnit: false)}',
                      style: ReportStyles.figure(
                        color: ReportStyles.textPrimary,
                        isZero: outZero,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        final footer = entry as _MovementDetailedFooterEntry;
        final cat = footer.category;
        return Container(
          margin: const EdgeInsets.only(bottom: ReportStyles.cardGap),
          decoration: const BoxDecoration(
            color: Color(0xFFF1F5F9),
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(ReportStyles.cardRadius),
            ),
            border: Border(
              top: BorderSide(
                color: ReportStyles.border,
                width: 0,
                style: BorderStyle.none,
              ),
              left: BorderSide(color: ReportStyles.border, width: 1),
              right: BorderSide(color: ReportStyles.border, width: 1),
              bottom: BorderSide(color: ReportStyles.border, width: 1),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 1, thickness: 1, color: Color(0xFFCBD5E1)),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Text(
                      'TOTAL',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ReportStyles.textPrimary,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 10,
                        runSpacing: 2,
                        children: [
                          Text(
                            'In ${formatDisplayMT(cat.totalInward, unsigned: true, includeUnit: false)}',
                            style: ReportStyles.figure(
                              color: ReportStyles.inwardGreen,
                              isZero: ReportStyles.isZeroMT(cat.totalInward),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Out ${formatDisplayMT(cat.totalOutward, unsigned: true, includeUnit: false)}',
                            style: ReportStyles.figure(
                              color: ReportStyles.textPrimary,
                              isZero: ReportStyles.isZeroMT(cat.totalOutward),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Close ${formatDisplayMT(cat.totalClosing, includeUnit: false)}',
                            style: ReportStyles.figure(
                              color: isNegativeDisplayMT(cat.totalClosing)
                                  ? ReportStyles.outwardRed
                                  : ReportStyles.inwardGreen,
                              isZero: ReportStyles.isZeroMT(cat.totalClosing),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  State<EnterpriseStockMovementTable> createState() =>
      _EnterpriseStockMovementTableState();
}

class _EnterpriseStockMovementTableState
    extends State<EnterpriseStockMovementTable> {
  String? _selectedCategory;
  final Set<String> _expandedSummaryCategories = {};

  void _showColorLegend(BuildContext context) {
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
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: ReportStyles.inwardGreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Green: Inward or positive closing stock',
                      style: ReportStyles.bodyStyle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: ReportStyles.outwardRed,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Red: Outward or negative closing stock',
                      style: ReportStyles.bodyStyle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: ReportStyles.zeroMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Grey: Zero quantity (0.000)',
                      style: ReportStyles.bodyStyle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.groupedReport.isEmpty) {
      return widget.emptyState ??
          const Center(
            child: Padding(
              padding: EdgeInsets.all(48.0),
              child: Text(
                'No stock movement data found',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          );
    }

    // Sort categories canonically using ItemOrderUtil
    final List<String> sortedCategories = widget.groupedReport.keys.toList()
      ..sort(ItemOrderUtil.compare);

    // Auto-select category with priority to categories that actually have stock/movement
    if (_selectedCategory == null ||
        !sortedCategories.contains(_selectedCategory)) {
      String? firstWithStock;
      for (final cat in sortedCategories) {
        final entries =
            widget.groupedReport[cat]?.values.expand((list) => list).toList() ??
                [];
        final double closing = entries.fold(0.0, (s, e) => s + e.closing);
        final bool hasMov = entries
            .any((e) => e.inQty.abs() > 0.0001 || e.outQty.abs() > 0.0001);
        if (closing.abs() > 0.0001 || hasMov) {
          firstWithStock = cat;
          break;
        }
      }
      _selectedCategory = firstWithStock ?? sortedCategories.first;
    } else {
      final currentEntries = widget.groupedReport[_selectedCategory]?.values
              .expand((list) => list)
              .toList() ??
          [];
      final double currentClosing =
          currentEntries.fold(0.0, (s, e) => s + e.closing);
      final bool currentHasMov = currentEntries
          .any((e) => e.inQty.abs() > 0.0001 || e.outQty.abs() > 0.0001);
      if (currentClosing.abs() <= 0.0001 && !currentHasMov) {
        for (final cat in sortedCategories) {
          final entries = widget.groupedReport[cat]?.values
                  .expand((list) => list)
                  .toList() ??
              [];
          final double closing = entries.fold(0.0, (s, e) => s + e.closing);
          final bool hasMov = entries
              .any((e) => e.inQty.abs() > 0.0001 || e.outQty.abs() > 0.0001);
          if (closing.abs() > 0.0001 || hasMov) {
            _selectedCategory = cat;
            break;
          }
        }
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;

        // Summary mode renders clean category cards across both mobile and desktop
        if (!widget.isDetailed) {
          return _buildSummaryCardsView(sortedCategories, width);
        }

        // Desktop Split View (>= 960px)
        if (width >= ReportStyles.desktopBreakpoint) {
          return _buildDesktopSplitView(sortedCategories);
        }

        // Mobile / Tablet Expandable Category Cards (< 960px)
        return _buildMobileTabletView(sortedCategories, width);
      },
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // SUMMARY CATEGORY CARDS VIEW (< 960px: 1 col | >= 960px: 2-3 cols)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildSummaryCardsView(
      List<String> sortedCategories, double availableWidth) {
    final bool isWide = availableWidth >= ReportStyles.desktopBreakpoint;
    final allGroupEntries = widget.groupedReport.values
        .expand((m) => m.values.expand((list) => list))
        .toList();
    final double grandClosingStock =
        allGroupEntries.fold(0.0, (sum, e) => sum + e.closing);
    final int totalVisibleRows = sortedCategories.fold<int>(0, (sum, cat) {
      final flat = _flattenCategoryItems(widget.groupedReport[cat] ?? {});
      return sum +
          (widget.activeOnly
              ? flat.where((r) => r.hasMovement).length
              : flat.length);
    });

    final cards = [
      for (final category in sortedCategories)
        Builder(
          builder: (context) {
            final rawRows =
                _flattenCategoryItems(widget.groupedReport[category] ?? {});
            final displayRows = widget.activeOnly
                ? rawRows.where((r) => r.hasMovement).toList()
                : rawRows;
            final entries = widget.groupedReport[category]?.values
                    .expand((list) => list)
                    .toList() ??
                [];
            final double totalClosing =
                entries.fold(0.0, (sum, e) => sum + e.closing);
            final bool isZero = ReportStyles.isZeroMT(totalClosing);
            final Color semanticColor = isNegativeDisplayMT(totalClosing)
                ? ReportStyles.outwardRed
                : ReportStyles.inwardGreen;
            final bool isExpanded =
                _expandedSummaryCategories.contains(category);

            return ReportStyles.summaryCategoryCard(
              title: category,
              valueText: formatDisplayMT(totalClosing, includeUnit: false),
              semanticColor: semanticColor,
              isZero: isZero,
              hasDrillDown: true,
              isExpanded: isExpanded,
              margin: isWide
                  ? EdgeInsets.zero
                  : const EdgeInsets.only(bottom: ReportStyles.cardGap),
              onTap: () {
                setState(() {
                  _selectedCategory = category;
                  if (isExpanded) {
                    _expandedSummaryCategories.remove(category);
                  } else {
                    _expandedSummaryCategories.add(category);
                  }
                });
              },
              expandedChild: displayRows.isEmpty
                  ? null
                  : Padding(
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
                          EnterpriseStockMovementTable.buildSummarySubHeader(),
                          for (final r in displayRows) ...[
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: ReportStyles.divider,
                            ),
                            EnterpriseStockMovementTable.buildSummaryRowTile(r),
                          ],
                        ],
                      ),
                    ),
            );
          },
        ),
    ];

    final String skuText =
        '$totalVisibleRows ${totalVisibleRows == 1 ? 'SKU' : 'SKUs'}';
    final String catText =
        '${sortedCategories.length} ${sortedCategories.length == 1 ? 'category' : 'categories'}';
    final String footerSummaryText = '$skuText · $catText';

    final Widget gridList = ReportStyles.responsiveCardGridList(
      availableWidth: availableWidth,
      items: cards,
      tabletColumns: 2,
      desktopColumns: 3,
      spacing: 12,
    );

    final Widget refreshable = widget.onRefresh != null
        ? RefreshIndicator(
            color: ReportStyles.brandRed,
            onRefresh: widget.onRefresh!,
            child: gridList,
          )
        : gridList;

    return Column(
      children: [
        ReportStyles.kpiHeader(
          label: 'Total Closing Stock (MT)',
          valueText: formatDisplayMT(grandClosingStock, includeUnit: false),
          countLabel: footerSummaryText,
          onInfoTap: () => _showColorLegend(context),
          valueColor: isNegativeDisplayMT(grandClosingStock)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroMT(grandClosingStock),
        ),
        Expanded(child: refreshable),
        if (widget.onExportPdf != null)
          ReportBottomActionBar(
            barKey: const Key('stock_movement_total_qty_bottom_bar'),
            summaryText: footerSummaryText,
            onExportPdf: widget.onExportPdf,
            isPdfLoading: widget.isPdfLoading,
          ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // DESKTOP MASTER-DETAIL SPLIT VIEW (>= 1024px)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildDesktopSplitView(List<String> sortedCategories) {
    final activeCat = _selectedCategory ?? sortedCategories.first;
    final categoryItems = widget.groupedReport[activeCat] ?? {};
    final rawRowDataList = _flattenCategoryItems(categoryItems);
    final rowDataList = widget.activeOnly
        ? rawRowDataList.where((r) => r.hasMovement).toList()
        : rawRowDataList;

    final allEntries = categoryItems.values.expand((list) => list).toList();
    final double totalOpening =
        allEntries.fold(0.0, (sum, e) => sum + e.opening);
    final double totalInward = allEntries.fold(0.0, (sum, e) => sum + e.inQty);
    final double totalOutward =
        allEntries.fold(0.0, (sum, e) => sum + e.outQty);
    final double totalClosing =
        allEntries.fold(0.0, (sum, e) => sum + e.closing);

    final allGroupEntries = widget.groupedReport.values
        .expand((m) => m.values.expand((list) => list))
        .toList();
    final double grandClosingStock =
        allGroupEntries.fold(0.0, (sum, e) => sum + e.closing);
    final int totalVisibleRows = sortedCategories.fold<int>(0, (sum, cat) {
      final flat = _flattenCategoryItems(widget.groupedReport[cat] ?? {});
      return sum +
          (widget.activeOnly
              ? flat.where((r) => r.hasMovement).length
              : flat.length);
    });

    final String desktopSkuText =
        '$totalVisibleRows ${totalVisibleRows == 1 ? 'SKU' : 'SKUs'}';
    final String desktopCatText =
        '${sortedCategories.length} ${sortedCategories.length == 1 ? 'category' : 'categories'}';

    return Column(
      children: [
        ReportStyles.kpiHeader(
          label: 'Total Closing Stock (MT)',
          valueText: formatDisplayMT(grandClosingStock, includeUnit: false),
          countLabel:
              '$totalVisibleRows ${totalVisibleRows == 1 ? 'item' : 'items'}',
          onInfoTap: () => _showColorLegend(context),
          valueColor: isNegativeDisplayMT(grandClosingStock)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroMT(grandClosingStock),
        ),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Left Sidebar (270px fixed) ──
                SizedBox(
                  width: 270,
                  child: Container(
                    color: const Color(0xFFFAFAFA),
                    child: Column(
                      children: [
                        // Sidebar Header
                        Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              bottom: BorderSide(
                                  color: Color(0xFFE2E8F0), width: 1.0),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'CATEGORIES',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF475569),
                                  letterSpacing: 0.6,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${sortedCategories.length}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Category List
                        Expanded(
                          child: ListView.builder(
                            physics: const BouncingScrollPhysics(),
                            itemCount: sortedCategories.length,
                            itemBuilder: (context, index) {
                              final cat = sortedCategories[index];
                              final isSelected = cat == activeCat;
                              final items = widget.groupedReport[cat] ?? {};
                              final entries =
                                  items.values.expand((list) => list).toList();
                              final double catClosing = entries.fold(
                                  0.0, (sum, e) => sum + e.closing);
                              final rawItems = _flattenCategoryItems(items);
                              final int activeCount =
                                  rawItems.where((r) => r.hasMovement).length;

                              return _buildCategorySidebarRow(
                                category: cat,
                                sizeCount: rawItems.length,
                                activeCount: activeCount,
                                netTonnage: catClosing,
                                isSelected: isSelected,
                                onTap: () {
                                  setState(() => _selectedCategory = cat);
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Divider ──
                const VerticalDivider(
                    width: 1, thickness: 1, color: Color(0xFFE2E8F0)),

                // ── Right Data Pane (Expanded) ──
                Expanded(
                  child: Container(
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Active Category Top Header Banner
                        _buildRightPaneCategoryHeader(
                          category: activeCat,
                          sizeCount: rawRowDataList.length,
                          activeCount: rowDataList.length,
                          totalOpening: totalOpening,
                          totalInward: totalInward,
                          totalOutward: totalOutward,
                          totalClosing: totalClosing,
                          onExportPdf: widget.onExportCategoryPdf != null
                              ? () => widget.onExportCategoryPdf!(
                                  activeCat, categoryItems)
                              : null,
                          isDownloading:
                              widget.categoryDownloading[activeCat] == true,
                        ),

                        // Table Header
                        _buildDenseTableHeader(),

                        // Table Body
                        Expanded(
                          child: rowDataList.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24.0),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: const Color(0xFFE2E8F0)),
                                          ),
                                          child: const Icon(
                                            Icons.inbox_outlined,
                                            size: 28,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          'No stock movements recorded for $activeCat on this date.',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: rowDataList.length,
                                  itemBuilder: (context, index) {
                                    final row = rowDataList[index];
                                    final reindexedRow = widget.activeOnly
                                        ? row.copyWith(index: index + 1)
                                        : row;
                                    return _buildDenseTableRow(
                                      row: reindexedRow,
                                      isEven: index % 2 == 0,
                                    );
                                  },
                                ),
                        ),

                        // Table Footer (Totals)
                        _buildDenseTableFooter(
                          totalOpening: totalOpening,
                          totalInward: totalInward,
                          totalOutward: totalOutward,
                          totalClosing: totalClosing,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.onExportPdf != null)
          ReportBottomActionBar(
            barKey: const Key('stock_movement_total_qty_bottom_bar'),
            summaryText: '$desktopSkuText · $desktopCatText',
            onExportPdf: widget.onExportPdf,
            isPdfLoading: widget.isPdfLoading,
          ),
      ],
    );
  }

  // Sidebar Row Widget
  Widget _buildCategorySidebarRow({
    required String category,
    required int sizeCount,
    int? activeCount,
    required double netTonnage,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? ReportStyles.trackBg : Colors.transparent,
          border: Border(
            left: BorderSide(
              color:
                  isSelected ? ReportStyles.activeControl : Colors.transparent,
              width: 3.5,
            ),
            bottom: const BorderSide(color: Color(0xFFF1F5F9), width: 1.0),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    category.toUpperCase(),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w700,
                      color: ReportStyles.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (widget.activeOnly && activeCount != null)
                        ? 'General · $activeCount active / $sizeCount sizes'
                        : 'General · $sizeCount sizes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? ReportStyles.textPrimary
                          : ReportStyles.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatDisplayMT(netTonnage, includeUnit: false),
              style: ReportStyles.figure(
                color: isNegativeDisplayMT(netTonnage)
                    ? ReportStyles.outwardRed
                    : ReportStyles.inwardGreen,
                isZero: ReportStyles.isZeroMT(netTonnage),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: isSelected
                  ? ReportStyles.activeControl
                  : const Color(0xFFCBD5E1),
            ),
          ],
        ),
      ),
    );
  }

  // Right Pane Category Header
  Widget _buildRightPaneCategoryHeader({
    required String category,
    required int sizeCount,
    int? activeCount,
    required double totalOpening,
    required double totalInward,
    required double totalOutward,
    required double totalClosing,
    required VoidCallback? onExportPdf,
    required bool isDownloading,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      child: Row(
        children: [
          // Category Title & Count
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.category_outlined,
                    size: 14, color: Color(0xFF475569)),
                const SizedBox(width: 6),
                Text(
                  category.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Text(
              (widget.activeOnly && activeCount != null)
                  ? '$activeCount active / $sizeCount sizes'
                  : '$sizeCount sizes',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                _buildPillSummaryItem(
                    'Opening',
                    formatDisplayMT(totalOpening, includeUnit: false),
                    const Color(0xFF475569)),
                _buildPillSummaryItem(
                    'In',
                    formatDisplayMT(totalInward,
                        unsigned: true, includeUnit: false),
                    const Color(0xFF16A34A)),
                _buildPillSummaryItem(
                    'Out',
                    formatDisplayMT(totalOutward,
                        unsigned: true, includeUnit: false),
                    const Color(0xFFDC2626)),
                _buildPillSummaryItem(
                    'Closing (MT)',
                    formatDisplayMT(totalClosing, includeUnit: false),
                    isNegativeDisplayMT(totalClosing)
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF16A34A),
                    isBold: true),
                if (onExportPdf != null)
                  isDownloading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFD32F2F),
                          ),
                        )
                      : Tooltip(
                          message: 'Export $category Summary',
                          child: InkWell(
                            onTap: onExportPdf,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(6),
                                border:
                                    Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.picture_as_pdf_outlined,
                                      size: 14, color: Color(0xFFD32F2F)),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$category PDF',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFD32F2F),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillSummaryItem(String label, String value, Color color,
      {bool isBold = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF64748B),
          ),
        ),
        Text(
          value,
          style: ReportStyles.figure(
            color: color,
            fontSize: 12,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // STREAMLINED TABLE DATA DENSITY (38px Row Heights, Strict 6 Columns)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildDenseTableHeader() {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '#',
              textAlign: TextAlign.center,
              style: ReportStyles.captionStyle,
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: Text(
              'SIZE & SECTION',
              textAlign: TextAlign.left,
              style: ReportStyles.captionStyle,
            ),
          ),
          SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              'OPENING',
              textAlign: TextAlign.right,
              style: ReportStyles.captionStyle,
            ),
          ),
          SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              'INWARD',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ReportStyles.inwardGreen,
              ),
            ),
          ),
          SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              'OUTWARD',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ReportStyles.outwardRed,
              ),
            ),
          ),
          SizedBox(width: 10),
          SizedBox(
            width: 108,
            child: Text(
              'CLOSING (MT)',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ReportStyles.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDenseTableRow({
    required MovementRowData row,
    required bool isEven,
  }) {
    final bool isNegative = row.closing < 0;
    final displayLabel = EnterpriseStockMovementTable.appendKgSuffix(
        row.itemName, row.sizeLabel);

    return Container(
      constraints: const BoxConstraints(minHeight: 42),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isNegative
            ? const Color(0xFFFEF2F2)
            : (isEven ? Colors.white : const Color(0xFFF8FAFC)),
        border: const Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      child: Row(
        children: [
          // 1. Index #
          SizedBox(
            width: 36,
            child: Text(
              '${row.index}',
              textAlign: TextAlign.center,
              style: ReportStyles.figure(
                color: ReportStyles.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // 2. Size & Section
          Expanded(
            flex: 4,
            child: Text(
              displayLabel,
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isNegative
                    ? ReportStyles.outwardRed
                    : ReportStyles.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),

          // 3. Opening
          SizedBox(
            width: 92,
            child: Text(
              (row.opening * 1000).round() == 0
                  ? '-'
                  : formatDisplayMT(row.opening, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: ReportStyles.textSecondary,
                isZero: (row.opening * 1000).round() == 0,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // 4. Inward
          SizedBox(
            width: 92,
            child: Text(
              (row.inward.abs() * 1000).round() == 0
                  ? '-'
                  : formatDisplayMT(row.inward,
                      unsigned: true, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: ReportStyles.inwardGreen,
                isZero: (row.inward.abs() * 1000).round() == 0,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // 5. Outward
          SizedBox(
            width: 92,
            child: Text(
              (row.outward.abs() * 1000).round() == 0
                  ? '-'
                  : formatDisplayMT(row.outward,
                      unsigned: true, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: ReportStyles.outwardRed,
                isZero: (row.outward.abs() * 1000).round() == 0,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // 6. Net / Closing
          SizedBox(
            width: 108,
            child: Text(
              formatDisplayMT(row.closing, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: isNegativeDisplayMT(row.closing)
                    ? ReportStyles.outwardRed
                    : ReportStyles.inwardGreen,
                isZero: (row.closing * 1000).round() == 0,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDenseTableFooter({
    required double totalOpening,
    required double totalInward,
    required double totalOutward,
    required double totalClosing,
  }) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xFFF1F5F9),
        border: Border(
          top: BorderSide(color: Color(0xFFCBD5E1), width: 1.0),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 36),
          const SizedBox(width: 8),
          const Expanded(
            flex: 4,
            child: Text(
              'TOTAL',
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ReportStyles.textPrimary,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              formatDisplayMT(totalOpening, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: ReportStyles.textSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              (totalInward.abs() * 1000).round() == 0
                  ? '-'
                  : formatDisplayMT(totalInward,
                      unsigned: true, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: ReportStyles.inwardGreen,
                isZero: (totalInward.abs() * 1000).round() == 0,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              (totalOutward.abs() * 1000).round() == 0
                  ? '-'
                  : formatDisplayMT(totalOutward,
                      unsigned: true, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: ReportStyles.outwardRed,
                isZero: (totalOutward.abs() * 1000).round() == 0,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 108,
            child: Text(
              formatDisplayMT(totalClosing, includeUnit: false),
              textAlign: TextAlign.right,
              style: ReportStyles.figure(
                color: isNegativeDisplayMT(totalClosing)
                    ? ReportStyles.outwardRed
                    : ReportStyles.inwardGreen,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // MOBILE / TABLET SINGLE STREAMLINED TABLE (< 1024px)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildMobileTabletView(
      List<String> sortedCategories, double availableWidth) {
    const double minTableWidth = 570.0;
    final bool needsHorizontalScroll = availableWidth < minTableWidth;

    final Widget content = ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.only(top: 2, bottom: 16),
      itemCount: sortedCategories.length,
      itemBuilder: (context, index) {
        final category = sortedCategories[index];
        final categoryItems = widget.groupedReport[category] ?? {};
        final rawRowDataList = _flattenCategoryItems(categoryItems);
        final rowDataList = widget.activeOnly
            ? rawRowDataList.where((r) => r.hasMovement).toList()
            : rawRowDataList;
        final allEntries = categoryItems.values.expand((list) => list).toList();
        final double totalClosing =
            allEntries.fold(0.0, (sum, e) => sum + e.closing);
        final double totalOpening =
            allEntries.fold(0.0, (sum, e) => sum + e.opening);
        final double totalInward =
            allEntries.fold(0.0, (sum, e) => sum + e.inQty);
        final double totalOutward =
            allEntries.fold(0.0, (sum, e) => sum + e.outQty);
        final bool isExpanded = widget.expandedCategories.contains(category);

        final Widget innerTable = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDenseTableHeader(),
            ...rowDataList.asMap().entries.map((entry) {
              final idx = entry.key;
              final row = entry.value;
              final reindexedRow =
                  widget.activeOnly ? row.copyWith(index: idx + 1) : row;
              return _buildDenseTableRow(
                row: reindexedRow,
                isEven: idx % 2 == 0,
              );
            }),
            _buildDenseTableFooter(
              totalOpening: totalOpening,
              totalInward: totalInward,
              totalOutward: totalOutward,
              totalClosing: totalClosing,
            ),
          ],
        );

        final bool isZero = ReportStyles.isZeroMT(totalClosing);
        final Color semanticColor = isNegativeDisplayMT(totalClosing)
            ? ReportStyles.outwardRed
            : ReportStyles.inwardGreen;

        return ReportStyles.card(
          padding: EdgeInsets.zero,
          clip: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Expandable Category Header (48dp target, never clipped)
              InkWell(
                onTap: () => widget.onCategoryToggle(category),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                      minHeight: ReportStyles.minTouchTarget),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        ReportStyles.movementIconBadge(
                          icon: Icons.swap_vert_rounded,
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
                                category.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ReportStyles.cardTitleStyle,
                              ),
                              const SizedBox(height: 2),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 2,
                                children: [
                                  const Text(
                                    'General',
                                    style: ReportStyles.captionStyle,
                                  ),
                                  const Text(
                                    '·',
                                    style: ReportStyles.captionStyle,
                                  ),
                                  Text(
                                    widget.activeOnly
                                        ? '${rowDataList.length} active / ${rawRowDataList.length} sizes'
                                        : '${rawRowDataList.length} sizes',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ReportStyles.captionStyle,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatDisplayMT(totalClosing, includeUnit: false),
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
                            color: ReportStyles.textSecondary,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Smoothly Animated Detailed Table
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 200),
                crossFadeState: isExpanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                firstChild: const SizedBox.shrink(),
                secondChild: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: ReportStyles.border,
                    ),
                    if (rowDataList.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Center(
                          child: Text(
                            'No stock movements recorded for $category on this date.',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ReportStyles.textSecondary,
                            ),
                          ),
                        ),
                      )
                    else if (needsHorizontalScroll)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: SizedBox(
                          width: minTableWidth,
                          child: innerTable,
                        ),
                      )
                    else
                      innerTable,
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );

    final allGroupEntries = widget.groupedReport.values
        .expand((m) => m.values.expand((list) => list))
        .toList();
    final double grandClosingStock =
        allGroupEntries.fold(0.0, (sum, e) => sum + e.closing);
    final int totalVisibleRows = sortedCategories.fold<int>(0, (sum, cat) {
      final flat = _flattenCategoryItems(widget.groupedReport[cat] ?? {});
      return sum +
          (widget.activeOnly
              ? flat.where((r) => r.hasMovement).length
              : flat.length);
    });

    final Widget refreshable = widget.onRefresh != null
        ? RefreshIndicator(
            color: ReportStyles.brandRed,
            onRefresh: widget.onRefresh!,
            child: content,
          )
        : content;

    final String mobileSkuText =
        '$totalVisibleRows ${totalVisibleRows == 1 ? 'SKU' : 'SKUs'}';
    final String mobileCatText =
        '${sortedCategories.length} ${sortedCategories.length == 1 ? 'category' : 'categories'}';

    return Column(
      children: [
        ReportStyles.kpiHeader(
          label: 'Total Closing Stock (MT)',
          valueText: formatDisplayMT(grandClosingStock, includeUnit: false),
          countLabel:
              '$totalVisibleRows ${totalVisibleRows == 1 ? 'item' : 'items'}',
          onInfoTap: () => _showColorLegend(context),
          valueColor: isNegativeDisplayMT(grandClosingStock)
              ? ReportStyles.outwardRed
              : ReportStyles.inwardGreen,
          isZero: ReportStyles.isZeroMT(grandClosingStock),
        ),
        Expanded(child: refreshable),
        if (widget.onExportPdf != null)
          ReportBottomActionBar(
            barKey: const Key('stock_movement_total_qty_bottom_bar'),
            summaryText: '$mobileSkuText · $mobileCatText',
            onExportPdf: widget.onExportPdf,
            isPdfLoading: widget.isPdfLoading,
          ),
      ],
    );
  }

  List<MovementRowData> _flattenCategoryItems(
      Map<String, List<StockMovementEntry>> items) {
    final List<MovementRowData> list = [];
    int idx = 1;

    items.forEach((itemGroupKey, entryList) {
      for (final entry in entryList) {
        if (entry.sizes.isNotEmpty) {
          for (final size in entry.sizes) {
            list.add(MovementRowData(
              index: idx++,
              itemName: entry.item,
              sizeLabel: size.label,
              opening: size.opening,
              inward: size.inQty,
              outward: size.outQty,
              closing: size.closing,
            ));
          }
        } else {
          list.add(MovementRowData(
            index: idx++,
            itemName: entry.item,
            sizeLabel: entry.size,
            opening: entry.opening,
            inward: entry.inQty,
            outward: entry.outQty,
            closing: entry.closing,
          ));
        }
      }
    });

    return list;
  }
}

class StockMovementCategoryComputed {
  final String name;
  final int rawRowCount;
  final List<MovementRowData> rows;
  final double totalOpening;
  final double totalInward;
  final double totalOutward;
  final double totalClosing;

  const StockMovementCategoryComputed({
    required this.name,
    required this.rawRowCount,
    required this.rows,
    required this.totalOpening,
    required this.totalInward,
    required this.totalOutward,
    required this.totalClosing,
  });
}

class StockMovementComputedData {
  final List<StockMovementCategoryComputed> categories;
  final double grandOpening;
  final double grandInward;
  final double grandOutward;
  final double grandClosing;
  final int totalVisibleRows;

  const StockMovementComputedData({
    required this.categories,
    required this.grandOpening,
    required this.grandInward,
    required this.grandOutward,
    required this.grandClosing,
    required this.totalVisibleRows,
  });

  String headerCountLabel({required bool isDetailed}) {
    if (isDetailed) {
      return '$totalVisibleRows ${totalVisibleRows == 1 ? 'item' : 'items'}';
    }
    final skuText =
        '$totalVisibleRows ${totalVisibleRows == 1 ? 'SKU' : 'SKUs'}';
    final catText =
        '${categories.length} ${categories.length == 1 ? 'category' : 'categories'}';
    return '$skuText · $catText';
  }
}

sealed class _MovementSliverEntry {
  const _MovementSliverEntry();
}

class _MovementCategoryHeaderEntry extends _MovementSliverEntry {
  final StockMovementCategoryComputed category;
  final bool isExpanded;
  final bool isDetailed;

  const _MovementCategoryHeaderEntry({
    required this.category,
    required this.isExpanded,
    required this.isDetailed,
  });
}

class _MovementEmptyCategoryEntry extends _MovementSliverEntry {
  final String categoryName;
  const _MovementEmptyCategoryEntry({required this.categoryName});
}

class _MovementSummarySubHeaderEntry extends _MovementSliverEntry {
  const _MovementSummarySubHeaderEntry();
}

class _MovementSummaryRowEntry extends _MovementSliverEntry {
  final MovementRowData row;
  final bool isLastInCategory;

  const _MovementSummaryRowEntry({
    required this.row,
    required this.isLastInCategory,
  });
}

class _MovementDetailedRowEntry extends _MovementSliverEntry {
  final MovementRowData row;
  final bool isEven;

  const _MovementDetailedRowEntry({
    required this.row,
    required this.isEven,
  });
}

class _MovementDetailedFooterEntry extends _MovementSliverEntry {
  final StockMovementCategoryComputed category;
  const _MovementDetailedFooterEntry({required this.category});
}

class MovementRowData {
  final int index;
  final String itemName;
  final String sizeLabel;
  final double opening;
  final double inward;
  final double outward;
  final double closing;

  MovementRowData({
    required this.index,
    required this.itemName,
    required this.sizeLabel,
    required this.opening,
    required this.inward,
    required this.outward,
    required this.closing,
  });

  bool get hasMovement =>
      opening.abs() > 0.0001 ||
      inward.abs() > 0.0001 ||
      outward.abs() > 0.0001 ||
      closing.abs() > 0.0001;

  MovementRowData copyWith({int? index}) {
    return MovementRowData(
      index: index ?? this.index,
      itemName: itemName,
      sizeLabel: sizeLabel,
      opening: opening,
      inward: inward,
      outward: outward,
      closing: closing,
    );
  }
}
