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

  static const Color textPrimary = Color(0xFF1F2937);
  static const Color activeControl = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textTabInactive = Color(0xFF1F2937);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color zeroMuted = Color(0xFF64748B);

  static const Color brandRed = Color(0xFFC61A22);
  static const Color brandTint = Color(0xFFFEF2F2);
  static const Color inwardGreen = Color(0xFF16A34A);
  static const Color outwardRed = Color(0xFFDC2626);
  static const Color handWarning = Color(0xFFB45309);

  static const Color neutralChipBg = Color(0xFFF8FAFC);
  static const Color neutralChipBorder = Color(0xFFE2E8F0);

  // Dimensions & Radii (8px spacing grid, 12px corner radius)
  static const double cardRadius = 12.0;
  static const double controlRadius = 12.0;
  static const double minTouchTarget = 48.0;
  static const double cardPadding = 16.0;
  static const double cardGap = 8.0;
  static const double contentMaxWidth = 760.0;
  static const double cardTabMaxWidth = 880.0;
  static const double kDesktopBreakpoint = 960.0;
  static const double desktopBreakpoint = kDesktopBreakpoint;
  static const double desktopMaxWidth = 1400.0;

  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 2,
      offset: Offset(0, 1),
    ),
  ];

  // Typography (12px labels / 14px body / 16px section headers / 20px KPI)
  static const TextStyle pageTitleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    letterSpacing: -0.2,
  );

  static const TextStyle cardTitleStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    letterSpacing: -0.1,
  );

  static const TextStyle bodyStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: textPrimary,
  );

  static const TextStyle captionStyle = TextStyle(
    fontSize: 12,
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
      return (bg: neutralChipBg, border: neutralChipBorder, fg: zeroMuted);
    }
    return (
      bg: semanticTint(semanticColor),
      border: semanticBorder(semanticColor),
      fg: semanticColor,
    );
  }

  /// Centralized tabular figure text style with automatic zero muting (#64748B).
  static TextStyle figure({
    required Color color,
    bool isZero = false,
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: isZero ? zeroMuted : color,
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

  /// Compact KPI summary header (20px tabular figure + live count + optional info trigger).
  static Widget kpiHeader({
    required String label,
    required String valueText,
    int itemCount = 0,
    String itemNoun = 'items',
    String? countLabel,
    VoidCallback? onInfoTap,
    Color? valueColor,
    bool isZero = false,
    EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: 8),
  }) {
    final String resolvedCountText = countLabel ??
        '$itemCount ${itemCount == 1 ? (itemNoun.endsWith('s') ? itemNoun.substring(0, itemNoun.length - 1) : itemNoun) : itemNoun}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      margin: margin,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                Text(
                  label,
                  style: captionStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                if (onInfoTap != null)
                  Semantics(
                    button: true,
                    label: 'Color legend info',
                    child: InkWell(
                      onTap: onInfoTap,
                      borderRadius: BorderRadius.circular(16),
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: textSecondary,
                        ),
                      ),
                    ),
                  ),
                Text(
                  valueText,
                  style: figure(
                    color: valueColor ?? textPrimary,
                    isZero: isZero,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(controlRadius),
            ),
            child: Text(
              resolvedCountText,
              style: figure(
                color: textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shared pinned footer shell + refined outlined/tonal Export PDF CTA (>= 48dp target).
  static Widget bottomActionShell({
    required Key barKey,
    required Widget summary,
    required VoidCallback? onExportPdf,
    required bool isPdfLoading,
    String buttonText = 'Export PDF',
    IconData buttonIcon = Icons.picture_as_pdf_rounded,
  }) {
    final Widget ctaButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: brandTint,
        foregroundColor: brandRed,
        disabledBackgroundColor: trackBg,
        disabledForegroundColor: textMuted,
        side: BorderSide(
          color: isPdfLoading ? border : brandRed.withValues(alpha: 0.45),
          width: 1,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        minimumSize: const Size(0, minTouchTarget),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      icon: isPdfLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: brandRed,
              ),
            )
          : Icon(buttonIcon, size: 17),
      label: Text(
        isPdfLoading ? 'Exporting...' : buttonText,
        maxLines: 1,
        softWrap: false,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: isPdfLoading ? null : onExportPdf,
    );

    return Container(
      key: barKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: surface,
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 320) {
              return Row(
                children: [
                  Expanded(child: summary),
                  const SizedBox(width: 12),
                  SizedBox(height: minTouchTarget, child: ctaButton),
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: minTouchTarget,
                  child: ctaButton,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Centered empty-state card with muted icon, message, and optional Retry CTA (48dp target).
  static Widget emptyCard({
    required String message,
    IconData icon = Icons.inbox_outlined,
    VoidCallback? onRetry,
    String retryLabel = 'Retry',
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
        child: card(
          margin: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: textSecondary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: bodyStyle.copyWith(color: textSecondary),
                    ),
                  ),
                ],
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brandRed,
                    side: BorderSide(color: brandRed.withValues(alpha: 0.45)),
                    minimumSize: const Size(120, minTouchTarget),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(controlRadius),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    retryLabel,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Compact semantic icon badge for Detailed category headers.
  static Widget movementIconBadge({
    required IconData icon,
    required Color semanticColor,
    bool isZero = false,
  }) {
    final palette = pillColors(semanticColor: semanticColor, isZero: isZero);
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Icon(icon, size: 17, color: palette.fg),
    );
  }

  /// Clean Summary category card (`12px` radius, `1px` border, category on left, tabular figure + optional drill-down chevron on right).
  static Widget summaryCategoryCard({
    required String title,
    required String valueText,
    required Color semanticColor,
    bool isZero = false,
    bool hasDrillDown = false,
    bool isExpanded = false,
    VoidCallback? onTap,
    EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: cardGap),
    Widget? expandedChild,
  }) {
    return card(
      margin: margin,
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(cardRadius),
            hoverColor: textPrimary.withValues(alpha: 0.02),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    valueText,
                    textAlign: TextAlign.right,
                    style: figure(
                      color: semanticColor,
                      isZero: isZero,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (hasDrillDown) ...[
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: isExpanded ? 0.25 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (expandedChild != null)
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 200),
              crossFadeState: isExpanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              secondChild: expandedChild,
            ),
        ],
      ),
    );
  }

  /// Renders widgets in 1 column below 960px or a balanced multi-column row list at >= 960px.
  static Widget responsiveCardGridList({
    required double availableWidth,
    required List<Widget> items,
    int tabletColumns = 2,
    int desktopColumns = 3,
    double spacing = 12,
    Widget? header,
    EdgeInsetsGeometry padding = const EdgeInsets.only(top: 2, bottom: 16),
  }) {
    final int cols = availableWidth >= 1240
        ? desktopColumns
        : (availableWidth >= desktopBreakpoint ? tabletColumns : 1);

    if (cols == 1) {
      return ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: padding,
        itemCount: items.length + (header != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (header != null && index == 0) return header;
          return items[index - (header != null ? 1 : 0)];
        },
      );
    }

    final int rowCount = (items.length / cols).ceil();
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: padding,
      itemCount: rowCount + (header != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (header != null && index == 0) return header;
        final int rowIdx = index - (header != null ? 1 : 0);
        final int start = rowIdx * cols;

        return Padding(
          padding: EdgeInsets.only(bottom: spacing),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int c = 0; c < cols; c++) ...[
                if (c > 0) SizedBox(width: spacing),
                Expanded(
                  child: start + c < items.length
                      ? items[start + c]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  static Widget _skeletonCard() => card(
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
      );

  /// Clean skeleton placeholders while report data is loading.
  static Widget skeletonList({int count = 3}) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: count,
      itemBuilder: (_, __) => _skeletonCard(),
    );
  }

  /// Sliver variant of [skeletonList] for [CustomScrollView] report bodies.
  static Widget skeletonSliver({int count = 3}) {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (_, __) => _skeletonCard(),
        childCount: count,
      ),
    );
  }
}

/// Interactive desktop table row with subtle [MouseRegion] hover highlight
/// and fixed minimum height to avoid layout shifts on pointer hover.
class HoverTableRow extends StatefulWidget {
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  final Widget child;

  const HoverTableRow({
    super.key,
    this.backgroundColor,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    this.minHeight = 48,
    required this.child,
  });

  @override
  State<HoverTableRow> createState() => _HoverTableRowState();
}

class _HoverTableRowState extends State<HoverTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color bg = _hovered
        ? ReportStyles.trackBg
        : (widget.backgroundColor ?? ReportStyles.surface);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: Material(
        color: bg,
        child: InkWell(
          onTap: widget.onTap,
          hoverColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: widget.minHeight),
            child: Padding(
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
