export 'format_helper.dart'
    show
        globalSizeWeightCache,
        updateGlobalSizeWeightCache,
        getFormattedSizeDisplay,
        resolveDynamicSizeTitle,
        lookupSizeWeight;
import 'package:intl/intl.dart';
import 'format_helper.dart';

// ✅ GLOBAL TIMEZONE & TIMESTAMP HELPERS
const Duration istUtcOffset = Duration(hours: 5, minutes: 30);

/// Converts an instant [dt] to IST (+05:30) wall-clock DateTime.
DateTime toIstWallClock(DateTime dt) => dt.toUtc().add(istUtcOffset);

/// Strips time to calendar `(year, month, day)` in local DateTime space.
DateTime normalizeCalendarDate(DateTime d) => DateTime(d.year, d.month, d.day);

/// Returns exact UTC instant of `00:00:00.000 +05:30` for calendar date [d].
DateTime istStartOfDayUtc(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).subtract(istUtcOffset);

/// Returns exact UTC instant of `23:59:59.999 +05:30` for calendar date [d].
DateTime istEndOfDayUtc(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day, 23, 59, 59, 999)
        .subtract(istUtcOffset);

/// Parses a Supabase timestamp/date column while preserving its timezone offset
/// so `.toUtc().add(+05:30)` computes the exact IST date without stripping `+00`/`Z`.
DateTime? parseCanonicalTimestampNullable(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;

  final dateOnlyMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
  if (dateOnlyMatch != null) {
    return DateTime.utc(
      int.parse(dateOnlyMatch.group(1)!),
      int.parse(dateOnlyMatch.group(2)!),
      int.parse(dateOnlyMatch.group(3)!),
    );
  }

  final parsed = DateTime.tryParse(raw);
  if (parsed != null) return parsed;

  try {
    return DateFormat('dd/MM/yyyy HH:mm:ss').parseStrict(raw);
  } catch (_) {}
  try {
    final d = DateFormat('dd/MM/yyyy').parseStrict(raw.split(' ')[0]);
    return DateTime.utc(d.year, d.month, d.day);
  } catch (_) {}
  return null;
}

/// Single canonical report date rule matching SQL:
/// `(COALESCE(date, created_at) AT TIME ZONE 'Asia/Kolkata')::date`.
DateTime canonicalIstReportDate(
  DateTime? txnDate, [
  DateTime? createdAt,
  DateTime? fallback,
]) {
  final effective = txnDate ?? createdAt ?? fallback ?? DateTime.now();
  final ist = toIstWallClock(effective);
  return DateTime(ist.year, ist.month, ist.day);
}

/// Robustly parses any Supabase or transaction timestamp into a local DateTime.
/// Supabase ISO-8601 strings (e.g., '2026-09-01 15:57:00+00' or '...Z') are converted
/// to the device/browser local timezone (IST +05:30) via `.toLocal()`.
DateTime parseSupabaseDateTime(dynamic raw) {
  if (raw == null) return DateTime.now();
  if (raw is DateTime) return raw.toLocal();
  final s = raw.toString().trim();
  if (s.isEmpty) return DateTime.now();

  // 1. Standard ISO-8601 string parsing (with +00, +05:30, Z, etc.)
  final parsed = DateTime.tryParse(s);
  if (parsed != null) {
    return parsed.toLocal();
  }

  // 2. Fallbacks for formatted date strings (DD/MM/YYYY HH:mm:ss, Google Sheets, etc.)
  try {
    return DateFormat('dd/MM/yyyy HH:mm:ss').parseStrict(s);
  } catch (_) {}

  try {
    return DateFormat('dd/MM/yyyy hh:mm a').parseStrict(s);
  } catch (_) {}

  try {
    return DateFormat('dd/MM/yyyy').parseStrict(s.split(' ')[0]);
  } catch (_) {}

  try {
    return DateFormat('yyyy-MM-dd').parseStrict(s.split(' ')[0]);
  } catch (_) {}

  return DateTime.now();
}

/// Robustly parses timestamps stored as local wall-clock IST time tagged with UTC (+00 or Z).
/// Strips the UTC timezone suffix (+00:00, +00, Z) so DateTime.tryParse treats it as wall-clock time,
/// preventing the double +05:30 offset bug.
DateTime parseIstDateTime(dynamic value) {
  if (value == null) return DateTime.now();
  if (value is DateTime) return value.isUtc ? value.toLocal() : value;
  final raw = value.toString().trim();
  if (raw.isEmpty) return DateTime.now();

  // If timestamp has trailing 'Z', '+00', '+00:00', or '+0000', strip timezone suffix to treat as wall-clock IST
  final cleaned = raw.replaceAll(RegExp(r'(\+00(:?00)?|Z)$'), '').trim();
  final parsed = DateTime.tryParse(cleaned);
  if (parsed != null) {
    return parsed;
  }

  // Fallbacks for standard formatted strings
  try {
    return DateFormat('dd/MM/yyyy HH:mm:ss').parseStrict(cleaned);
  } catch (_) {}

  try {
    return DateFormat('dd/MM/yyyy hh:mm a').parseStrict(cleaned);
  } catch (_) {}

  try {
    return DateFormat('dd/MM/yyyy').parseStrict(cleaned.split(' ')[0]);
  } catch (_) {}

  try {
    return DateFormat('yyyy-MM-dd').parseStrict(cleaned.split(' ')[0]);
  } catch (_) {}

  return DateTime.now();
}

/// Robustly extracts and parses the transaction timestamp from a JSON/Map row.
/// 1. If `date_time` or `date` is present (stored as wall-clock time), it uses [parseIstDateTime].
/// 2. If only `created_at` is present (true UTC timestamp from PostgreSQL), converts via [.toLocal()].
/// 3. If neither is present, attempts to parse unix timestamp from `txn_id` or falls back to [DateTime.now()].
DateTime parseTransactionTimestamp(Map<String, dynamic> row) {
  final dtVal = row['date_time'] ??
      row['dateTime'] ??
      row['date'] ??
      row['Date'] ??
      row['Timestamp'] ??
      row['DateTime'];
  if (dtVal != null && dtVal.toString().trim().isNotEmpty) {
    return parseIstDateTime(dtVal);
  }

  final createdAtVal = row['created_at'];
  if (createdAtVal != null && createdAtVal.toString().trim().isNotEmpty) {
    final parsed = DateTime.tryParse(createdAtVal.toString().trim());
    if (parsed != null) return parsed.toLocal();
  }

  final txnId = (row['txn_id'] ?? row['txnId'] ?? row['id'] ?? '').toString();
  try {
    final firstPart = txnId.split('_')[0];
    if (firstPart.length >= 13) {
      final ms = int.tryParse(firstPart.substring(0, 13));
      if (ms != null && ms > 1600000000000 && ms < 2000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
    }
  } catch (_) {}

  return DateTime.now();
}

/// Formats a DateTime for compact table columns: 'dd/MM hh:mm a' (e.g., '01/09 09:27 PM')
String formatTransactionTime(DateTime dt) {
  return DateFormat('dd/MM hh:mm a').format(dt.toLocal());
}

/// Formats a DateTime for full document timestamps: 'dd/MM/yyyy hh:mm a' (e.g., '01/09/2026 09:27 PM')
String formatTransactionDateTime(DateTime dt) {
  return DateFormat('dd/MM/yyyy hh:mm a').format(dt.toLocal());
}

/// Formats a DateTime for date-only displays: 'dd/MM/yyyy' (e.g., '01/09/2026')
String formatTransactionDate(DateTime dt) {
  return DateFormat('dd/MM/yyyy').format(dt.toLocal());
}

// ✅ GLOBAL HELPER FOR SIZE DISPLAY
String formatSizeDisplay(String category, String label, [dynamic unitWeight]) {
  String result = label.trim();

  // Strip Category Name if it starts with it (case-insensitive)
  // e.g. "MS PIPE 1" 25x25" -> "1" 25x25"
  if (category.trim().isNotEmpty) {
    final catUpper = category.toUpperCase().trim();
    if (result.toUpperCase().startsWith(catUpper)) {
      result = result.substring(catUpper.length).trim();
    }
  }

  return getFormattedSizeDisplay(result, unitWeight);
}

// ✅ GLOBAL HELPERS FOR CURRENCY
String formatIndianCurrency(num amount) {
  String s = amount.toStringAsFixed(0);
  if (s.length <= 3) return s;
  String result = s.substring(s.length - 3);
  s = s.substring(0, s.length - 3);
  while (s.length > 2) {
    result = '${s.substring(s.length - 2)},$result';
    s = s.substring(0, s.length - 2);
  }
  if (s.isNotEmpty) result = '$s,$result';
  return result;
}

String formatMT(double mt) {
  final val = mt < 0.0 ? 0.0 : mt;
  return val.toStringAsFixed(3);
}

/// Returns `true` when [value] rounds to at least `-0.001` MT at 3 decimal places.
/// Values within `(-0.0005, 0.0005)` round to `0.000` and are treated as non-negative.
bool isNegativeDisplayMT(double value) {
  if (!value.isFinite) return false;
  return (value * 1000).round() < 0;
}

/// Centralized 3-decimal MT formatter for reports UI display.
/// - Normalizes near-zero values to `0.000` so `-0.000` never appears.
/// - When [unsigned] is `true` (e.g. Outward / `Period Out` / color-coded `Net Qty`),
///   renders `value.abs()` with no leading `+` or `-`.
/// - Leaves underlying numbers and PDF/CSV export formatters untouched.
String formatDisplayMT(
  double value, {
  bool unsigned = false,
  bool includeUnit = true,
  String unit = 'MT',
}) {
  if (!value.isFinite) {
    return includeUnit ? '0.000 $unit' : '0.000';
  }
  final int thousandths = (value * 1000).round();
  final double normalized =
      (unsigned ? thousandths.abs() : thousandths) / 1000.0;
  final String formatted = normalized.toStringAsFixed(3);
  return includeUnit ? '$formatted $unit' : formatted;
}

String formatNos(double nos) => nos.toStringAsFixed(0);

String formatAngleSize(String sizeDesc, double weight) {
  return getFormattedSizeDisplay(sizeDesc, weight > 0 ? weight : null);
}

// Helper for standardizing raw size labels with unit weight deduplication
String formatSizeLabel(String label, String materialName, double unitWeight) {
  return getFormattedSizeDisplay(label, unitWeight > 0 ? unitWeight : null);
}

String formatSizeWithWeight(String sizeLabel, dynamic weight) {
  return getFormattedSizeDisplay(sizeLabel, weight);
}

String formatMaterialSize(String sizeLabel, dynamic weightKg) {
  if (sizeLabel.isEmpty) return '';
  return getFormattedSizeDisplay(sizeLabel, weightKg);
}
