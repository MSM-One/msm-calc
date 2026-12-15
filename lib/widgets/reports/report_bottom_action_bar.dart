import 'package:flutter/material.dart';
import '../../utils/formatters.dart';
import 'report_styles.dart';

/// Standardized Persistent Bottom Summary & Action Bar for MSM Reports.
class ReportBottomActionBar extends StatelessWidget {
  final String label;
  final double totalQty;
  final bool unsignedQty;
  final VoidCallback? onExportPdf;
  final bool isPdfLoading;
  final Color? badgeColor;
  final Color? badgeTextColor;
  final String unit;
  final String buttonText;
  final IconData buttonIcon;
  final Key? barKey;

  const ReportBottomActionBar({
    super.key,
    required this.label,
    required this.totalQty,
    this.unsignedQty = false,
    required this.onExportPdf,
    this.isPdfLoading = false,
    this.badgeColor,
    this.badgeTextColor,
    this.unit = 'MT',
    this.buttonText = 'Export PDF',
    this.buttonIcon = Icons.picture_as_pdf_rounded,
    this.barKey,
  });

  @override
  Widget build(BuildContext context) {
    final bool isZero = ReportStyles.isZeroMT(totalQty);
    final bool isNegative = isNegativeDisplayMT(totalQty);
    final Color semanticColor =
        isNegative ? ReportStyles.outwardRed : ReportStyles.inwardGreen;
    final palette =
        ReportStyles.pillColors(semanticColor: semanticColor, isZero: isZero);

    final Color effectiveBadgeBg =
        isZero ? palette.bg : (badgeColor ?? palette.bg);
    final Color effectiveBadgeText =
        isZero ? palette.fg : (badgeTextColor ?? palette.fg);

    return ReportStyles.bottomActionShell(
      barKey: barKey ?? const Key('report_bottom_action_bar'),
      onExportPdf: onExportPdf,
      isPdfLoading: isPdfLoading,
      buttonText: buttonText,
      buttonIcon: buttonIcon,
      summary: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: ReportStyles.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: effectiveBadgeBg,
              borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
              border: Border.all(
                color: isZero
                    ? ReportStyles.neutralChipBorder
                    : effectiveBadgeText.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              formatDisplayMT(
                totalQty,
                unsigned: unsignedQty,
                unit: unit,
              ),
              style: ReportStyles.figure(
                color: effectiveBadgeText,
                isZero: isZero,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
