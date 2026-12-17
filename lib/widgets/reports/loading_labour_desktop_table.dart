import 'package:flutter/material.dart';

import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import 'loading_labour_format.dart';
import 'report_styles.dart';

/// Desktop summary table for Loading & Labour (>= 960px).
///
/// Renders:
/// - Sticky grouped header (`Hand (₹200/MT)`, `Crane (₹100/MT)`, `Total`)
///   with shared column widths across header, rows, and pinned footer.
/// - One scrollable area (`Key('desktop_table_loading')`) containing slim
///   `BY ACTIVITY` and `BY MATERIAL` sections.
/// - Pinned `Total labour` footer row always visible below the list.
/// - Narrow pane fallback (< [widePaneThreshold] or text scale >= 1.3)
///   using 3 stacked two-line numeric columns (`Hand`, `Crane`, `Total`).
class LoadingLabourDesktopTable extends StatelessWidget {
  final LoadingLabourResult result;
  final String movementFilter;
  final ScrollController? scrollController;

  const LoadingLabourDesktopTable({
    super.key,
    required this.result,
    required this.movementFilter,
    this.scrollController,
  });

  static const double nameMinWidth = 200.0;
  static const double numericColWidth = 96.0;
  static const double narrowColWidth = 104.0;
  static const double groupGap = 8.0;
  static const double leftPadding = 16.0;
  static const double rightPadding = 16.0;
  static const double scrollbarGutter = 12.0;

  /// Derived threshold for 6-column wide table:
  /// nameMin (200) + 6 * 96 (576) + 3 * groupGap (24) + horizontal insets (44) = 844.0 dp.
  static const double widePaneThreshold = nameMinWidth +
      (6 * numericColWidth) +
      (3 * groupGap) +
      leftPadding +
      rightPadding +
      scrollbarGutter;

  @override
  Widget build(BuildContext context) {
    final double textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isNarrow =
            constraints.maxWidth < widePaneThreshold || textScale >= 1.3;
        final _LoadingColumnSpec spec = _LoadingColumnSpec(isNarrow: isNarrow);

        final List<_LoadingListItem> items = _buildScrollItems();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStickyHeader(spec),
            Expanded(
              child: Scrollbar(
                controller: scrollController,
                thumbVisibility: true,
                child: ListView.builder(
                  key: const Key('desktop_table_loading'),
                  controller: scrollController,
                  itemCount: items.length,
                  itemBuilder: (context, index) =>
                      _buildScrollItemWidget(spec, items[index]),
                ),
              ),
            ),
            _buildPinnedFooter(spec),
          ],
        );
      },
    );
  }

  List<_LoadingListItem> _buildScrollItems() {
    final List<_LoadingListItem> items = [
      const _LoadingSectionItem(
        sectionTitle: 'BY ACTIVITY',
        nameColumnLabel: 'Activity',
      ),
      _LoadingDataItem(
        name: 'Material Inward (Unloading)',
        handMt: result.inward.handMt,
        handCharge: result.inward.handCharge,
        craneMt: result.inward.craneMt,
        craneCharge: result.inward.craneCharge,
        totalMt: result.inward.totalMt,
        totalCharge: result.inward.totalCharge,
      ),
      _LoadingDataItem(
        name: 'Material Outward (Loading)',
        handMt: result.outward.handMt,
        handCharge: result.outward.handCharge,
        craneMt: result.outward.craneMt,
        craneCharge: result.outward.craneCharge,
        totalMt: result.outward.totalMt,
        totalCharge: result.outward.totalCharge,
        showDividerBefore: true,
      ),
    ];

    if (result.byMaterial.isNotEmpty) {
      items.add(
        const _LoadingSectionItem(
          sectionTitle: 'BY MATERIAL',
          nameColumnLabel: 'Material',
        ),
      );
      for (int i = 0; i < result.byMaterial.length; i++) {
        final m = result.byMaterial[i];
        items.add(
          _LoadingDataItem(
            name: m.materialName.toUpperCase(),
            handMt: m.handMt,
            handCharge: m.handCharge,
            craneMt: m.craneMt,
            craneCharge: m.craneCharge,
            totalMt: m.totalMt,
            totalCharge: m.totalCharge,
            showDividerBefore: i > 0,
          ),
        );
      }
    }

    if (result.notSpecifiedCount > 0) {
      items.add(_LoadingUnassignedNoteItem(
        mt: result.notSpecifiedMt,
        count: result.notSpecifiedCount,
      ));
    }

    return items;
  }

  Widget _buildStickyHeader(_LoadingColumnSpec spec) {
    if (spec.isNarrow) {
      return Container(
        decoration: const BoxDecoration(
          color: ReportStyles.pageBg,
          border: Border(
            bottom: BorderSide(color: ReportStyles.border, width: 1),
          ),
        ),
        child: spec.buildRowContainer(
          verticalPadding: 10,
          child: spec.buildNarrowRow(
            nameCell: const Text(
              'Name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ReportStyles.captionStyle,
            ),
            handCell: _groupHeaderLabel(
              dotColor: ReportStyles.handWarning,
              label: LoadingRates.rateLabel('Hand'),
              alignRight: true,
            ),
            craneCell: _groupHeaderLabel(
              dotColor: ReportStyles.inwardGreen,
              label: LoadingRates.rateLabel('Crane'),
              alignRight: true,
            ),
            totalCell: const Text(
              'Total',
              key: Key('loading_header_total_rs'),
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ReportStyles.captionStyle,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: ReportStyles.pageBg,
        border: Border(
          bottom: BorderSide(color: ReportStyles.border, width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          spec.buildRowContainer(
            verticalPadding: 8,
            child: spec.buildWideGroupHeaderRow(
              handHeader: _groupHeaderLabel(
                dotColor: ReportStyles.handWarning,
                label: LoadingRates.rateLabel('Hand'),
                alignRight: true,
              ),
              craneHeader: _groupHeaderLabel(
                dotColor: ReportStyles.inwardGreen,
                label: LoadingRates.rateLabel('Crane'),
                alignRight: true,
              ),
              totalHeader: const Text(
                'Total',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ReportStyles.captionStyle,
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: ReportStyles.divider),
          spec.buildRowContainer(
            verticalPadding: 6,
            child: spec.buildWideRow(
              nameCell: const Text(
                'Name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ReportStyles.captionStyle,
              ),
              handMtCell: _subHeaderText('MT'),
              handChargeCell: _subHeaderText('₹'),
              craneMtCell: _subHeaderText('MT'),
              craneChargeCell: _subHeaderText('₹'),
              totalMtCell: _subHeaderText('MT'),
              totalChargeCell: _subHeaderText(
                '₹',
                cellKey: const Key('loading_header_total_rs'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _groupHeaderLabel({
    required Color dotColor,
    required String label,
    bool alignRight = false,
  }) {
    return Row(
      mainAxisAlignment:
          alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.max,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment:
                alignRight ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: ReportStyles.captionStyle.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _subHeaderText(String text, {Key? cellKey}) {
    return Text(
      text,
      key: cellKey,
      textAlign: TextAlign.right,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: ReportStyles.zeroMuted,
      ),
    );
  }

  Widget _buildScrollItemWidget(
      _LoadingColumnSpec spec, _LoadingListItem item) {
    if (item is _LoadingSectionItem) {
      return Container(
        decoration: const BoxDecoration(
          color: ReportStyles.pageBg,
          border: Border(
            top: BorderSide(color: ReportStyles.border, width: 1),
            bottom: BorderSide(color: ReportStyles.border, width: 1),
          ),
        ),
        child: spec.buildRowContainer(
          verticalPadding: 6,
          child: Row(
            children: [
              Text(
                item.sectionTitle,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: ReportStyles.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                item.nameColumnLabel,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: ReportStyles.zeroMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (item is _LoadingUnassignedNoteItem) {
      return Container(
        decoration: const BoxDecoration(
          color: ReportStyles.surface,
          border: Border(
            top: BorderSide(color: ReportStyles.border, width: 1),
          ),
        ),
        child: spec.buildRowContainer(
          verticalPadding: 10,
          child: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 15,
                color: ReportStyles.handWarning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${LoadingLabourFormat.unassignedMethodLabel}: '
                  '${formatDisplayMT(item.mt, unsigned: true)} '
                  '(${item.count} entries have no loading method and are not charged.)',
                  style: ReportStyles.captionStyle,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final data = item as _LoadingDataItem;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (data.showDividerBefore)
          const Divider(height: 1, thickness: 1, color: ReportStyles.divider),
        HoverTableRow(
          padding: spec.rowEdgeInsets(8),
          child: _buildNumericDataRow(
            spec: spec,
            name: data.name,
            handMt: data.handMt,
            handCharge: data.handCharge,
            craneMt: data.craneMt,
            craneCharge: data.craneCharge,
            totalMt: data.totalMt,
            totalCharge: data.totalCharge,
            isFooter: false,
          ),
        ),
      ],
    );
  }

  Widget _buildPinnedFooter(_LoadingColumnSpec spec) {
    final c = result.combined;
    return Container(
      key: const Key('loading_desktop_footer_total'),
      decoration: const BoxDecoration(
        color: ReportStyles.trackBg,
        border: Border(
          top: BorderSide(color: ReportStyles.border, width: 1.5),
        ),
      ),
      child: spec.buildRowContainer(
        verticalPadding: 10,
        child: _buildNumericDataRow(
          spec: spec,
          name: LoadingLabourFormat.totalLabourLabel,
          handMt: c.handMt,
          handCharge: c.handCharge,
          craneMt: c.craneMt,
          craneCharge: c.craneCharge,
          totalMt: c.totalMt,
          totalCharge: c.totalCharge,
          isFooter: true,
        ),
      ),
    );
  }

  Widget _buildNumericDataRow({
    required _LoadingColumnSpec spec,
    required String name,
    required double handMt,
    required double handCharge,
    required double craneMt,
    required double craneCharge,
    required double totalMt,
    required double totalCharge,
    required bool isFooter,
  }) {
    final Widget nameWidget = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: isFooter ? 13.5 : 13.5,
        fontWeight: isFooter ? FontWeight.w700 : FontWeight.w500,
        color: ReportStyles.textPrimary,
      ),
    );

    if (spec.isNarrow) {
      return spec.buildNarrowRow(
        nameCell: nameWidget,
        handCell: _twoLineCell(
          mt: handMt,
          charge: handCharge,
          isFooter: isFooter,
        ),
        craneCell: _twoLineCell(
          mt: craneMt,
          charge: craneCharge,
          isFooter: isFooter,
        ),
        totalCell: _twoLineCell(
          mt: totalMt,
          charge: totalCharge,
          isFooter: isFooter,
          chargeKey: isFooter ? const Key('loading_footer_total_rs') : null,
        ),
      );
    }

    return spec.buildWideRow(
      nameCell: nameWidget,
      handMtCell: _mtCell(handMt, isFooter: isFooter),
      handChargeCell: _chargeCell(handCharge, isFooter: isFooter),
      craneMtCell: _mtCell(craneMt, isFooter: isFooter),
      craneChargeCell: _chargeCell(craneCharge, isFooter: isFooter),
      totalMtCell: _mtCell(totalMt, isFooter: isFooter),
      totalChargeCell: _chargeCell(
        totalCharge,
        isFooter: isFooter,
        cellKey: isFooter ? const Key('loading_footer_total_rs') : null,
      ),
    );
  }

  Widget _mtCell(double mt, {required bool isFooter}) {
    final bool isZero = LoadingLabourFormat.isZeroMt(mt);
    return LoadingLabourFormat.valueText(
      LoadingLabourFormat.labourMt(mt),
      style: ReportStyles.figure(
        color: ReportStyles.zeroMuted,
        isZero: isZero,
        fontSize: 13,
        fontWeight: isFooter ? FontWeight.w600 : FontWeight.w400,
      ),
    );
  }

  Widget _chargeCell(double charge, {required bool isFooter, Key? cellKey}) {
    final bool isZero = LoadingLabourFormat.isZeroCharge(charge);
    return LoadingLabourFormat.valueText(
      LoadingLabourFormat.labourRupees(charge),
      textKey: cellKey,
      style: ReportStyles.figure(
        color: ReportStyles.textPrimary,
        isZero: isZero,
        fontSize: 13.5,
        fontWeight: isFooter ? FontWeight.w700 : FontWeight.w600,
      ),
    );
  }

  Widget _twoLineCell({
    required double mt,
    required double charge,
    required bool isFooter,
    Key? chargeKey,
  }) {
    final bool chargeZero = LoadingLabourFormat.isZeroCharge(charge);
    final bool mtZero = LoadingLabourFormat.isZeroMt(mt);
    final String formattedCharge = LoadingLabourFormat.labourRupees(charge);
    final String formattedMt =
        LoadingLabourFormat.labourMt(mt, includeUnit: true);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        LoadingLabourFormat.valueText(
          formattedCharge,
          textKey: chargeKey,
          style: ReportStyles.figure(
            color: ReportStyles.textPrimary,
            isZero: chargeZero,
            fontSize: 13,
            fontWeight: isFooter ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        const SizedBox(height: 1),
        LoadingLabourFormat.valueText(
          formattedMt,
          style: ReportStyles.figure(
            color: ReportStyles.zeroMuted,
            isZero: mtZero,
            fontSize: 11,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _LoadingColumnSpec {
  final bool isNarrow;

  const _LoadingColumnSpec({required this.isNarrow});

  EdgeInsets rowEdgeInsets(double verticalPadding) => EdgeInsets.fromLTRB(
        LoadingLabourDesktopTable.leftPadding,
        verticalPadding,
        LoadingLabourDesktopTable.rightPadding +
            LoadingLabourDesktopTable.scrollbarGutter,
        verticalPadding,
      );

  Widget buildRowContainer({
    required double verticalPadding,
    required Widget child,
  }) {
    return Padding(
      padding: rowEdgeInsets(verticalPadding),
      child: child,
    );
  }

  Widget buildWideGroupHeaderRow({
    required Widget handHeader,
    required Widget craneHeader,
    required Widget totalHeader,
  }) {
    const double groupSpan = LoadingLabourDesktopTable.numericColWidth * 2;
    return Row(
      children: [
        const Expanded(child: SizedBox.shrink()),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: groupSpan, child: handHeader),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: groupSpan, child: craneHeader),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: groupSpan, child: totalHeader),
      ],
    );
  }

  Widget buildWideRow({
    required Widget nameCell,
    required Widget handMtCell,
    required Widget handChargeCell,
    required Widget craneMtCell,
    required Widget craneChargeCell,
    required Widget totalMtCell,
    required Widget totalChargeCell,
  }) {
    const double colW = LoadingLabourDesktopTable.numericColWidth;
    return Row(
      children: [
        Expanded(child: nameCell),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: colW, child: handMtCell),
        SizedBox(width: colW, child: handChargeCell),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: colW, child: craneMtCell),
        SizedBox(width: colW, child: craneChargeCell),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: colW, child: totalMtCell),
        SizedBox(width: colW, child: totalChargeCell),
      ],
    );
  }

  Widget buildNarrowRow({
    required Widget nameCell,
    required Widget handCell,
    required Widget craneCell,
    required Widget totalCell,
  }) {
    const double colW = LoadingLabourDesktopTable.narrowColWidth;
    return Row(
      children: [
        Expanded(child: nameCell),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: colW, child: handCell),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: colW, child: craneCell),
        const SizedBox(width: LoadingLabourDesktopTable.groupGap),
        SizedBox(width: colW, child: totalCell),
      ],
    );
  }
}

abstract class _LoadingListItem {
  const _LoadingListItem();
}

class _LoadingSectionItem extends _LoadingListItem {
  final String sectionTitle;
  final String nameColumnLabel;

  const _LoadingSectionItem({
    required this.sectionTitle,
    required this.nameColumnLabel,
  });
}

class _LoadingDataItem extends _LoadingListItem {
  final String name;
  final double handMt;
  final double handCharge;
  final double craneMt;
  final double craneCharge;
  final double totalMt;
  final double totalCharge;
  final bool showDividerBefore;

  const _LoadingDataItem({
    required this.name,
    required this.handMt,
    required this.handCharge,
    required this.craneMt,
    required this.craneCharge,
    required this.totalMt,
    required this.totalCharge,
    this.showDividerBefore = false,
  });
}

class _LoadingUnassignedNoteItem extends _LoadingListItem {
  final double mt;
  final int count;

  const _LoadingUnassignedNoteItem({
    required this.mt,
    required this.count,
  });
}
