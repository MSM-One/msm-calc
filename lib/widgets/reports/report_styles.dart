import 'package:flutter/material.dart';

/// Shared visual design tokens and UI helpers for Stock & Inventory Reports.
/// Establishes a calm, tabular fintech/ERP aesthetic across desktop and mobile.
class ReportStyles {
  ReportStyles._();

  // Colors
  static const Color pageBg = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color trackBg = Color(0xFFF1F5F9);
  static const Color border = Color(0xFFE2E8F0);
  static const Color divider = Color(0xFFF1F5F9);

  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textTabInactive = Color(0xFF334155);
  static const Color textMuted = Color(0xFF94A3B8);

  static const Color brandRed = Color(0xFFDC2626);
  static const Color inwardGreen = Color(0xFF16A34A);
  static const Color outwardRed = Color(0xFFDC2626);
  static const Color handWarning = Color(0xFFB45309);

  static const Color neutralChipBg = Color(0xFFF8FAFC);
  static const Color neutralChipBorder = Color(0xFFE2E8F0);

  // Dimensions & Radii
  static const double cardRadius = 12.0;
  static const double controlRadius = 8.0;
  static const double cardPadding = 16.0;
  static const double cardGap = 12.0;
  static const double contentMaxWidth = 760.0;

  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 2,
      offset: Offset(0, 1),
    ),
  ];

  // Typography
  static const TextStyle pageTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    letterSpacing: -0.2,
  );

  static const TextStyle cardTitleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    letterSpacing: -0.1,
  );

  static const TextStyle bodyStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: textPrimary,
  );

  static const TextStyle captionStyle = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    color: textSecondary,
  );

  // Zero checks aligned with displayed precision (3-decimal MT, rounded ₹)
  static bool isZeroMT(double mt) =>
      !mt.isFinite || (mt.abs() * 1000).round() == 0;
  static bool isZeroRupees(double amount) =>
      !amount.isFinite || amount.round() == 0;

  // Semantic tint & border helpers (8-10% alpha tint, never saturated fills)
  static Color semanticTint(Color color, {double alpha = 0.09}) =>
      color.withValues(alpha: alpha);

  static Color semanticBorder(Color color, {double alpha = 0.24}) =>
      color.withValues(alpha: alpha);

  static ({Color bg, Color border, Color fg}) pillColors({
    required Color semanticColor,
    required bool isZero,
  }) {
    if (isZero) {
      return (bg: neutralChipBg, border: neutralChipBorder, fg: textMuted);
    }
    return (
      bg: semanticTint(semanticColor),
      border: semanticBorder(semanticColor),
      fg: semanticColor,
    );
  }

  /// Centralized tabular figure text style with automatic zero muting (#94A3B8).
  static TextStyle figure({
    required Color color,
    bool isZero = false,
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: isZero ? textMuted : color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Standard report card container (`#FFFFFF`, 1px `#E2E8F0` border, 12px radius, 16px padding, 12px gap).
  static Widget card({
    Key? key,
    required Widget child,
    EdgeInsetsGeometry? padding,
    EdgeInsetsGeometry? margin,
    Color? color,
    bool clip = false,
  }) {
    return Container(
      key: key,
      margin: margin ?? const EdgeInsets.only(bottom: cardGap),
      padding: padding ?? const EdgeInsets.all(cardPadding),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: color ?? surface,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.all(color: border, width: 1),
        boxShadow: cardShadow,
      ),
      child: child,
    );
  }

  /// Left semantic accent bar for card headers.
  static Widget accentBar(Color color) {
    return Container(
      width: 3.5,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  /// Semantic status/value pill with 8px radius, 8-10% alpha tint, and tabular digits.
  static Widget statusPill({
    required String text,
    required Color semanticColor,
    bool isZero = false,
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    final palette = pillColors(semanticColor: semanticColor, isZero: isZero);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Text(
        text,
        style: figure(
          color: palette.fg,
          isZero: isZero,
          fontSize: fontSize,
          fontWeight: fontWeight,
        ),
      ),
    );
  }

  /// Shared pinned footer shell + 44px Export PDF CTA used by all report tabs.
  static Widget bottomActionShell({
    required Key barKey,
    required Widget summary,
    required VoidCallback? onExportPdf,
    required bool isPdfLoading,
    String buttonText = 'Export PDF',
    IconData buttonIcon = Icons.picture_as_pdf_rounded,
  }) {
    return Container(
      key: barKey,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: surface,
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            summary,
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: brandRed,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: brandRed.withValues(alpha: 0.7),
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(controlRadius),
                  ),
                  elevation: 0,
                ),
                icon: isPdfLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(buttonIcon, size: 16),
                label: Text(
                  isPdfLoading ? 'Exporting...' : buttonText,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                onPressed: isPdfLoading ? null : onExportPdf,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Centered empty-state card with muted icon and one-line message.
  static Widget emptyCard({
    required String message,
    IconData icon = Icons.inbox_outlined,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: card(
          margin: EdgeInsets.zero,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: textMuted),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Clean skeleton placeholders while report data is loading.
  static Widget skeletonList({int count = 3}) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: count,
      itemBuilder: (_, __) => card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 140,
                  height: 14,
                  decoration: BoxDecoration(
                    color: trackBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Container(
                  width: 72,
                  height: 22,
                  decoration: BoxDecoration(
                    color: trackBg,
                    borderRadius: BorderRadius.circular(controlRadius),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              height: 12,
              decoration: BoxDecoration(
                color: trackBg,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: 220,
              height: 12,
              decoration: BoxDecoration(
                color: trackBg,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
