import '../utils/formatters.dart';

/// Single source of truth for Hand and Crane loading/unloading labour rates.
/// Same rates apply to both Inward (unloading) and Outward (loading).
class LoadingRates {
  LoadingRates._();

  static const double handRatePerMt = 200.0;
  static const double craneRatePerMt = 100.0;

  /// Returns the per-MT labour rate for [method] (case-insensitive, trimmed).
  /// Returns `0.0` for missing or unknown loading methods.
  static double rateForMethod(String? method) {
    final normalized = (method ?? '').trim().toLowerCase();
    if (normalized == 'hand') return handRatePerMt;
    if (normalized == 'crane') return craneRatePerMt;
    return 0.0;
  }

  /// Calculates labour charge in Rupees for [method] and [qtyMt].
  static double labourCharge(String? method, double qtyMt) {
    final rate = rateForMethod(method);
    if (rate <= 0 || qtyMt <= 0) return 0.0;
    return qtyMt * rate;
  }

  /// Builds UI label from rate constants, e.g. "Hand (₹200/MT)".
  static String rateLabel(String method) {
    final normalized = method.trim().toLowerCase();
    if (normalized == 'hand') {
      return 'Hand (₹${handRatePerMt.toStringAsFixed(0)}/MT)';
    }
    if (normalized == 'crane') {
      return 'Crane (₹${craneRatePerMt.toStringAsFixed(0)}/MT)';
    }
    return method.trim();
  }

  /// Formats a rupee amount rounded to the nearest integer using Indian commas, e.g. ₹1,23,456.
  static String formatRupees(double amount, {String symbol = '₹'}) {
    final rounded = amount.round();
    if (rounded < 0) {
      return '-$symbol${formatIndianCurrency(rounded.abs())}';
    }
    return '$symbol${formatIndianCurrency(rounded)}';
  }
}
