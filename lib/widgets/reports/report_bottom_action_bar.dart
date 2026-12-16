import 'package:flutter/material.dart';
import '../../utils/formatters.dart';
import 'report_styles.dart';

/// Standardized Persistent Bottom Summary & Action Bar for MSM Reports.
class ReportBottomActionBar extends StatelessWidget {
  final String label;
  final double totalQty;
  final bool unsignedQty;
  final String? summaryText;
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
    this.label = '',
    this.totalQty = 0.0,
    this.unsignedQty = false,
    this.summaryText,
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
    if (summaryText != null) {
      return ReportStyles.bottomActionShell(
        barKey: barKey ?? const Key('report_bottom_action_bar'),
        onExportPdf: onExportPdf,
        isPdfLoading: isPdfLoading,
        buttonText: buttonText,
        buttonIcon: buttonIcon,
        summary: Text(
          summaryText!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ReportStyles.figure(
            color: ReportStyles.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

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
      summary: LayoutBuilder(
        builder: (context, constraints) {
          final bool inlinePair = constraints.maxWidth >= 230;
          if (!inlinePair) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: ReportStyles.captionStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  formatDisplayMT(
                    totalQty,
                    unsigned: unsignedQty,
                    unit: unit,
                  ),
                  style: ReportStyles.figure(
                    color: isZero ? ReportStyles.textMuted : effectiveBadgeText,
                    isZero: isZero,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            );
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: ReportStyles.captionStyle
                      .copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: effectiveBadgeBg,
                  borderRadius:
                      BorderRadius.circular(ReportStyles.controlRadius),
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
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
