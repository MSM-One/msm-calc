import 'package:intl/intl.dart';

/// Builds sanitized, lowercase, hyphen-separated PDF export filenames
/// following the `msm-<report>-<date>[...].pdf` naming scheme.
class ReportFilename {
  ReportFilename._();

  static final DateFormat _isoDateFmt = DateFormat('yyyy-MM-dd');

  /// Maps a report tab identifier to its canonical hyphenated slug.
  static String slugForTab(String tabId) {
    switch (tabId.trim().toLowerCase()) {
      case 'today':
      case 'todays-summary':
        return 'todays-summary';
      case 'movement':
      case 'stock-movement':
        return 'stock-movement';
      case 'ledger':
      case 'stock-ledger':
        return 'stock-ledger';
      case 'low':
      case 'low-stock':
        return 'low-stock';
      case 'nonmoving':
      case 'non-moving':
        return 'non-moving';
      case 'loading':
      case 'loading-labour':
        return 'loading-labour';
      default:
        final fallback = sanitizeSlug(tabId);
        return fallback.isEmpty ? 'report' : fallback;
    }
  }

  /// Sanitizes arbitrary text into a URL-, Windows-, and mobile-safe lowercase slug.
  static String sanitizeSlug(String input, {int maxLength = 32}) {
    var slug = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (maxLength > 0 && slug.length > maxLength) {
      slug = slug.substring(0, maxLength).replaceAll(RegExp(r'-+$'), '');
    }
    return slug;
  }

  /// Formats a single day as `YYYY-MM-DD` or a multi-day range as `<start>-to-<end>`.
  static String formatDatePart(DateTime startDate, [DateTime? endDate]) {
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    final eRaw = endDate ?? startDate;
    final e = DateTime(eRaw.year, eRaw.month, eRaw.day);
    final startStr = _isoDateFmt.format(s);
    if (s == e) return startStr;
    final endStr = _isoDateFmt.format(e);
    return '$startStr-to-$endStr';
  }

  /// Builds `msm-<report>[-<category>]-<date>[-detailed][-<location>][-<movement>][-<search>].pdf`.
  static String build({
    required String tabId,
    required DateTime startDate,
    DateTime? endDate,
    String? category,
    bool isDetailed = false,
    String location = 'ALL',
    String movement = 'All',
    String searchQuery = '',
  }) {
    final parts = <String>[
      'msm',
      slugForTab(tabId),
    ];

    if (category != null && category.trim().isNotEmpty) {
      final catSlug = sanitizeSlug(category);
      if (catSlug.isNotEmpty) {
        parts.add(catSlug);
      }
    }

    parts.add(formatDatePart(startDate, endDate));

    if (isDetailed) {
      parts.add('detailed');
    }

    final normLoc = location.trim().toUpperCase();
    if (normLoc.isNotEmpty && normLoc != 'ALL' && normLoc != 'ALL LOCATIONS') {
      final locSlug = sanitizeSlug(normLoc);
      if (locSlug.isNotEmpty) {
        parts.add(locSlug);
      }
    }

    final normMove = movement.trim().toLowerCase();
    if (normMove == 'inward' || normMove == 'outward') {
      parts.add(normMove);
    }

    if (searchQuery.trim().isNotEmpty) {
      final searchSlug = sanitizeSlug(searchQuery, maxLength: 24);
      if (searchSlug.isNotEmpty) {
        parts.add(searchSlug);
      }
    }

    return '${parts.join('-')}.pdf';
  }
}
