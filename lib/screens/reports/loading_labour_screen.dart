import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import '../../widgets/reports/report_styles.dart';
import '../../widgets/reports/loading_labour_format.dart';
import '../../widgets/reports/stock_reports_kpi_banner.dart';

/// Top 3-pill KPI strip for the Loading & Labour tab.
/// Delegates directly to StockReportsKpiBanner.loadingLabour for visual parity.
class LoadingLabourKpiStrip extends StatelessWidget {
  final LoadingLabourResult result;

  const LoadingLabourKpiStrip({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    return StockReportsKpiBanner.loadingLabour(result: result);
  }
}

/// Loading & Labour Sub-Report Tab.
/// Shares calm fintech card/tabular styles with Today's Summary.
class LoadingLabourTab extends StatelessWidget {
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final LoadingLabourResult result;
  final bool isDetailed;
  final String movementFilter; // 'All' | 'Inward' | 'Outward'
  final VoidCallback? onExportPdf;
  final bool isPdfLoading;

  const LoadingLabourTab({
    super.key,
    required this.isLoading,
    this.errorMessage,
    this.onRetry,
    required this.result,
    required this.isDetailed,
    required this.movementFilter,
    this.onExportPdf,
    this.isPdfLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) return ReportStyles.skeletonList();

    if (errorMessage != null) {
      return Center(
        child: ReportStyles.card(
          margin: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  size: 32, color: ReportStyles.brandRed),
              const SizedBox(height: 10),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: ReportStyles.bodyStyle
                    .copyWith(color: ReportStyles.textSecondary),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 40,
                  child: ElevatedButton.icon(
                    onPressed: onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ReportStyles.brandRed,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(ReportStyles.controlRadius),
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text(
                      'Retry',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (result.lines.isEmpty) {
      return ReportStyles.emptyCard(
        message: 'No loading entries for this period.',
        icon: Icons.engineering_outlined,
      );
    }

    return Column(
      children: [
        Expanded(
          child: isDetailed ? _buildDetailedList() : _buildSummaryList(),
        ),
        _buildStickyBottomBar(),
      ],
    );
  }

  /// Flattened lazy [SliverList.builder] for mobile (< 960px), sharing all
  /// summary and detailed card builders with standalone [LoadingLabourTab].
  static Widget buildMobileSliverList({
    required LoadingLabourResult result,
    required bool isDetailed,
    required String movementFilter,
  }) {
    if (result.lines.isEmpty) {
      return SliverToBoxAdapter(
        child: ReportStyles.emptyCard(
          message: 'No loading entries for this period.',
          icon: Icons.engineering_outlined,
        ),
      );
    }

    if (isDetailed) {
      final df = DateFormat('dd MMM, hh:mm a');
      return SliverList.builder(
        itemCount: result.lines.length,
        itemBuilder: (context, index) =>
            _buildTransactionCard(result.lines[index], df),
      );
    }

    final summaryWidgets = _summaryCardWidgets(
      result: result,
      movementFilter: movementFilter,
    );
    return SliverList.builder(
      itemCount: summaryWidgets.length,
      itemBuilder: (context, index) => summaryWidgets[index],
    );
  }

  static List<Widget> _summaryCardWidgets({
    required LoadingLabourResult result,
    required String movementFilter,
  }) {
    final normMove = movementFilter.trim().toLowerCase();
    final bool showInward = normMove == 'all' || normMove == 'inward';
    final bool showOutward = normMove == 'all' || normMove == 'outward';
    final bool showCombined = normMove == 'all';

    return [
      if (showInward)
        _buildMovementSummaryCard(
          title: 'Material Inward (Unloading)',
          breakdown: result.inward,
          accentColor: ReportStyles.inwardGreen,
        ),
      if (showOutward)
        _buildMovementSummaryCard(
          title: 'Material Outward (Loading)',
          breakdown: result.outward,
          accentColor: ReportStyles.textPrimary,
        ),
      if (showCombined)
        _buildMovementSummaryCard(
          title: LoadingLabourFormat.totalLabourLabel,
          breakdown: result.combined,
          accentColor: ReportStyles.textPrimary,
        ),
      if (result.notSpecifiedCount > 0) _buildNotSpecifiedCard(result),
      if (result.byMaterial.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 4, 2, 8),
          child: Text(
            'By Material',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: ReportStyles.textSecondary,
            ),
          ),
        ),
        for (final mat in result.byMaterial) _buildMaterialSummaryCard(mat),
      ],
    ];
  }

  Widget _buildSummaryList() {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 2, bottom: 20),
      children: _summaryCardWidgets(
        result: result,
        movementFilter: movementFilter,
      ),
    );
  }

  static Widget _buildMovementSummaryCard({
    required String title,
    required LoadingMethodBreakdown breakdown,
    required Color accentColor,
  }) {
    final bool totalZero = ReportStyles.isZeroRupees(breakdown.totalCharge);

    return ReportStyles.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ReportStyles.accentBar(accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: ReportStyles.cardTitleStyle),
              ),
              const SizedBox(width: 8),
              ReportStyles.statusPill(
                text: LoadingRates.formatRupees(breakdown.totalCharge),
                semanticColor: accentColor,
                isZero: totalZero,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: ReportStyles.divider),
          _buildMethodMetricRow(
            label: LoadingRates.rateLabel('Hand'),
            mt: breakdown.handMt,
            charge: breakdown.handCharge,
            amountColor: ReportStyles.handWarning,
          ),
          const Divider(height: 1, thickness: 1, color: ReportStyles.divider),
          _buildMethodMetricRow(
            label: LoadingRates.rateLabel('Crane'),
            mt: breakdown.craneMt,
            charge: breakdown.craneCharge,
            amountColor: ReportStyles.inwardGreen,
          ),
          Container(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: ReportStyles.border, width: 1),
              ),
            ),
            child: _buildMethodMetricRow(
              label: LoadingLabourFormat.totalLabourLabel,
              mt: breakdown.totalMt,
              charge: breakdown.totalCharge,
              amountColor: ReportStyles.textPrimary,
              isTotalRow: true,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildMethodMetricRow({
    required String label,
    required double mt,
    required double charge,
    required Color amountColor,
    bool isTotalRow = false,
  }) {
    final bool mtZero = ReportStyles.isZeroMT(mt);
    final bool chargeZero = ReportStyles.isZeroRupees(charge);
    final FontWeight weight = isTotalRow ? FontWeight.w600 : FontWeight.w500;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: weight,
                color: isTotalRow
                    ? ReportStyles.textPrimary
                    : ReportStyles.textSecondary,
              ),
            ),
          ),
          SizedBox(
            width: 92,
            child: LoadingLabourFormat.valueText(
              LoadingLabourFormat.labourMt(mt, includeUnit: true),
              style: ReportStyles.figure(
                color: ReportStyles.textSecondary,
                isZero: mtZero,
                fontSize: 12.5,
                fontWeight: isTotalRow ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 78,
            child: LoadingLabourFormat.valueText(
              LoadingLabourFormat.labourRupees(charge),
              style: ReportStyles.figure(
                color: amountColor,
                isZero: chargeZero,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildNotSpecifiedCard(LoadingLabourResult result) {
    final bool mtZero = ReportStyles.isZeroMT(result.notSpecifiedMt);
    return ReportStyles.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  LoadingLabourFormat.unassignedMethodLabel,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ReportStyles.textSecondary,
                  ),
                ),
              ),
              LoadingLabourFormat.valueText(
                LoadingLabourFormat.labourMt(result.notSpecifiedMt,
                    includeUnit: true),
                style: ReportStyles.figure(
                  color: ReportStyles.textSecondary,
                  isZero: mtZero,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${result.notSpecifiedCount} entries have no loading method and are not charged.',
            style: ReportStyles.captionStyle,
          ),
        ],
      ),
    );
  }

  static Widget _buildMaterialSummaryCard(MaterialLabourSummary mat) {
    final bool totalZero = ReportStyles.isZeroRupees(mat.totalCharge);
    final bool handZero = ReportStyles.isZeroMT(mat.handMt) &&
        ReportStyles.isZeroRupees(mat.handCharge);
    final bool craneZero = ReportStyles.isZeroMT(mat.craneMt) &&
        ReportStyles.isZeroRupees(mat.craneCharge);

    return ReportStyles.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mat.materialName.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ReportStyles.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ReportStyles.statusPill(
                text: LoadingLabourFormat.labourRupees(mat.totalCharge),
                semanticColor: ReportStyles.textPrimary,
                isZero: totalZero,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Hand',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: handZero
                            ? ReportStyles.textMuted
                            : ReportStyles.textSecondary,
                      ),
                    ),
                    LoadingLabourFormat.valueText(
                      LoadingLabourFormat.labourMt(mat.handMt,
                          includeUnit: true),
                      textAlign: TextAlign.left,
                      style: ReportStyles.figure(
                        color: ReportStyles.textSecondary,
                        isZero: handZero,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    LoadingLabourFormat.valueText(
                      LoadingLabourFormat.labourRupees(mat.handCharge),
                      textAlign: TextAlign.left,
                      style: ReportStyles.figure(
                        color: ReportStyles.handWarning,
                        isZero: handZero,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Crane',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: craneZero
                              ? ReportStyles.textMuted
                              : ReportStyles.textSecondary,
                        ),
                      ),
                      LoadingLabourFormat.valueText(
                        LoadingLabourFormat.labourMt(mat.craneMt,
                            includeUnit: true),
                        textAlign: TextAlign.right,
                        style: ReportStyles.figure(
                          color: ReportStyles.textSecondary,
                          isZero: craneZero,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      LoadingLabourFormat.valueText(
                        LoadingLabourFormat.labourRupees(mat.craneCharge),
                        textAlign: TextAlign.right,
                        style: ReportStyles.figure(
                          color: ReportStyles.inwardGreen,
                          isZero: craneZero,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (!ReportStyles.isZeroMT(mat.notSpecifiedMt)) ...[
            const SizedBox(height: 6),
            Text(
              '${LoadingLabourFormat.unassignedMethodLabel}: ${formatDisplayMT(mat.notSpecifiedMt, unsigned: true)}',
              style: ReportStyles.captionStyle,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailedList() {
    final df = DateFormat('dd MMM, hh:mm a');
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 2, bottom: 20),
      itemCount: result.lines.length,
      itemBuilder: (context, index) =>
          _buildTransactionCard(result.lines[index], df),
    );
  }

  static Widget _buildTransactionCard(
      LoadingTransactionLine line, DateFormat df) {
    final bool isIn = line.direction == 'IN';
    final Color dirColor =
        isIn ? ReportStyles.inwardGreen : ReportStyles.textPrimary;

    final Color methodColor;
    final bool methodMuted;
    if (line.isNotSpecified) {
      methodColor = ReportStyles.textMuted;
      methodMuted = true;
    } else if (line.methodLabel == 'HAND') {
      methodColor = ReportStyles.handWarning;
      methodMuted = false;
    } else if (line.methodLabel == 'CRANE') {
      methodColor = ReportStyles.inwardGreen;
      methodMuted = false;
    } else {
      methodColor = ReportStyles.textPrimary;
      methodMuted = false;
    }

    final double displayMt =
        line.isNotSpecified ? line.qtyMt : (line.handMt + line.craneMt);
    final bool chargeZero =
        line.isNotSpecified || ReportStyles.isZeroRupees(line.totalCharge);

    return ReportStyles.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${line.materialName.toUpperCase()} • ${line.size}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ReportStyles.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${df.format(line.dateTime.toLocal())} • ${line.location}',
                      style: ReportStyles.captionStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  LoadingLabourFormat.valueText(
                    line.isNotSpecified
                        ? '—'
                        : LoadingLabourFormat.labourRupees(line.totalCharge),
                    style: ReportStyles.figure(
                      color: ReportStyles.textPrimary,
                      isZero: chargeZero,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  LoadingLabourFormat.valueText(
                    LoadingLabourFormat.labourMt(displayMt, includeUnit: true),
                    style: ReportStyles.figure(
                      color: ReportStyles.textSecondary,
                      isZero: ReportStyles.isZeroMT(displayMt),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _buildBadge(line.direction, dirColor),
              _buildBadge(line.methodLabel, methodColor, isMuted: methodMuted),
              if (line.handMt > 0.0001 && line.craneMt > 0.0001)
                _buildBadge(
                  'H: ${formatDisplayMT(line.handMt, unsigned: true, includeUnit: false)} | C: ${formatDisplayMT(line.craneMt, unsigned: true)}',
                  ReportStyles.textSecondary,
                  isMuted: true,
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _buildBadge(String label, Color semanticColor,
      {bool isMuted = false}) {
    final palette =
        ReportStyles.pillColors(semanticColor: semanticColor, isZero: isMuted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isMuted ? ReportStyles.textSecondary : palette.fg,
        ),
      ),
    );
  }

  Widget _buildStickyBottomBar() {
    final c = result.combined;
    final bool handZero = ReportStyles.isZeroRupees(c.handCharge);
    final bool craneZero = ReportStyles.isZeroRupees(c.craneCharge);
    final bool totalZero = ReportStyles.isZeroRupees(c.totalCharge);

    return ReportStyles.bottomActionShell(
      barKey: const Key('loading_labour_bottom_bar'),
      onExportPdf: onExportPdf,
      isPdfLoading: isPdfLoading,
      summary: FittedBox(
        fit: BoxFit.scaleDown,
        child: RichText(
          text: TextSpan(
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: ReportStyles.textSecondary,
            ),
            children: [
              const TextSpan(text: 'Hand '),
              TextSpan(
                text: LoadingRates.formatRupees(c.handCharge),
                style: ReportStyles.figure(
                  color: ReportStyles.textPrimary,
                  isZero: handZero,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const TextSpan(text: '  ·  Crane '),
              TextSpan(
                text: LoadingRates.formatRupees(c.craneCharge),
                style: ReportStyles.figure(
                  color: ReportStyles.textPrimary,
                  isZero: craneZero,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const TextSpan(text: '  ·  Total '),
              TextSpan(
                text: LoadingRates.formatRupees(c.totalCharge),
                style: ReportStyles.figure(
                  color: ReportStyles.textPrimary,
                  isZero: totalZero,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
