import 'package:flutter/material.dart';
import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import 'loading_labour_format.dart';
import 'report_styles.dart';

/// Compact single-row KPI ribbon for Stock & Inventory Reports.
/// Scrolls horizontally on narrow screens so pills never wrap onto a second line.
class StockReportsKpiBanner extends StatelessWidget {
  final double totalStockMT;
  final double inwardMT;
  final double outwardMT;
  final int criticalAlertsCount;
  final String locationLabel;
  final String dateRangeLabel;
  final VoidCallback? onTotalStockTap;
  final VoidCallback? onInwardTap;
  final VoidCallback? onOutwardTap;
  final VoidCallback? onAlertsTap;
  final LoadingLabourResult? loadingResult;

  const StockReportsKpiBanner({
    super.key,
    required this.totalStockMT,
    required this.inwardMT,
    required this.outwardMT,
    required this.criticalAlertsCount,
    this.locationLabel = 'All Locations',
    this.dateRangeLabel = 'Today',
    this.onTotalStockTap,
    this.onInwardTap,
    this.onOutwardTap,
    this.onAlertsTap,
  }) : loadingResult = null;

  const StockReportsKpiBanner.loadingLabour({
    super.key,
    required LoadingLabourResult result,
  })  : loadingResult = result,
        totalStockMT = 0,
        inwardMT = 0,
        outwardMT = 0,
        criticalAlertsCount = 0,
        locationLabel = 'All Locations',
        dateRangeLabel = 'Today',
        onTotalStockTap = null,
        onInwardTap = null,
        onOutwardTap = null,
        onAlertsTap = null;

  @override
  Widget build(BuildContext context) {
    final labour = loadingResult;
    final List<Widget> pills =
        labour != null ? _buildLabourPills(labour) : _buildStockPills();

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: ReportStyles.border, width: 1.0),
        ),
      ),
      padding: const EdgeInsets.only(bottom: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            for (int i = 0; i < pills.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              pills[i],
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildLabourPills(LoadingLabourResult labour) {
    final c = labour.combined;
    final bool totalZero = ReportStyles.isZeroRupees(c.totalCharge);
    final bool handZero = ReportStyles.isZeroMT(c.handMt) &&
        ReportStyles.isZeroRupees(c.handCharge);
    final bool craneZero = ReportStyles.isZeroMT(c.craneMt) &&
        ReportStyles.isZeroRupees(c.craneCharge);

    return [
      _buildMetricPill(
        label: LoadingLabourFormat.totalLabourLabel,
        value: LoadingRates.formatRupees(c.totalCharge),
        semanticColor: ReportStyles.textPrimary,
        isZero: totalZero,
        isPrimary: true,
        icon: Icons.payments_outlined,
      ),
      _buildMetricPill(
        label: LoadingRates.rateLabel('Hand'),
        value:
            '${formatDisplayMT(c.handMt, unsigned: true)} • ${LoadingRates.formatRupees(c.handCharge)}',
        semanticColor: ReportStyles.handWarning,
        isZero: handZero,
        icon: Icons.pan_tool_alt_outlined,
      ),
      _buildMetricPill(
        label: LoadingRates.rateLabel('Crane'),
        value:
            '${formatDisplayMT(c.craneMt, unsigned: true)} • ${LoadingRates.formatRupees(c.craneCharge)}',
        semanticColor: ReportStyles.inwardGreen,
        isZero: craneZero,
        icon: Icons.precision_manufacturing_outlined,
      ),
    ];
  }

  List<Widget> _buildStockPills() {
    final bool stockZero = ReportStyles.isZeroMT(totalStockMT);
    final bool stockNeg = isNegativeDisplayMT(totalStockMT);
    final bool inwardZero = ReportStyles.isZeroMT(inwardMT);
    final bool outwardZero = ReportStyles.isZeroMT(outwardMT);

    return [
      _buildMetricPill(
        label: 'Total Stock',
        value: formatDisplayMT(totalStockMT),
        semanticColor:
            stockNeg ? ReportStyles.outwardRed : ReportStyles.textPrimary,
        isZero: stockZero,
        isPrimary: true,
        icon: Icons.inventory_2_rounded,
        onTap: onTotalStockTap,
      ),
      _buildMetricPill(
        label: 'Period In',
        value: formatDisplayMT(inwardMT, unsigned: true),
        semanticColor: ReportStyles.inwardGreen,
        isZero: inwardZero,
        icon: Icons.arrow_downward_rounded,
        onTap: onInwardTap,
      ),
      _buildMetricPill(
        label: 'Period Out',
        value: formatDisplayMT(outwardMT, unsigned: true),
        semanticColor: ReportStyles.outwardRed,
        isZero: outwardZero,
        icon: Icons.arrow_upward_rounded,
        onTap: onOutwardTap,
      ),
      _buildAlertPill(
        count: criticalAlertsCount,
        onTap: onAlertsTap,
      ),
      if (locationLabel != 'All Locations' && locationLabel.isNotEmpty)
        Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: ReportStyles.surface,
            borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            border: Border.all(color: ReportStyles.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on_outlined,
                  size: 14, color: ReportStyles.textSecondary),
              const SizedBox(width: 5),
              Text(
                locationLabel,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: ReportStyles.textSecondary,
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _buildMetricPill({
    required String label,
    required String value,
    required Color semanticColor,
    required bool isZero,
    required IconData icon,
    bool isPrimary = false,
    VoidCallback? onTap,
  }) {
    final palette = isPrimary &&
            !isZero &&
            semanticColor == ReportStyles.textPrimary
        ? (
            bg: ReportStyles.trackBg,
            border: ReportStyles.border,
            fg: ReportStyles.textPrimary,
          )
        : ReportStyles.pillColors(semanticColor: semanticColor, isZero: isZero);

    final Color iconColor = isZero
        ? ReportStyles.textMuted
        : (semanticColor == ReportStyles.textPrimary
            ? ReportStyles.textSecondary
            : semanticColor);

    final Widget pill = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: ReportStyles.textSecondary,
            ),
          ),
          Text(
            value,
            maxLines: 1,
            softWrap: false,
            style: ReportStyles.figure(
              color: palette.fg,
              isZero: isZero,
              fontSize: 12,
              fontWeight: isPrimary ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return pill;
    return Semantics(
      button: true,
      label: '$label $value',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
          hoverColor: ReportStyles.textPrimary.withValues(alpha: 0.04),
          child: pill,
        ),
      ),
    );
  }

  Widget _buildAlertPill({
    required int count,
    VoidCallback? onTap,
  }) {
    final bool hasAlerts = count > 0;
    final palette = ReportStyles.pillColors(
      semanticColor: ReportStyles.outwardRed,
      isZero: !hasAlerts,
    );

    final Widget pill = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasAlerts
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline_rounded,
            size: 14,
            color:
                hasAlerts ? ReportStyles.outwardRed : ReportStyles.inwardGreen,
          ),
          const SizedBox(width: 6),
          const Text(
            'Alerts: ',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: ReportStyles.textSecondary,
            ),
          ),
          Text(
            '$count',
            maxLines: 1,
            softWrap: false,
            style: ReportStyles.figure(
              color: palette.fg,
              isZero: !hasAlerts,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return pill;
    return Semantics(
      button: true,
      label: 'Alerts $count',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
          hoverColor: ReportStyles.textPrimary.withValues(alpha: 0.04),
          child: pill,
        ),
      ),
    );
  }
}
