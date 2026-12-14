import 'package:flutter/material.dart';
import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';

/// Compact Metric Ribbon for Stock Reports & Analytics (including Loading & Labour).
/// Wraps pills cleanly inside the 760px centered container with zero clipping.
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
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: labour != null
            ? [
                _buildMetricPill(
                  label: 'Total Labour',
                  value: LoadingRates.formatRupees(labour.combined.totalCharge),
                  valueColor: const Color(0xFF0F172A),
                  badgeBg: const Color(0xFFF1F5F9),
                  badgeBorder: const Color(0xFFCBD5E1),
                  icon: Icons.payments_outlined,
                  iconColor: const Color(0xFF475569),
                ),
                _buildMetricPill(
                  label: LoadingRates.rateLabel('Hand'),
                  value:
                      '${formatDisplayMT(labour.combined.handMt, unsigned: true)} • ${LoadingRates.formatRupees(labour.combined.handCharge)}',
                  valueColor: const Color(0xFFB45309),
                  badgeBg: const Color(0xFFFEF3C7),
                  badgeBorder: const Color(0xFFFDE68A),
                  icon: Icons.pan_tool_alt_outlined,
                  iconColor: const Color(0xFFD97706),
                ),
                _buildMetricPill(
                  label: LoadingRates.rateLabel('Crane'),
                  value:
                      '${formatDisplayMT(labour.combined.craneMt, unsigned: true)} • ${LoadingRates.formatRupees(labour.combined.craneCharge)}',
                  valueColor: const Color(0xFF16A34A),
                  badgeBg: const Color(0xFFECFDF5),
                  badgeBorder: const Color(0xFFA7F3D0),
                  icon: Icons.precision_manufacturing_outlined,
                  iconColor: const Color(0xFF16A34A),
                ),
              ]
            : [
                // 1. Total Stock Pill
                _buildMetricPill(
                  label: 'Total Stock',
                  value: formatDisplayMT(totalStockMT),
                  valueColor: isNegativeDisplayMT(totalStockMT)
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF0F172A), // Slate 900
                  badgeBg: const Color(0xFFF1F5F9), // Slate 100
                  badgeBorder: const Color(0xFFCBD5E1),
                  icon: Icons.inventory_2_rounded,
                  iconColor: const Color(0xFF475569),
                  onTap: onTotalStockTap,
                ),

                // 2. Period In Pill
                _buildMetricPill(
                  label: 'Period In',
                  value: formatDisplayMT(inwardMT, unsigned: true),
                  valueColor: const Color(0xFF16A34A), // Green 600
                  badgeBg: const Color(0xFFDCFCE7), // Green 100
                  badgeBorder: const Color(0xFFA7F3D0),
                  icon: Icons.arrow_downward_rounded,
                  iconColor: const Color(0xFF16A34A),
                  onTap: onInwardTap,
                ),

                // 3. Period Out Pill
                _buildMetricPill(
                  label: 'Period Out',
                  value: formatDisplayMT(outwardMT, unsigned: true),
                  valueColor: const Color(0xFFDC2626), // Crimson Red
                  badgeBg: const Color(0xFFFEF2F2), // Red 50
                  badgeBorder: const Color(0xFFFECACA),
                  icon: Icons.arrow_upward_rounded,
                  iconColor: const Color(0xFFDC2626),
                  onTap: onOutwardTap,
                ),

                // 4. Alerts Pill
                _buildAlertPill(
                  count: criticalAlertsCount,
                  onTap: onAlertsTap,
                ),

                if (locationLabel != 'All Locations' &&
                    locationLabel.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 13, color: Color(0xFF64748B)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            locationLabel,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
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

  Widget _buildMetricPill({
    required String label,
    required String value,
    required Color valueColor,
    required Color badgeBg,
    required Color badgeBorder,
    required IconData icon,
    required Color iconColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: badgeBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: badgeBorder, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '$label: ',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
            Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertPill({
    required int count,
    VoidCallback? onTap,
  }) {
    final bool hasAlerts = count > 0;
    final Color bg =
        hasAlerts ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC);
    final Color border =
        hasAlerts ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0);
    final IconData icon = hasAlerts
        ? Icons.warning_amber_rounded
        : Icons.check_circle_outline_rounded;
    final Color iconCol =
        hasAlerts ? const Color(0xFFDC2626) : const Color(0xFF10B981);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: iconCol),
            const SizedBox(width: 6),
            const Text(
              'Alerts: ',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: hasAlerts
                    ? const Color(0xFFDC2626)
                    : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: hasAlerts ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
