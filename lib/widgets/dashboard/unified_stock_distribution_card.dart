import 'package:flutter/material.dart';
import '../../constants/enterprise_design_tokens.dart';

/// Pure calculation result for location stock allocation ratios.
class LocationAllocationResult {
  final List<double?> percentages;
  final double netMt;
  final double positiveTotalMt;
  final double negativeTotalMt;

  const LocationAllocationResult({
    required this.percentages,
    required this.netMt,
    required this.positiveTotalMt,
    required this.negativeTotalMt,
  });

  double? get yardPct => percentages.isNotEmpty ? percentages[0] : null;
  double? get factoryPct => percentages.length > 1 ? percentages[1] : null;
}

class _RemainderEntry {
  final int index;
  final double remainder;
  final double qty;

  const _RemainderEntry({
    required this.index,
    required this.remainder,
    required this.qty,
  });
}

/// Computes allocation percentages strictly over the sum of positive location
/// stock. Locations with qty <= 0 receive `null`.
///
/// Uses largest-remainder 1-decimal rounding (in tenths of a percent) so
/// positive percentages sum cleanly to `100.0` whenever positive stock exists.
LocationAllocationResult computeLocationAllocation({
  required double yardStockMt,
  required double factoryStockMt,
}) =>
    computeLocationAllocations([yardStockMt, factoryStockMt]);

LocationAllocationResult computeLocationAllocations(List<double> quantities) {
  final double positiveTotal = quantities.fold<double>(
    0.0,
    (sum, qty) => qty > 0 ? sum + qty : sum,
  );
  final double negativeTotal = quantities.fold<double>(
    0.0,
    (sum, qty) => qty < 0 ? sum + qty : sum,
  );
  final double net = quantities.fold<double>(0.0, (sum, qty) => sum + qty);

  if (positiveTotal <= 0) {
    return LocationAllocationResult(
      percentages: List<double?>.filled(quantities.length, null),
      netMt: net,
      positiveTotalMt: 0.0,
      negativeTotalMt: negativeTotal,
    );
  }

  final List<int?> tenths = List<int?>.filled(quantities.length, null);
  final List<_RemainderEntry> positiveEntries = <_RemainderEntry>[];
  int allocatedTenths = 0;

  for (int i = 0; i < quantities.length; i++) {
    final double qty = quantities[i];
    if (qty <= 0) continue;

    final double exactTenths = (qty / positiveTotal) * 1000.0;
    final int floored = exactTenths.floor();
    tenths[i] = floored;
    allocatedTenths += floored;
    positiveEntries.add(
      _RemainderEntry(
        index: i,
        remainder: exactTenths - floored,
        qty: qty,
      ),
    );
  }

  int remainingTenths = 1000 - allocatedTenths;
  positiveEntries.sort((a, b) {
    final int cmp = b.remainder.compareTo(a.remainder);
    if (cmp != 0) return cmp;
    final int qtyCmp = b.qty.compareTo(a.qty);
    if (qtyCmp != 0) return qtyCmp;
    return a.index.compareTo(b.index);
  });

  for (int i = 0; i < positiveEntries.length && remainingTenths > 0; i++) {
    final int idx = positiveEntries[i].index;
    tenths[idx] = (tenths[idx] ?? 0) + 1;
    remainingTenths--;
  }

  return LocationAllocationResult(
    percentages: tenths
        .map<double?>((t) => t == null ? null : t / 10.0)
        .toList(growable: false),
    netMt: net,
    positiveTotalMt: positiveTotal,
    negativeTotalMt: negativeTotal,
  );
}

/// Stock Distribution & Location Allocation Ratio Card for MSM Command Center.
/// Features:
/// - Header: "LOCATION ALLOCATION & RATIO" + Net Metric Chip
/// - Dual Ratio Panels: Yard Stock and Factory Stock
/// - Segmented multi-tone progress bar over positive locations
/// - Legend underneath with tabular percentages or Negative/zero states
class UnifiedStockDistributionCard extends StatelessWidget {
  final double yardStockMT;
  final double factoryStockMT;
  final double totalStockMT;
  final String? yardTrend;
  final String? factoryTrend;
  final VoidCallback? onYardTap;
  final VoidCallback? onFactoryTap;

  const UnifiedStockDistributionCard({
    super.key,
    required this.yardStockMT,
    required this.factoryStockMT,
    required this.totalStockMT,
    this.yardTrend,
    this.factoryTrend,
    this.onYardTap,
    this.onFactoryTap,
  });

  String _formatMt(double value) {
    final double normalized = value.abs() < 0.0005 ? 0.0 : value;
    return normalized.toStringAsFixed(3);
  }

  @override
  Widget build(BuildContext context) {
    final LocationAllocationResult allocation = computeLocationAllocation(
      yardStockMt: yardStockMT,
      factoryStockMt: factoryStockMT,
    );
    final double? yardPct = allocation.yardPct;
    final double? factoryPct = allocation.factoryPct;

    final bool yardNegative = yardStockMT < 0;
    final bool factoryNegative = factoryStockMT < 0;
    final bool hasNegative = yardNegative || factoryNegative;
    final String? negativeWarningText = !hasNegative
        ? null
        : yardNegative && factoryNegative
            ? 'Yard and Factory stock is negative. Check unrecorded inward or transfers.'
            : yardNegative
                ? 'Yard stock is negative. Check unrecorded inward or transfers.'
                : 'Factory stock is negative. Check unrecorded inward or transfers.';
    final VoidCallback? negativeWarningTap = !hasNegative
        ? null
        : yardNegative && !factoryNegative
            ? onYardTap
            : factoryNegative && !yardNegative
                ? onFactoryTap
                : (onYardTap ?? onFactoryTap);

    final String netTooltip =
        'Positive: ${_formatMt(allocation.positiveTotalMt)} MT\n'
        'Negative: ${_formatMt(allocation.negativeTotalMt)} MT\n'
        'Net: ${_formatMt(totalStockMT)} MT';

    return Container(
      decoration: BoxDecoration(
        color: EnterpriseColors.cardSurface,
        borderRadius: EnterpriseBorders.r14,
        border: Border.all(color: EnterpriseColors.borderLight, width: 1),
        boxShadow: EnterpriseShadows.elevation1,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Accent Bar
          Container(
            height: 3.0,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFFCC2127),
                  EnterpriseColors.darkNavy,
                ],
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header Row: Pie chart icon + "Stock Distribution · Location Allocation Ratio", right badge "Net: X.XXX MT"
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3F2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFFECDCA),
                                width: 1,
                              ),
                            ),
                            child: const Icon(
                              Icons.pie_chart_outline_rounded,
                              size: 16,
                              color: Color(0xFFCC2127),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Stock Distribution',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '· Location Allocation Ratio',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF64748B),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Tooltip(
                      message: netTooltip,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: const Color(0xFFCBD5E1), width: 1),
                        ),
                        child: Text(
                          'Net: ${_formatMt(totalStockMT)} MT',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                            fontFamily: 'monospace',
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Dual Ratio Panels
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 600;

                    final yardWidget = _buildLocationPanel(
                      name: 'Yard Stock',
                      icon: Icons.warehouse_outlined,
                      weightMT: yardStockMT,
                      percentage: yardPct,
                      accentBarColor: const Color(0xFFCC2127),
                      iconColor: const Color(0xFFCC2127),
                      iconBgColor: const Color(0xFFFEF3F2),
                      iconBorderColor: const Color(0xFFFECDCA),
                      onTap: onYardTap,
                    );

                    final factoryWidget = _buildLocationPanel(
                      name: 'Factory Stock',
                      icon: Icons.factory_outlined,
                      weightMT: factoryStockMT,
                      percentage: factoryPct,
                      accentBarColor: const Color(0xFF64748B),
                      iconColor: const Color(0xFF475467),
                      iconBgColor: const Color(0xFFF1F5F9),
                      iconBorderColor: const Color(0xFFE2E8F0),
                      onTap: onFactoryTap,
                    );

                    if (isNarrow) {
                      return Column(
                        children: [
                          yardWidget,
                          const SizedBox(height: 10),
                          factoryWidget,
                        ],
                      );
                    } else {
                      return Row(
                        children: [
                          Expanded(child: yardWidget),
                          const SizedBox(width: 12),
                          Expanded(child: factoryWidget),
                        ],
                      );
                    }
                  },
                ),
                const SizedBox(height: 16),

                // Rounded Segmented Dual-Color Progress Bar (positive segments only)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    width: double.infinity,
                    color: const Color(0xFFE2E8F0),
                    child: Row(
                      children: [
                        if (allocation.positiveTotalMt <= 0)
                          Expanded(
                            child: Container(
                              color: const Color(0xFFE2E8F0),
                            ),
                          )
                        else ...[
                          if (yardStockMT > 0)
                            Flexible(
                              flex:
                                  ((yardPct ?? 0) * 10).round().clamp(1, 1000),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Color(0xFFCC2127),
                                ),
                              ),
                            ),
                          if (factoryStockMT > 0)
                            Flexible(
                              flex: ((factoryPct ?? 0) * 10)
                                  .round()
                                  .clamp(1, 1000),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Clean Technical Legend Underneath
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: _buildLegendEntry(
                        locationName: 'Yard',
                        weightMt: yardStockMT,
                        percentage: yardPct,
                        positiveColor: const Color(0xFFCC2127),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: _buildLegendEntry(
                        locationName: 'Factory',
                        weightMt: factoryStockMT,
                        percentage: factoryPct,
                        positiveColor: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),

                if (negativeWarningText != null) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: negativeWarningTap,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFFFDE68A),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 15,
                              color: Color(0xFFB45309),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                negativeWarningText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ),
                            if (negativeWarningTap != null) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: Color(0xFFB45309),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendEntry({
    required String locationName,
    required double weightMt,
    required double? percentage,
    required Color positiveColor,
  }) {
    final bool isNegative = weightMt < 0;
    final bool isZero = weightMt == 0 || (!isNegative && percentage == null);
    final Color dotColor = isNegative
        ? const Color(0xFFDC2626)
        : isZero
            ? const Color(0xFFCBD5E1)
            : positiveColor;
    final Color textColor = isNegative
        ? const Color(0xFFDC2626)
        : isZero
            ? const Color(0xFF94A3B8)
            : const Color(0xFF475467);
    final String label = isNegative
        ? '$locationName (Negative)'
        : isZero
            ? '$locationName (—)'
            : '$locationName (${percentage!.toStringAsFixed(1)}%)';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: textColor,
              fontFamily: 'monospace',
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationPanel({
    required String name,
    required IconData icon,
    required double weightMT,
    required double? percentage,
    required Color accentBarColor,
    required Color iconColor,
    required Color iconBgColor,
    required Color iconBorderColor,
    VoidCallback? onTap,
  }) {
    final bool isNegative = weightMT < 0;
    final bool isZero = !isNegative && (weightMT == 0 || percentage == null);

    Widget valueWidget;
    if (isNegative) {
      valueWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 15,
            color: Color(0xFFB45309),
          ),
          const SizedBox(width: 4),
          Text(
            'Negative · ${weightMT.toStringAsFixed(3)} MT',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFFDC2626),
              letterSpacing: -0.4,
              fontFamily: 'monospace',
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    } else if (isZero || percentage == null) {
      valueWidget = const Text(
        '—',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: Color(0xFF94A3B8),
          letterSpacing: -0.4,
          fontFamily: 'monospace',
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
    } else {
      valueWidget = Text(
        '${percentage.toStringAsFixed(1)}% · ${weightMT.toStringAsFixed(3)} MT',
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: EnterpriseColors.darkNavy,
          letterSpacing: -0.4,
          fontFamily: 'monospace',
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      );
    }

    return _InteractivePanel(
      onTap: onTap,
      accentBarColor: accentBarColor,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: EnterpriseBorders.r8,
              border: Border.all(color: iconBorderColor, width: 1),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: EnterpriseTypography.dataLabel,
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: valueWidget,
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: EnterpriseColors.textSubtle,
          ),
        ],
      ),
    );
  }
}

class _InteractivePanel extends StatefulWidget {
  final Widget child;
  final Color accentBarColor;
  final VoidCallback? onTap;

  const _InteractivePanel({
    required this.child,
    required this.accentBarColor,
    this.onTap,
  });

  @override
  State<_InteractivePanel> createState() => _InteractivePanelState();
}

class _InteractivePanelState extends State<_InteractivePanel> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeInOut,
          transform: _isHovered
              ? Matrix4.translationValues(0, -2, 0)
              : Matrix4.identity(),
          decoration: BoxDecoration(
            color: _isHovered
                ? EnterpriseColors.cardSurfaceHover
                : EnterpriseColors.backgroundSecondary,
            borderRadius: EnterpriseBorders.r10,
            border: Border.all(
              color: _isHovered
                  ? widget.accentBarColor.withValues(alpha: 0.5)
                  : EnterpriseColors.borderLight,
              width: 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3.0,
                  color: widget.accentBarColor,
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: widget.child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
