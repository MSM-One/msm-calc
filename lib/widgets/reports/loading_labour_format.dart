import 'package:flutter/material.dart';

import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import 'report_styles.dart';

/// Shared labels, zero-as-dash formatters, and accessibility text builders
/// for Loading & Labour across desktop tables, KPI cards, and mobile cards.
class LoadingLabourFormat {
  LoadingLabourFormat._();

  static const String totalLabourLabel = 'Total labour';
  static const String unassignedMethodLabel = 'Unassigned method';
  static const String unassignedTooltip =
      'Entries with no Hand/Crane method, so no labour is charged.';

  static bool isZeroMt(double mt) => ReportStyles.isZeroMT(mt);
  static bool isZeroCharge(double amount) => ReportStyles.isZeroRupees(amount);

  static String rateLabel(String method, {String symbol = '₹'}) {
    return LoadingRates.rateLabel(method).replaceAll('₹', symbol);
  }

  /// Formats row/cell MT values; returns `"—"` (or [zeroText]) when zero.
  static String labourMt(
    double mt, {
    bool includeUnit = false,
    String zeroText = '—',
  }) {
    if (isZeroMt(mt)) return zeroText;
    return formatDisplayMT(mt, unsigned: true, includeUnit: includeUnit);
  }

  /// Formats row/cell rupee amounts using the same rounding/Indian grouping
  /// as PDF reports; returns `"—"` (or [zeroText]) when zero.
  static String labourRupees(
    double amount, {
    String symbol = '₹',
    String zeroText = '—',
  }) {
    if (isZeroCharge(amount)) return zeroText;
    return LoadingRates.formatRupees(amount, symbol: symbol);
  }

  /// Builds a [Text] widget for numeric cells and adds `"zero"` semantics
  /// when displaying `"—"` so screen readers announce zero rather than a dash.
  static Widget valueText(
    String formatted, {
    Key? textKey,
    required TextStyle style,
    TextAlign textAlign = TextAlign.right,
    int maxLines = 1,
    TextOverflow overflow = TextOverflow.ellipsis,
  }) {
    final text = Text(
      formatted,
      key: textKey,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      style: style,
    );
    if (formatted == '—') {
      return Semantics(
        container: true,
        excludeSemantics: true,
        label: 'zero',
        child: text,
      );
    }
    return text;
  }

  /// Sub-line for the Total labour KPI card: e.g. `"67 entries · 57.010 MT"`
  /// or `"67 entries · 57.010 MT labour"` when unassigned entries exist.
  static String totalLabourSubline(LoadingLabourResult result) {
    final String mtText =
        formatDisplayMT(result.combined.totalMt, unsigned: true);
    final String base = '${result.lines.length} entries · $mtText';
    return result.notSpecifiedCount > 0 ? '$base labour' : base;
  }

  /// Headline value for the Unassigned method KPI card (keeps real zeros).
  static String unassignedSummaryValue(LoadingLabourResult result) {
    final String mtText =
        formatDisplayMT(result.notSpecifiedMt, unsigned: true);
    return '$mtText · ${result.notSpecifiedCount} entries';
  }
}
