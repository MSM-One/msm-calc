import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/constants/loading_rates.dart';
import 'package:msm_calc/models/loading_labour_pdf_model.dart';
import 'package:msm_calc/models/stock_models.dart';
import 'package:msm_calc/services/loading_labour_calculator.dart';
import 'package:msm_calc/services/pdf_report_service.dart';
import 'package:msm_calc/services/report_calculators.dart';
import 'package:msm_calc/widgets/reports/loading_labour_format.dart';

bool _matchesAsciiAt(Uint8List bytes, int offset, List<int> pattern) {
  if (offset < 0 || offset + pattern.length > bytes.length) return false;
  for (int i = 0; i < pattern.length; i++) {
    if (bytes[offset + i] != pattern[i]) return false;
  }
  return true;
}

String _readPdfLiteralString(
  String s,
  int startOpenParen,
  List<int> outNextIdx,
) {
  final buf = StringBuffer();
  int i = startOpenParen + 1;
  while (i < s.length) {
    final code = s.codeUnitAt(i);
    if (code == 0x5C /* \ */ && i + 1 < s.length) {
      final next = s.codeUnitAt(i + 1);
      if (next == 0x6E /* n */) {
        buf.write('\n');
      } else if (next == 0x72 /* r */) {
        buf.write('\r');
      } else if (next == 0x74 /* t */) {
        buf.write('\t');
      } else {
        buf.writeCharCode(next);
      }
      i += 2;
      continue;
    }
    if (code == 0x29 /* ) */) {
      outNextIdx[0] = i + 1;
      return buf.toString();
    }
    buf.writeCharCode(code);
    i++;
  }
  outNextIdx[0] = i;
  return buf.toString();
}

/// Extracts decoded text tokens for each PDF content stream (one per page in dart_pdf).
List<List<String>> extractPdfPageTokenStreams(Uint8List bytes) {
  final streamMarker = ascii.encode('stream');
  final endStreamMarker = ascii.encode('endstream');
  final pages = <List<String>>[];

  int pos = 0;
  while (pos < bytes.length) {
    if (!_matchesAsciiAt(bytes, pos, streamMarker)) {
      pos++;
      continue;
    }
    if (pos >= 3 &&
        bytes[pos - 3] == 0x65 &&
        bytes[pos - 2] == 0x6E &&
        bytes[pos - 1] == 0x64) {
      pos += streamMarker.length;
      continue;
    }

    int dataStart = pos + streamMarker.length;
    if (dataStart + 1 < bytes.length &&
        bytes[dataStart] == 0x0D &&
        bytes[dataStart + 1] == 0x0A) {
      dataStart += 2;
    } else if (dataStart < bytes.length &&
        (bytes[dataStart] == 0x0A || bytes[dataStart] == 0x0D)) {
      dataStart += 1;
    } else {
      pos += streamMarker.length;
      continue;
    }

    int dataEnd = dataStart;
    while (dataEnd < bytes.length &&
        !_matchesAsciiAt(bytes, dataEnd, endStreamMarker)) {
      dataEnd++;
    }
    if (dataEnd >= bytes.length) break;

    final slice = bytes.sublist(dataStart, dataEnd);
    List<int> decompressed;
    try {
      decompressed = zlib.decode(slice);
    } catch (_) {
      var trimmedEnd = slice.length;
      if (trimmedEnd > 0 && slice[trimmedEnd - 1] == 0x0A) trimmedEnd--;
      if (trimmedEnd > 0 && slice[trimmedEnd - 1] == 0x0D) trimmedEnd--;
      final trimmed = slice.sublist(0, trimmedEnd);
      try {
        decompressed = zlib.decode(trimmed);
      } catch (_) {
        decompressed = trimmed;
      }
    }

    final decoded = latin1.decode(decompressed, allowInvalid: true);
    if (decoded.contains('BT') &&
        (decoded.contains('Tj') || decoded.contains('TJ'))) {
      final tokens = <String>[];
      int i = 0;
      final nextIdx = [0];
      while (i < decoded.length) {
        final ch = decoded.codeUnitAt(i);
        if (ch == 0x28 /* ( */) {
          final str = _readPdfLiteralString(decoded, i, nextIdx);
          i = nextIdx[0];
          if (str.isNotEmpty) tokens.add(str);
        } else if (ch == 0x5B /* [ */) {
          final buf = StringBuffer();
          i++;
          while (i < decoded.length && decoded.codeUnitAt(i) != 0x5D /* ] */) {
            final cur = decoded.codeUnitAt(i);
            if (cur == 0x28 /* ( */) {
              buf.write(_readPdfLiteralString(decoded, i, nextIdx));
              i = nextIdx[0];
            } else if ((cur >= 0x30 && cur <= 0x39) ||
                cur == 0x2D /* - */ ||
                cur == 0x2E /* . */) {
              final startNum = i;
              i++;
              while (i < decoded.length) {
                final c = decoded.codeUnitAt(i);
                if ((c >= 0x30 && c <= 0x39) || c == 0x2E || c == 0x2D) {
                  i++;
                } else {
                  break;
                }
              }
              final adj = double.tryParse(decoded.substring(startNum, i)) ?? 0;
              if (adj <= -150 && buf.isNotEmpty) {
                buf.write(' ');
              }
            } else {
              i++;
            }
          }
          if (buf.isNotEmpty) tokens.add(buf.toString());
          i++;
        } else {
          i++;
        }
      }
      if (tokens.isNotEmpty) {
        pages.add(tokens);
      }
    }

    pos = dataEnd + endStreamMarker.length;
  }

  return pages;
}

List<String> extractCleanPdfTokens(Uint8List bytes) {
  return [for (final p in extractPdfPageTokenStreams(bytes)) ...p];
}

void main() {
  StockTransaction makeTx({
    required String txnId,
    required String itemName,
    String size = '25x3',
    String type = 'IN',
    double qtyMT = 10.0,
    double? handMT,
    double? craneMT,
    String location = 'YARD',
    DateTime? dateTime,
  }) {
    return StockTransaction(
      txnId: txnId,
      dateTime: dateTime ?? DateTime(2026, 12, 16, 10, 0),
      itemName: itemName,
      size: size,
      type: type,
      qtyMT: qtyMT,
      handMT: handMT,
      craneMT: craneMT,
      location: location,
    );
  }

  group('LoadingLabourPdfModel & PdfReportService.generateLoadingReportPdf',
      () {
    test(
        'parity: raw values agree across KPI box, summary rows, Hand+Crane, Inward+Outward, and Detailed subtotals',
        () {
      final result = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          qtyMT: 4.5,
          handMT: 3.0,
          craneMT: 1.5,
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Pipe',
          size: '20 NB',
          type: 'OUT',
          qtyMT: 2.0,
          craneMT: 2.0,
        ),
        // Same canonical material ('MS PIPE') with unassigned loading method
        makeTx(
          txnId: '3',
          itemName: 'MS Pipe',
          size: '25 NB',
          type: 'IN',
          qtyMT: 5.0,
        ),
        makeTx(
          txnId: '4',
          itemName: 'MS Angle',
          size: '40x5',
          type: 'OUT',
          qtyMT: 3.25,
          handMT: 3.25,
        ),
      ]);

      final model = LoadingLabourPdfModel.fromResult(
        result: result,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );

      // Total row == KPI total == combined
      expect(model.totalRow.totalCharge,
          closeTo(model.totalBox.rawCharge, 0.0001));
      expect(model.totalRow.totalMt, closeTo(model.totalBox.rawMt, 0.0001));
      expect(model.totalRow.totalCharge,
          closeTo(result.combined.totalCharge, 0.0001));

      // Summary rows sum to total
      final summaryHandSum =
          model.summaryRows.fold<double>(0.0, (s, r) => s + r.handMt);
      final summaryCraneSum =
          model.summaryRows.fold<double>(0.0, (s, r) => s + r.craneMt);
      final summaryTotalMtSum =
          model.summaryRows.fold<double>(0.0, (s, r) => s + r.totalMt);
      final summaryChargeSum =
          model.summaryRows.fold<double>(0.0, (s, r) => s + r.labourCharge);

      expect(summaryHandSum, closeTo(model.totalRow.handMt, 0.0001));
      expect(summaryCraneSum, closeTo(model.totalRow.craneMt, 0.0001));
      expect(summaryTotalMtSum, closeTo(model.totalRow.totalMt, 0.0001));
      expect(summaryChargeSum, closeTo(model.totalRow.totalCharge, 0.0001));

      // Hand MT + Crane MT == Total MT on every summary row & total
      for (final row in model.summaryRows) {
        expect(row.handMt + row.craneMt, closeTo(row.totalMt, 0.0001));
      }
      expect(
        model.totalRow.handMt + model.totalRow.craneMt,
        closeTo(model.totalRow.totalMt, 0.0001),
      );

      // Inward + Outward == combined total
      expect(
        result.inward.totalCharge + result.outward.totalCharge,
        closeTo(model.totalRow.totalCharge, 0.0001),
      );
      expect(
        result.inward.totalMt + result.outward.totalMt,
        closeTo(model.totalRow.totalMt, 0.0001),
      );

      // Detailed group subtotals match canonical material Summary rows & combined total
      final detailedSubMtSum =
          model.detailedGroups.fold<double>(0.0, (s, g) => s + g.subtotalMt);
      final detailedSubChargeSum = model.detailedGroups
          .fold<double>(0.0, (s, g) => s + g.subtotalCharge);
      expect(detailedSubMtSum, closeTo(result.combined.totalMt, 0.0001));
      expect(
          detailedSubChargeSum, closeTo(result.combined.totalCharge, 0.0001));
      expect(
        model.detailedGroups.map((g) => g.materialName).toSet(),
        model.summaryRows.map((r) => r.materialName).toSet(),
      );
      for (final sRow in model.summaryRows) {
        final dGroup = model.detailedGroups
            .firstWhere((g) => g.materialName == sRow.materialName);
        expect(dGroup.subtotalMt, closeTo(sRow.totalMt, 0.0001));
        expect(dGroup.subtotalCharge, closeTo(sRow.labourCharge, 0.0001));
      }
    });

    test(
        'mixed Hand and Crane on same material renders once with both columns populated',
        () async {
      final result = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '25 NB',
          type: 'IN',
          qtyMT: 4.0,
          handMT: 4.0,
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Pipe',
          size: '40 NB',
          type: 'OUT',
          qtyMT: 6.0,
          craneMT: 6.0,
        ),
      ]);

      final model = LoadingLabourPdfModel.fromResult(
        result: result,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'YARD',
        movementFilter: 'All',
        isDetailed: false,
      );

      expect(model.summaryRows, hasLength(1));
      final row = model.summaryRows.single;
      expect(row.materialName, 'MS PIPE');
      expect(row.handMt, closeTo(4.0, 0.0001));
      expect(row.craneMt, closeTo(6.0, 0.0001));
      expect(row.totalMt, closeTo(10.0, 0.0001));
      expect(row.handMtText, '4.000');
      expect(row.craneMtText, '6.000');
      expect(row.totalMtText, '10.000');

      final bytes = await PdfReportService.generateLoadingReportPdf(
        result: result,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'YARD',
        movementFilter: 'All',
        isDetailed: false,
      );
      final joined = extractCleanPdfTokens(bytes).join(' ');
      expect(RegExp(r'\bMS PIPE\b').allMatches(joined).length, 1);
      expect(joined, contains('4.000'));
      expect(joined, contains('6.000'));
    });

    test(
        'outward movement, single date vs range, active search filter parity, and real zeros in boxes',
        () async {
      final txs = [
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          qtyMT: 5.0,
          handMT: 5.0,
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Pipe',
          size: '25 NB',
          type: 'OUT',
          qtyMT: 3.0,
          craneMT: 3.0,
        ),
        makeTx(
          txnId: '3',
          itemName: 'MS Angle',
          size: '50x6',
          type: 'OUT',
          qtyMT: 4.0,
          handMT: 4.0,
        ),
      ];

      final outwardPipeResult = LoadingLabourCalculator.calculate(
        txs,
        movementFilter: 'Outward',
        searchQuery: 'Pipe',
      );

      final singleDateModel = LoadingLabourPdfModel.fromResult(
        result: outwardPipeResult,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'Outward',
        isDetailed: false,
        searchQuery: 'Pipe',
      );

      expect(singleDateModel.scopeLine,
          '16 Dec 2026 · All Locations · Outward · Summary');
      expect(singleDateModel.searchNote, 'Filtered by search: Pipe');
      expect(outwardPipeResult.inward.totalCharge, 0.0);
      expect(
        singleDateModel.splitLine,
        'Unloading (Inward): Rs. 0   Loading (Outward): Rs. 300',
      );
      // Boxes keep real zeros, while table row zero cells use placeholder '-'
      expect(singleDateModel.handBox.chargeText, 'Rs. 0');
      expect(singleDateModel.handBox.mtText, '0.000 MT');
      expect(singleDateModel.craneBox.chargeText, 'Rs. 300');
      expect(singleDateModel.totalBox.chargeText, 'Rs. 300');
      expect(singleDateModel.summaryRows, hasLength(1));
      expect(singleDateModel.summaryRows.single.handMtText, '-');
      expect(singleDateModel.totalRow.handMtText, '-');
      expect(singleDateModel.totalRow.totalCharge, closeTo(300.0, 0.0001));
      expect(singleDateModel.unassignedNote, isNull);

      final rangeDateModel = LoadingLabourPdfModel.fromResult(
        result: outwardPipeResult,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 20),
        location: 'YARD',
        movementFilter: 'Outward',
        isDetailed: false,
      );
      expect(rangeDateModel.scopeLine, startsWith('16 Dec - 20 Dec 2026'));
      expect(rangeDateModel.searchNote, isNull);

      final bytes = await PdfReportService.generateLoadingReportPdf(
        result: outwardPipeResult,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'Outward',
        isDetailed: false,
        searchQuery: 'Pipe',
      );
      final tokens = extractCleanPdfTokens(bytes);
      final joined = tokens.join(' ');
      expect(
          joined, contains('16 Dec 2026 · All Locations · Outward · Summary'));
      expect(joined, contains('Filtered by search: Pipe'));
      expect(joined, contains('Unloading (Inward): Rs. 0'));
      expect(joined, contains('Loading (Outward): Rs. 300'));
      expect(joined, contains('Rs. 0'));
      expect(joined, contains('0.000 MT'));
      expect(joined, contains('TOTAL LABOUR'));
      expect(RegExp(r'\bTOTAL\b(?!\s+LABOUR)').hasMatch(joined), isTrue);
      expect(joined.contains('MS ANGLE'), isFalse);
      expect(joined.contains('have no Hand/Crane method'), isFalse);
    });

    test('real zeros appear in all boxes and split line when result is empty',
        () async {
      final emptyResult = LoadingLabourCalculator.calculate(const []);
      final model = LoadingLabourPdfModel.fromResult(
        result: emptyResult,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );

      expect(model.totalBox.chargeText, 'Rs. 0');
      expect(model.totalBox.mtText, '0.000 MT');
      expect(model.handBox.chargeText, 'Rs. 0');
      expect(model.handBox.mtText, '0.000 MT');
      expect(model.craneBox.chargeText, 'Rs. 0');
      expect(model.craneBox.mtText, '0.000 MT');
      expect(
        model.splitLine,
        'Unloading (Inward): Rs. 0   Loading (Outward): Rs. 0',
      );
    });

    test('unassigned > 0 shows note and unassigned == 0 hides note', () async {
      final withUnassigned = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          qtyMT: 4.0,
          handMT: 4.0,
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Angle',
          qtyMT: 2.5,
        ),
      ]);
      final modelWith = LoadingLabourPdfModel.fromResult(
        result: withUnassigned,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      expect(
        modelWith.unassignedNote,
        '1 entries (2.500 MT) have no Hand/Crane method and are not charged.',
      );

      final bytesWith = await PdfReportService.generateLoadingReportPdf(
        result: withUnassigned,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      expect(
        extractCleanPdfTokens(bytesWith).join(' '),
        contains(
          '1 entries (2.500 MT) have no Hand/Crane method and are not charged.',
        ),
      );

      final withoutUnassigned = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          qtyMT: 4.0,
          handMT: 4.0,
        ),
      ]);
      final modelWithout = LoadingLabourPdfModel.fromResult(
        result: withoutUnassigned,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      expect(modelWithout.unassignedNote, isNull);

      final bytesWithout = await PdfReportService.generateLoadingReportPdf(
        result: withoutUnassigned,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      expect(
        extractCleanPdfTokens(bytesWithout).join(' '),
        isNot(contains('have no Hand/Crane method')),
      );
    });

    test(
        'Detailed columns: Date, Location, IN/OUT appear only when values vary & no Rate column',
        () async {
      final uniformResult = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          location: 'YARD',
          qtyMT: 2.0,
          handMT: 2.0,
          dateTime: DateTime(2026, 12, 16, 9, 0),
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Pipe',
          size: '20 NB',
          type: 'IN',
          location: 'YARD',
          qtyMT: 3.0,
          craneMT: 3.0,
          dateTime: DateTime(2026, 12, 16, 11, 30),
        ),
      ]);

      final uniformModel = LoadingLabourPdfModel.fromResult(
        result: uniformResult,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'YARD',
        movementFilter: 'Inward',
        isDetailed: true,
      );
      expect(uniformModel.showDateColumn, isFalse);
      expect(uniformModel.showLocationColumn, isFalse);
      expect(uniformModel.showDirectionColumn, isFalse);

      final uniformBytes = await PdfReportService.generateLoadingReportPdf(
        result: uniformResult,
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: 'YARD',
        movementFilter: 'Inward',
        isDetailed: true,
      );
      final uniformJoined = extractCleanPdfTokens(uniformBytes).join(' ');
      expect(uniformJoined, contains('Size'));
      expect(uniformJoined, contains('Method'));
      expect(uniformJoined, contains('Qty MT'));
      expect(uniformJoined, contains('Labour Rs.'));
      expect(RegExp(r'\bDate\b').hasMatch(uniformJoined), isFalse);
      expect(RegExp(r'\bLocation\b').hasMatch(uniformJoined), isFalse);
      expect(uniformJoined.contains('IN/OUT'), isFalse);
      expect(RegExp(r'\bRate\b').hasMatch(uniformJoined), isFalse);
      expect(
        uniformJoined,
        contains(LoadingLabourFormat.rateLabel('Hand', symbol: 'Rs. ')),
      );
      expect(
        uniformJoined,
        contains(LoadingLabourFormat.rateLabel('Crane', symbol: 'Rs. ')),
      );

      final variedResult = LoadingLabourCalculator.calculate([
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          location: 'YARD',
          qtyMT: 2.0,
          handMT: 2.0,
          dateTime: DateTime(2026, 12, 15, 9, 0),
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Pipe',
          size: '20 NB',
          type: 'OUT',
          location: 'FACTORY',
          qtyMT: 3.0,
          craneMT: 3.0,
          dateTime: DateTime(2026, 12, 16, 11, 30),
        ),
      ]);

      final variedModel = LoadingLabourPdfModel.fromResult(
        result: variedResult,
        startDate: DateTime(2026, 12, 15),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: true,
      );
      expect(variedModel.showDateColumn, isTrue);
      expect(variedModel.showLocationColumn, isTrue);
      expect(variedModel.showDirectionColumn, isTrue);

      final variedBytes = await PdfReportService.generateLoadingReportPdf(
        result: variedResult,
        startDate: DateTime(2026, 12, 15),
        endDate: DateTime(2026, 12, 16),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: true,
      );
      final variedJoined = extractCleanPdfTokens(variedBytes).join(' ');
      expect(variedJoined, contains('Date'));
      expect(variedJoined, contains('Location'));
      expect(variedJoined, contains('IN/OUT'));
      expect(RegExp(r'\bRate\b').hasMatch(variedJoined), isFalse);
    });

    test(
        'large dataset: 45 materials Summary & 220 Detailed rows span multiple pages, repeat header, and keep TOTAL paired on final page',
        () async {
      final largeTxs = <StockTransaction>[];
      int id = 1;
      for (int m = 1; m <= 45; m++) {
        for (int e = 1; e <= 5; e++) {
          largeTxs.add(
            makeTx(
              txnId: 'tx_${id++}',
              itemName: 'Category ${m.toString().padLeft(2, '0')}',
              size: 'Size ${e}x10',
              type: e.isOdd ? 'IN' : 'OUT',
              location: e.isOdd ? 'YARD' : 'FACTORY',
              qtyMT: 1.5,
              handMT: e.isOdd ? 1.5 : 0.0,
              craneMT: e.isEven ? 1.5 : 0.0,
              dateTime: DateTime(2026, 12, 10 + (e % 3), 9 + e),
            ),
          );
        }
      }
      final result = LoadingLabourCalculator.calculate(largeTxs);
      expect(result.byMaterial.length, 45);
      expect(result.lines.length, 225);

      // Summary PDF (45 materials)
      final summaryBytes = await PdfReportService.generateLoadingReportPdf(
        result: result,
        startDate: DateTime(2026, 12, 10),
        endDate: DateTime(2026, 12, 13),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      final summaryPages = extractPdfPageTokenStreams(summaryBytes);
      expect(summaryPages.length, greaterThan(1));
      for (final pageTokens in summaryPages) {
        final pageText = pageTokens.join(' ');
        expect(pageText, contains('Material'));
        expect(pageText, contains('Labour Rs.'));
      }
      final lastSummaryText = summaryPages.last.join(' ');
      expect(lastSummaryText, contains('Material'));
      expect(
          RegExp(r'\bTOTAL\b(?!\s+LABOUR)').hasMatch(lastSummaryText), isTrue);
      // Last material + TOTAL are atomic, so at least one material row accompanies TOTAL on last page
      expect(lastSummaryText, contains('CATEGORY '));

      // Detailed PDF (225 rows across 45 materials)
      final detailedBytes = await PdfReportService.generateLoadingReportPdf(
        result: result,
        startDate: DateTime(2026, 12, 10),
        endDate: DateTime(2026, 12, 13),
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: true,
      );
      final detailedPages = extractPdfPageTokenStreams(detailedBytes);
      expect(detailedPages.length, greaterThan(2));
      for (final pageTokens in detailedPages) {
        final pageText = pageTokens.join(' ');
        expect(pageText, contains('Size'));
        expect(pageText, contains('Labour Rs.'));
      }
      final lastDetailedText = detailedPages.last.join(' ');
      expect(lastDetailedText, contains('Size'));
      expect(
          RegExp(r'\bTOTAL\b(?!\s+LABOUR)').hasMatch(lastDetailedText), isTrue);
      expect(lastDetailedText, contains('Subtotal'));
    });

    test(
        'smoke test: non-empty PDF bytes with footer across all filter combinations',
        () async {
      final txs = [
        makeTx(
          txnId: '1',
          itemName: 'MS Pipe',
          size: '15 NB',
          type: 'IN',
          location: 'YARD',
          qtyMT: 4.0,
          handMT: 4.0,
        ),
        makeTx(
          txnId: '2',
          itemName: 'MS Angle',
          size: '40x5',
          type: 'OUT',
          location: 'FACTORY',
          qtyMT: 3.0,
          craneMT: 3.0,
        ),
      ];

      for (final isDetailed in [false, true]) {
        for (final movement in ['All', 'Inward', 'Outward']) {
          for (final location in ['ALL', 'YARD', 'FACTORY']) {
            for (final search in ['', 'Pipe']) {
              final result = LoadingLabourCalculator.calculate(
                txs,
                locationFilter: location,
                movementFilter: movement,
                searchQuery: search,
              );
              final bytes = await PdfReportService.generateLoadingReportPdf(
                result: result,
                startDate: DateTime(2026, 12, 16),
                endDate: DateTime(2026, 12, 16),
                location: location,
                movementFilter: movement,
                isDetailed: isDetailed,
                searchQuery: search,
              );
              expect(bytes, isNotEmpty);
              expect(String.fromCharCodes(bytes.take(4)), '%PDF');
              final text = extractCleanPdfTokens(bytes).join(' ');
              expect(text, contains('From steel to structure'));
              expect(text, contains('Page 1 of 1'));
              expect(text, contains('Generated by MSM One'));
              expect(text,
                  contains(LoadingRates.handRatePerMt.toInt().toString()));
              expect(text,
                  contains(LoadingRates.craneRatePerMt.toInt().toString()));
            }
          }
        }
      }
    });

    test(
        'PDF parity: backdated row 8892 & cross-midnight IST rows match identically across Daily Summary PDF and Loading PDF',
        () async {
      final txs = [
        StockTransaction.fromJson({
          'id': 8892,
          'txn_id': 'TXN-8892',
          'date': '2026-12-15 00:00:00+00',
          'created_at': '2026-12-16 05:50:49.806249+00',
          'item_name': 'Binding Wire',
          'size': '18G 25kg',
          'txn_type': 'OUT',
          'qty_mt': 2.0,
          'hand_mt': 2.0,
          'location': 'FACTORY',
        }),
        StockTransaction.fromJson({
          'id': 8901,
          'txn_id': 'TXN-8901',
          'date': '2026-12-16 06:00:00+00',
          'created_at': '2026-12-16 06:00:00+00',
          'item_name': 'MS Pipe',
          'size': '25 NB',
          'txn_type': 'OUT',
          'qty_mt': 23.121,
          'crane_mt': 23.121,
          'location': 'YARD',
        }),
        StockTransaction.fromJson({
          'id': 8956,
          'txn_id': 'TXN-8956',
          'date': '2026-12-16 18:45:00+00', // 2026-12-17 00:15 IST
          'created_at': '2026-12-16 18:45:00+00',
          'item_name': 'MS Angle',
          'size': '50x50x5',
          'txn_type': 'IN',
          'qty_mt': 8.920,
          'crane_mt': 8.920,
          'location': 'YARD',
        }),
      ];

      final dec16 = DateTime(2026, 12, 16);
      final loadingDec16 = LoadingLabourCalculator.calculate(
        txs,
        startDate: dec16,
        endDate: dec16,
      );
      final dailyDec16 = ReportCalculators.calculateDailyMovement(
        txs,
        DateTimeRange(start: dec16, end: dec16),
      );

      final loadingModel = LoadingLabourPdfModel.fromResult(
        result: loadingDec16,
        startDate: dec16,
        endDate: dec16,
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      expect(loadingModel.totalRow.totalMt, closeTo(23.121, 0.0001));

      final loadingPdf = await PdfReportService.generateLoadingReportPdf(
        result: loadingDec16,
        startDate: dec16,
        endDate: dec16,
        location: 'ALL',
        movementFilter: 'All',
        isDetailed: false,
      );
      final dailyPdf = await PdfReportService.generateDailySummaryPdf(
        date: dec16,
        entries: dailyDec16,
        selectedMode: 'Summary',
        isOutward: true,
        flowMode: 'Outward',
        startDate: dec16,
        endDate: dec16,
        location: 'ALL',
      );

      final loadingText = extractCleanPdfTokens(loadingPdf).join(' ');
      final dailyText = extractCleanPdfTokens(dailyPdf).join(' ');
      expect(loadingText, contains('23.121'));
      expect(loadingText, isNot(contains('BINDING WIRE')));
      expect(dailyText, contains('23.121'));
      expect(dailyText, isNot(contains('BINDING WIRE')));
    });
  });
}
