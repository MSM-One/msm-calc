import '../constants/loading_rates.dart';
import '../models/stock_models.dart';
import '../services/data_repository.dart';
import '../utils/formatters.dart';
import '../utils/item_order_util.dart';

class LoadingMethodBreakdown {
  final double handMt;
  final double handCharge;
  final double craneMt;
  final double craneCharge;

  const LoadingMethodBreakdown({
    this.handMt = 0.0,
    this.handCharge = 0.0,
    this.craneMt = 0.0,
    this.craneCharge = 0.0,
  });

  double get totalMt => handMt + craneMt;
  double get totalCharge => handCharge + craneCharge;
}

class MaterialLabourSummary {
  final String materialName;
  final double handMt;
  final double handCharge;
  final double craneMt;
  final double craneCharge;
  final double notSpecifiedMt;

  const MaterialLabourSummary({
    required this.materialName,
    this.handMt = 0.0,
    this.handCharge = 0.0,
    this.craneMt = 0.0,
    this.craneCharge = 0.0,
    this.notSpecifiedMt = 0.0,
  });

  double get totalMt => handMt + craneMt;
  double get totalCharge => handCharge + craneCharge;
}

class LoadingTransactionLine {
  final StockTransaction transaction;
  final String direction; // 'IN' or 'OUT'
  final String materialName;
  final String size;
  final String location;
  final DateTime dateTime;
  final double qtyMt;
  final double handMt;
  final double craneMt;
  final double handCharge;
  final double craneCharge;

  const LoadingTransactionLine({
    required this.transaction,
    required this.direction,
    required this.materialName,
    required this.size,
    required this.location,
    required this.dateTime,
    required this.qtyMt,
    required this.handMt,
    required this.craneMt,
    required this.handCharge,
    required this.craneCharge,
  });

  bool get isNotSpecified => handMt <= 0.0001 && craneMt <= 0.0001;
  double get totalCharge => handCharge + craneCharge;

  String get methodLabel {
    if (isNotSpecified) return 'NOT SET';
    if (handMt > 0.0001 && craneMt > 0.0001) return 'HAND + CRANE';
    if (handMt > 0.0001) return 'HAND';
    return 'CRANE';
  }
}

class LoadingLabourResult {
  final LoadingMethodBreakdown inward;
  final LoadingMethodBreakdown outward;
  final LoadingMethodBreakdown combined;
  final List<MaterialLabourSummary> byMaterial;
  final List<LoadingTransactionLine> lines;
  final double notSpecifiedMt;
  final int notSpecifiedCount;

  const LoadingLabourResult({
    required this.inward,
    required this.outward,
    required this.combined,
    required this.byMaterial,
    required this.lines,
    required this.notSpecifiedMt,
    required this.notSpecifiedCount,
  });

  static const empty = LoadingLabourResult(
    inward: LoadingMethodBreakdown(),
    outward: LoadingMethodBreakdown(),
    combined: LoadingMethodBreakdown(),
    byMaterial: [],
    lines: [],
    notSpecifiedMt: 0.0,
    notSpecifiedCount: 0,
  );
}

class _AllocatedSplit {
  final StockTransaction tx;
  final String direction;
  final double handMt;
  final double craneMt;

  _AllocatedSplit({
    required this.tx,
    required this.direction,
    required this.handMt,
    required this.craneMt,
  });
}

class LoadingLabourCalculator {
  LoadingLabourCalculator._();

  static String? normalizeInOutType(String rawType) {
    final t = rawType.trim().toUpperCase();
    if (t == 'IN' || t == 'INWARD') return 'IN';
    if (t == 'OUT' || t == 'OUTWARD') return 'OUT';
    return null;
  }

  /// Pure calculation function for Hand & Crane loading labour charges.
  /// - Counts only non-reversed IN / OUT rows (excludes TRANSFER, ADJUSTMENT,
  ///   PURCHASE, RETURN, OPENING, RESERVE, and S-17/IN_V_/OPENING- prefixes).
  /// - Deduplicates batch-level `hand_mt` / `crane_mt` when multiple rows share
  ///   the same `batchId` with identical `(handMT, craneMT)` values, allocating
  ///   them proportionally by `qtyMT` across the batch's rows.
  /// - Rows with `handMT <= 0 && craneMT <= 0` are excluded from charged totals
  ///   and tracked in `notSpecifiedMt` / `notSpecifiedCount`.
  static LoadingLabourResult calculate(
    List<StockTransaction> transactions, {
    DateTime? startDate,
    DateTime? endDate,
    String locationFilter = 'ALL',
    String movementFilter = 'All', // 'All' | 'Inward' | 'Outward'
    String searchQuery = '',
  }) {
    if (transactions.isEmpty) return LoadingLabourResult.empty;

    final DateTime? startDay =
        startDate != null ? normalizeCalendarDate(startDate) : null;
    final DateTime? endDay =
        endDate != null ? normalizeCalendarDate(endDate) : null;

    final String normLocFilter = StockUtils.normalizeLocation(locationFilter);
    final String normMoveFilter = movementFilter.trim().toLowerCase();
    final String query = searchQuery.trim().toLowerCase();

    // 1. Filter to real IN / OUT rows within canonical IST date, location, and movement bounds
    final List<({StockTransaction tx, String dir})> scopedRows = [];
    for (final tx in transactions) {
      if (tx.isReversed) continue;
      if (tx.txnId.startsWith('S-17') ||
          tx.txnId.startsWith('IN_V_') ||
          tx.txnId.startsWith('OPENING-')) {
        continue;
      }

      final dir = normalizeInOutType(tx.type);
      if (dir == null) continue;

      if (normMoveFilter == 'inward' && dir != 'IN') continue;
      if (normMoveFilter == 'outward' && dir != 'OUT') continue;

      if (normLocFilter != 'ALL') {
        if (StockUtils.normalizeLocation(tx.location) != normLocFilter) {
          continue;
        }
      }

      final txIstDate = tx.canonicalReportDateIst;
      if (startDay != null && txIstDate.isBefore(startDay)) continue;
      if (endDay != null && txIstDate.isAfter(endDay)) continue;

      scopedRows.add((tx: tx, dir: dir));
    }

    if (scopedRows.isEmpty) return LoadingLabourResult.empty;

    // 2. Deduplicate batch-level handMT / craneMT once per (batchId, direction)
    final Map<String, List<({StockTransaction tx, String dir})>> batchGroups =
        {};
    final List<_AllocatedSplit> allocated = [];

    for (final entry in scopedRows) {
      final bId = (entry.tx.batchId ?? '').trim();
      if (bId.isEmpty) {
        final h = (entry.tx.handMT ?? 0.0) > 0.0001 ? entry.tx.handMT! : 0.0;
        final c = (entry.tx.craneMT ?? 0.0) > 0.0001 ? entry.tx.craneMT! : 0.0;
        allocated.add(_AllocatedSplit(
          tx: entry.tx,
          direction: entry.dir,
          handMt: h,
          craneMt: c,
        ));
      } else {
        final key = '${entry.dir}::$bId';
        batchGroups.putIfAbsent(key, () => []).add(entry);
      }
    }

    for (final group in batchGroups.values) {
      if (group.length == 1) {
        final tx = group.first.tx;
        final h = (tx.handMT ?? 0.0) > 0.0001 ? tx.handMT! : 0.0;
        final c = (tx.craneMT ?? 0.0) > 0.0001 ? tx.craneMT! : 0.0;
        allocated.add(_AllocatedSplit(
          tx: tx,
          direction: group.first.dir,
          handMt: h,
          craneMt: c,
        ));
        continue;
      }

      final firstHand = (group.first.tx.handMT ?? 0.0) > 0.0001
          ? group.first.tx.handMT!
          : 0.0;
      final firstCrane = (group.first.tx.craneMT ?? 0.0) > 0.0001
          ? group.first.tx.craneMT!
          : 0.0;
      final bool hasBatchValues = (firstHand + firstCrane) > 0.0001;
      final bool allIdentical = hasBatchValues &&
          group.every((item) {
            final h = (item.tx.handMT ?? 0.0) > 0.0001 ? item.tx.handMT! : 0.0;
            final c =
                (item.tx.craneMT ?? 0.0) > 0.0001 ? item.tx.craneMT! : 0.0;
            return (h - firstHand).abs() < 0.0001 &&
                (c - firstCrane).abs() < 0.0001;
          });

      if (allIdentical) {
        final double totalQty = group.fold<double>(0.0,
            (sum, item) => sum + (item.tx.qtyMT > 0 ? item.tx.qtyMT : 0.0));
        for (int i = 0; i < group.length; i++) {
          final item = group[i];
          final double weightRatio = totalQty > 0.0001
              ? ((item.tx.qtyMT > 0 ? item.tx.qtyMT : 0.0) / totalQty)
              : (i == 0 ? 1.0 : 0.0);
          allocated.add(_AllocatedSplit(
            tx: item.tx,
            direction: item.dir,
            handMt: firstHand * weightRatio,
            craneMt: firstCrane * weightRatio,
          ));
        }
      } else {
        for (final item in group) {
          final h = (item.tx.handMT ?? 0.0) > 0.0001 ? item.tx.handMT! : 0.0;
          final c = (item.tx.craneMT ?? 0.0) > 0.0001 ? item.tx.craneMT! : 0.0;
          allocated.add(_AllocatedSplit(
            tx: item.tx,
            direction: item.dir,
            handMt: h,
            craneMt: c,
          ));
        }
      }
    }

    // 3. Apply search query and aggregate totals
    double inHandMt = 0.0, inHandCharge = 0.0;
    double inCraneMt = 0.0, inCraneCharge = 0.0;
    double outHandMt = 0.0, outHandCharge = 0.0;
    double outCraneMt = 0.0, outCraneCharge = 0.0;
    double notSpecifiedMt = 0.0;
    int notSpecifiedCount = 0;

    final Map<String, MaterialLabourSummary> materialMap = {};
    final List<LoadingTransactionLine> lines = [];

    for (final item in allocated) {
      final tx = item.tx;
      final String canonicalMaterial = DataRepository.canonicalizeCategory(
        tx.itemName.trim().isNotEmpty ? tx.itemName : tx.category,
      );

      if (query.isNotEmpty) {
        final match = canonicalMaterial.toLowerCase().contains(query) ||
            tx.itemName.toLowerCase().contains(query) ||
            tx.category.toLowerCase().contains(query) ||
            tx.size.toLowerCase().contains(query);
        if (!match) continue;
      }

      final double hMt = item.handMt > 0.0001 ? item.handMt : 0.0;
      final double cMt = item.craneMt > 0.0001 ? item.craneMt : 0.0;
      final double hCharge = LoadingRates.labourCharge('hand', hMt);
      final double cCharge = LoadingRates.labourCharge('crane', cMt);
      final bool isUnspecified = hMt <= 0.0001 && cMt <= 0.0001;
      final double qtyMt = tx.qtyMT > 0 ? tx.qtyMT : 0.0;

      if (isUnspecified) {
        notSpecifiedMt += qtyMt;
        notSpecifiedCount += 1;
      } else if (item.direction == 'IN') {
        inHandMt += hMt;
        inHandCharge += hCharge;
        inCraneMt += cMt;
        inCraneCharge += cCharge;
      } else {
        outHandMt += hMt;
        outHandCharge += hCharge;
        outCraneMt += cMt;
        outCraneCharge += cCharge;
      }

      final prev = materialMap[canonicalMaterial];
      materialMap[canonicalMaterial] = MaterialLabourSummary(
        materialName: canonicalMaterial,
        handMt: (prev?.handMt ?? 0.0) + hMt,
        handCharge: (prev?.handCharge ?? 0.0) + hCharge,
        craneMt: (prev?.craneMt ?? 0.0) + cMt,
        craneCharge: (prev?.craneCharge ?? 0.0) + cCharge,
        notSpecifiedMt:
            (prev?.notSpecifiedMt ?? 0.0) + (isUnspecified ? qtyMt : 0.0),
      );

      lines.add(LoadingTransactionLine(
        transaction: tx,
        direction: item.direction,
        materialName: canonicalMaterial,
        size: tx.size,
        location: StockUtils.normalizeLocation(tx.location),
        dateTime: tx.dateTime,
        qtyMt: qtyMt,
        handMt: hMt,
        craneMt: cMt,
        handCharge: hCharge,
        craneCharge: cCharge,
      ));
    }

    if (lines.isEmpty) return LoadingLabourResult.empty;

    // Sort transactions newest first
    lines.sort((a, b) => b.dateTime.compareTo(a.dateTime));

    final materials = materialMap.values.toList()
      ..sort((a, b) => ItemOrderUtil.compare(a.materialName, b.materialName));

    final inward = LoadingMethodBreakdown(
      handMt: inHandMt,
      handCharge: inHandCharge,
      craneMt: inCraneMt,
      craneCharge: inCraneCharge,
    );
    final outward = LoadingMethodBreakdown(
      handMt: outHandMt,
      handCharge: outHandCharge,
      craneMt: outCraneMt,
      craneCharge: outCraneCharge,
    );
    final combined = LoadingMethodBreakdown(
      handMt: inHandMt + outHandMt,
      handCharge: inHandCharge + outHandCharge,
      craneMt: inCraneMt + outCraneMt,
      craneCharge: inCraneCharge + outCraneCharge,
    );

    return LoadingLabourResult(
      inward: inward,
      outward: outward,
      combined: combined,
      byMaterial: materials,
      lines: lines,
      notSpecifiedMt: notSpecifiedMt,
      notSpecifiedCount: notSpecifiedCount,
    );
  }
}
