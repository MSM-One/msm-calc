import 'package:intl/intl.dart';

import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../utils/formatters.dart';
import '../../utils/item_order_util.dart';
import '../widgets/reports/loading_labour_format.dart';

class LoadingPdfKpiBox {
  final String title;
  final double rawCharge;
  final String chargeText;
  final double rawMt;
  final String mtText;

  const LoadingPdfKpiBox({
    required this.title,
    required this.rawCharge,
    required this.chargeText,
    required this.rawMt,
    required this.mtText,
  });
}

class LoadingPdfSummaryRow {
  final String materialName;
  final double handMt;
  final double craneMt;
  final double totalMt;
  final double labourCharge;
  final String handMtText;
  final String craneMtText;
  final String totalMtText;
  final String labourChargeText;

  const LoadingPdfSummaryRow({
    required this.materialName,
    required this.handMt,
    required this.craneMt,
    required this.totalMt,
    required this.labourCharge,
    required this.handMtText,
    required this.craneMtText,
    required this.totalMtText,
    required this.labourChargeText,
  });
}

class LoadingPdfDetailedRow {
  final DateTime dateTime;
  final String dateText;
  final String size;
  final String location;
  final String direction;
  final String methodLabel;
  final double displayQtyMt;
  final double chargedMt;
  final double labourCharge;
  final String qtyMtText;
  final String labourChargeText;

  const LoadingPdfDetailedRow({
    required this.dateTime,
    required this.dateText,
    required this.size,
    required this.location,
    required this.direction,
    required this.methodLabel,
    required this.displayQtyMt,
    required this.chargedMt,
    required this.labourCharge,
    required this.qtyMtText,
    required this.labourChargeText,
  });
}

class LoadingPdfDetailedGroup {
  final String materialName;
  final List<LoadingPdfDetailedRow> entries;
  final double subtotalMt;
  final double subtotalCharge;
  final String subtotalMtText;
  final String subtotalChargeText;

  const LoadingPdfDetailedGroup({
    required this.materialName,
    required this.entries,
    required this.subtotalMt,
    required this.subtotalCharge,
    required this.subtotalMtText,
    required this.subtotalChargeText,
  });
}

class LoadingPdfTotalRow {
  final double handMt;
  final double craneMt;
  final double totalMt;
  final double totalCharge;
  final String handMtText;
  final String craneMtText;
  final String totalMtText;
  final String totalChargeText;

  const LoadingPdfTotalRow({
    required this.handMt,
    required this.craneMt,
    required this.totalMt,
    required this.totalCharge,
    required this.handMtText,
    required this.craneMtText,
    required this.totalMtText,
    required this.totalChargeText,
  });
}

/// Pure view model for Loading & Labour PDF generation.
/// Built directly from [LoadingLabourResult] without recomputing MT from rupees.
class LoadingLabourPdfModel {
  final String scopeLine;
  final String? searchNote;
  final LoadingPdfKpiBox totalBox;
  final LoadingPdfKpiBox handBox;
  final LoadingPdfKpiBox craneBox;
  final String splitLine;
  final String? unassignedNote;
  final bool isDetailed;
  final List<LoadingPdfSummaryRow> summaryRows;
  final List<LoadingPdfDetailedGroup> detailedGroups;
  final bool showDateColumn;
  final bool showLocationColumn;
  final bool showDirectionColumn;
  final LoadingPdfTotalRow totalRow;

  const LoadingLabourPdfModel({
    required this.scopeLine,
    required this.searchNote,
    required this.totalBox,
    required this.handBox,
    required this.craneBox,
    required this.splitLine,
    required this.unassignedNote,
    required this.isDetailed,
    required this.summaryRows,
    required this.detailedGroups,
    required this.showDateColumn,
    required this.showLocationColumn,
    required this.showDirectionColumn,
    required this.totalRow,
  });

  /// Formats single dates as `"16 Dec 2026"` and ranges as `"16 Dec - 20 Dec 2026"`
  /// (or `"28 Dec 2025 - 03 Jan 2026"` across years) using ASCII hyphens for Latin-1 safety.
  static String formatPdfDateScope(DateTime startDate, DateTime endDate) {
    final fullFmt = DateFormat('d MMM yyyy');
    final bool sameDay = startDate.year == endDate.year &&
        startDate.month == endDate.month &&
        startDate.day == endDate.day;
    if (sameDay) {
      return fullFmt.format(startDate);
    }
    if (startDate.year != endDate.year) {
      return '${fullFmt.format(startDate)} - ${fullFmt.format(endDate)}';
    }
    final shortFmt = DateFormat('d MMM');
    return '${shortFmt.format(startDate)} - ${fullFmt.format(endDate)}';
  }

  static String formatLocationLabel(String location) {
    final upper = location.trim().toUpperCase();
    if (upper.isEmpty || upper == 'ALL') return 'All Locations';
    return upper;
  }

  static String formatMovementLabel(String movementFilter) {
    final lower = movementFilter.trim().toLowerCase();
    if (lower == 'inward') return 'Inward';
    if (lower == 'outward') return 'Outward';
    return 'All';
  }

  /// Builds a [LoadingLabourPdfModel] from the precomputed [result] shown on screen.
  ///
  /// [zeroCellText] defaults to ASCII `'-'` because bundled Helvetica in `dart_pdf`
  /// only encodes Latin-1 (`U+0000..U+00FF`). Callers with a Unicode font can pass `'—'`.
  factory LoadingLabourPdfModel.fromResult({
    required LoadingLabourResult result,
    required DateTime startDate,
    required DateTime endDate,
    required String location,
    required String movementFilter,
    required bool isDetailed,
    String searchQuery = '',
    String zeroCellText = '-',
  }) {
    final String dateText = formatPdfDateScope(startDate, endDate);
    final String locText = formatLocationLabel(location);
    final String moveText = formatMovementLabel(movementFilter);
    final String viewText = isDetailed ? 'Detailed' : 'Summary';
    final String scopeLine = '$dateText · $locText · $moveText · $viewText';

    final String trimmedSearch = searchQuery.trim();
    final String? searchNote =
        trimmedSearch.isEmpty ? null : 'Filtered by search: $trimmedSearch';

    const String rsSymbol = 'Rs. ';

    // Three boxes + split line keep real zeros ("Rs. 0", "0.000 MT")
    final c = result.combined;
    final totalBox = LoadingPdfKpiBox(
      title: 'TOTAL LABOUR',
      rawCharge: c.totalCharge,
      chargeText: LoadingRates.formatRupees(c.totalCharge, symbol: rsSymbol),
      rawMt: c.totalMt,
      mtText: formatDisplayMT(c.totalMt, unsigned: true),
    );
    final handBox = LoadingPdfKpiBox(
      title: LoadingLabourFormat.rateLabel('Hand', symbol: 'Rs. '),
      rawCharge: c.handCharge,
      chargeText: LoadingRates.formatRupees(c.handCharge, symbol: rsSymbol),
      rawMt: c.handMt,
      mtText: formatDisplayMT(c.handMt, unsigned: true),
    );
    final craneBox = LoadingPdfKpiBox(
      title: LoadingLabourFormat.rateLabel('Crane', symbol: 'Rs. '),
      rawCharge: c.craneCharge,
      chargeText: LoadingRates.formatRupees(c.craneCharge, symbol: rsSymbol),
      rawMt: c.craneMt,
      mtText: formatDisplayMT(c.craneMt, unsigned: true),
    );

    final String inwardRs =
        LoadingRates.formatRupees(result.inward.totalCharge, symbol: rsSymbol);
    final String outwardRs =
        LoadingRates.formatRupees(result.outward.totalCharge, symbol: rsSymbol);
    final String splitLine =
        'Unloading (Inward): $inwardRs   Loading (Outward): $outwardRs';

    final String? unassignedNote = result.notSpecifiedCount > 0
        ? '${result.notSpecifiedCount} entries (${formatDisplayMT(result.notSpecifiedMt, unsigned: true)}) have no Hand/Crane method and are not charged.'
        : null;

    // Summary rows: one per material in result.byMaterial order
    final List<LoadingPdfSummaryRow> summaryRows = [
      for (final mat in result.byMaterial)
        LoadingPdfSummaryRow(
          materialName: mat.materialName.toUpperCase(),
          handMt: mat.handMt,
          craneMt: mat.craneMt,
          totalMt: mat.totalMt,
          labourCharge: mat.totalCharge,
          handMtText: LoadingLabourFormat.labourMt(
            mat.handMt,
            zeroText: zeroCellText,
          ),
          craneMtText: LoadingLabourFormat.labourMt(
            mat.craneMt,
            zeroText: zeroCellText,
          ),
          totalMtText: LoadingLabourFormat.labourMt(
            mat.totalMt,
            zeroText: zeroCellText,
          ),
          labourChargeText: LoadingLabourFormat.labourRupees(
            mat.totalCharge,
            symbol: rsSymbol,
            zeroText: zeroCellText,
          ),
        ),
    ];

    // Detailed rows grouped by canonical material name (same order as byMaterial)
    final rowDf = DateFormat('d MMM, hh:mm a');
    final Map<String, List<LoadingTransactionLine>> groupedLines = {};
    final Set<String> distinctDates = {};
    final Set<String> distinctLocations = {};
    final Set<String> distinctDirections = {};

    for (final line in result.lines) {
      groupedLines.putIfAbsent(line.materialName, () => []).add(line);
      final reportDt = line.transaction.canonicalReportDateIst;
      distinctDates.add('${reportDt.year}-${reportDt.month}-${reportDt.day}');
      if (line.location.trim().isNotEmpty) {
        distinctLocations.add(line.location.trim().toUpperCase());
      }
      distinctDirections.add(line.direction);
    }

    final bool showDateColumn = distinctDates.length > 1;
    final bool showLocationColumn = distinctLocations.length > 1;
    final bool showDirectionColumn = distinctDirections.length > 1;

    final List<String> orderedKeys = groupedLines.keys.toList()
      ..sort(ItemOrderUtil.compare);

    final List<LoadingPdfDetailedGroup> detailedGroups = [];
    for (final key in orderedKeys) {
      final groupLines = groupedLines[key]!;
      double subMt = 0.0;
      double subCharge = 0.0;
      final List<LoadingPdfDetailedRow> rows = [];

      for (final line in groupLines) {
        final double chargedMt = line.handMt + line.craneMt;
        final double displayQtyMt =
            line.isNotSpecified ? line.qtyMt : chargedMt;
        final double charge = line.isNotSpecified ? 0.0 : line.totalCharge;
        subMt += chargedMt;
        subCharge += charge;

        rows.add(LoadingPdfDetailedRow(
          dateTime: line.dateTime,
          dateText: rowDf.format(line.dateTime.toLocal()),
          size: line.size,
          location: line.location,
          direction: line.direction,
          methodLabel: line.methodLabel,
          displayQtyMt: displayQtyMt,
          chargedMt: chargedMt,
          labourCharge: charge,
          qtyMtText: LoadingLabourFormat.labourMt(
            displayQtyMt,
            zeroText: zeroCellText,
          ),
          labourChargeText: line.isNotSpecified
              ? zeroCellText
              : LoadingLabourFormat.labourRupees(
                  charge,
                  symbol: rsSymbol,
                  zeroText: zeroCellText,
                ),
        ));
      }

      detailedGroups.add(LoadingPdfDetailedGroup(
        materialName: key.toUpperCase(),
        entries: rows,
        subtotalMt: subMt,
        subtotalCharge: subCharge,
        subtotalMtText: LoadingLabourFormat.labourMt(
          subMt,
          zeroText: zeroCellText,
        ),
        subtotalChargeText: LoadingLabourFormat.labourRupees(
          subCharge,
          symbol: rsSymbol,
          zeroText: zeroCellText,
        ),
      ));
    }

    final totalRow = LoadingPdfTotalRow(
      handMt: c.handMt,
      craneMt: c.craneMt,
      totalMt: c.totalMt,
      totalCharge: c.totalCharge,
      handMtText: LoadingLabourFormat.labourMt(
        c.handMt,
        zeroText: zeroCellText,
      ),
      craneMtText: LoadingLabourFormat.labourMt(
        c.craneMt,
        zeroText: zeroCellText,
      ),
      totalMtText: LoadingLabourFormat.labourMt(
        c.totalMt,
        zeroText: zeroCellText,
      ),
      totalChargeText: LoadingLabourFormat.labourRupees(
        c.totalCharge,
        symbol: rsSymbol,
        zeroText: zeroCellText,
      ),
    );

    return LoadingLabourPdfModel(
      scopeLine: scopeLine,
      searchNote: searchNote,
      totalBox: totalBox,
      handBox: handBox,
      craneBox: craneBox,
      splitLine: splitLine,
      unassignedNote: unassignedNote,
      isDetailed: isDetailed,
      summaryRows: summaryRows,
      detailedGroups: detailedGroups,
      showDateColumn: showDateColumn,
      showLocationColumn: showLocationColumn,
      showDirectionColumn: showDirectionColumn,
      totalRow: totalRow,
    );
  }
}
