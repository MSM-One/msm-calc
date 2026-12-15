import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/models/report_models.dart';
import 'package:msm_calc/screens/dealer_stock_share_screen.dart';
import 'package:msm_calc/services/pdf_report_service.dart';

int _indexOf(List<int> source, List<int> pattern, int fromIndex) {
  if (pattern.isEmpty) return fromIndex;
  outer:
  for (int i = fromIndex; i <= source.length - pattern.length; i++) {
    for (int j = 0; j < pattern.length; j++) {
      if (source[i + j] != pattern[j]) continue outer;
    }
    return i;
  }
  return -1;
}

List<String> extractPdfTextTokens(Uint8List bytes) {
  List<String> tokens = [];
  final streamHeader = 'stream'.codeUnits;
  final endStreamHeader = 'endstream'.codeUnits;

  int idx = 0;
  while (idx < bytes.length) {
    final start = _indexOf(bytes, streamHeader, idx);
    if (start == -1) break;
    var contentStart = start + streamHeader.length;
    while (contentStart < bytes.length &&
        (bytes[contentStart] == 10 || bytes[contentStart] == 13)) {
      contentStart++;
    }
    final end = _indexOf(bytes, endStreamHeader, contentStart);
    if (end == -1) break;
    var contentEnd = end;
    while (contentEnd > contentStart &&
        (bytes[contentEnd - 1] == 10 || bytes[contentEnd - 1] == 13)) {
      contentEnd--;
    }

    try {
      final slice = bytes.sublist(contentStart, contentEnd);
      final decompressed = zlib.decode(slice);
      final decompressedStr = String.fromCharCodes(decompressed);
      final matches = RegExp(r'\((.*?)\)').allMatches(decompressedStr);
      for (var m in matches) {
        final val = m.group(1);
        if (val != null && val.isNotEmpty) {
          tokens.add(val);
        }
      }
    } catch (_) {}

    idx = end + endStreamHeader.length;
  }
  return tokens;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Daily Summary PDF Generator Tests', () {
    test(
        'generateDailySummaryPdf generates valid Summary mode PDF with ASCII hyphens',
        () async {
      final entries = [
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '1" (1.2mm)',
          openingQty: 10.0,
          inQty: 27.240,
          outQty: 56.170,
          closingQty: 0.0,
        ),
        DailyMovementEntry(
          itemName: 'MS Angle',
          category: 'MS Angle',
          size: '25x3',
          openingQty: 5.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 5.0,
        ),
      ];

      final pdfBytes = await PdfReportService.generateDailySummaryPdf(
        date: DateTime(2026, 9, 2),
        entries: entries,
        selectedMode: 'Summary',
        flowMode: 'Summary',
        location: 'YARD',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, true);

      final header = String.fromCharCodes(pdfBytes.take(4));
      expect(header, '%PDF');

      final tokens = extractPdfTextTokens(pdfBytes);
      final combined = tokens.join(' ');

      expect(combined.contains('\u2014'), isFalse,
          reason: 'PDF should not contain Unicode em-dash U+2014');
      expect(combined.contains('\u2013'), isFalse,
          reason: 'PDF should not contain Unicode en-dash U+2013');
      expect(combined.contains('DAILY STOCK MOVEMENT SUMMARY'), isTrue);
      expect(combined.contains('MS PIPE'), isTrue);
      expect(combined.contains('MS ANGLE'), isTrue);
    });

    test(
        'generateDailySummaryPdf in Detailed mode generates 5-column compact PDF with zero-movement category handling',
        () async {
      final entries = [
        // Category 1: MS Pipe with activity
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '1" (1.2mm)',
          openingQty: 10.0,
          inQty: 27.240,
          outQty: 56.170,
          closingQty: 0.0,
        ),
        // Category 1 inactive size (should be filtered out in multi-category detailed PDF)
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '2" (2.0mm)',
          openingQty: 15.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 15.0,
        ),
        // Category 2: MS Angle with zero movements today (should generate compact 1-line summary)
        DailyMovementEntry(
          itemName: 'MS Angle',
          category: 'MS Angle',
          size: '25x3',
          openingQty: 5.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 5.0,
        ),
      ];

      final pdfBytes = await PdfReportService.generateDailySummaryPdf(
        date: DateTime(2026, 9, 2),
        entries: entries,
        selectedMode: 'Detailed',
        flowMode: 'Detailed',
        location: 'ALL',
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, true);

      final header = String.fromCharCodes(pdfBytes.take(4));
      expect(header, '%PDF');

      final tokens = extractPdfTextTokens(pdfBytes);
      final combined = tokens.join(' ');

      expect(combined.contains('\u2014'), isFalse);
      expect(combined.contains('\u2013'), isFalse);
      // Contains compact no-transaction summary text
      expect(combined.contains('MS ANGLE - No Transactions Today'), isTrue);
      // Contains overall total movement text
      expect(combined.contains('OVERALL TOTAL MOVEMENT'), isTrue);
      // Inactive size in multi-category should NOT be rendered in table
      expect(combined.contains('2" (2.0mm)'), isFalse);
      // Active size should render unsigned Inward/Outward and signed negative Net Qty
      expect(combined.contains('27.240'), isTrue);
      expect(combined.contains('+27.240'), isFalse);
      expect(combined.contains('56.170'), isTrue);
      expect(combined.contains('-56.170'), isFalse);
      expect(combined.contains('-28.930'), isTrue);
      expect(combined.contains('Net: -28.930 MT'), isTrue);
    });

    test(
        'generateDailySummaryPdf with activeOnly: false exports all registered sizes across categories',
        () async {
      final entries = [
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '1" (1.2mm)',
          openingQty: 10.0,
          inQty: 27.240,
          outQty: 56.170,
          closingQty: 0.0,
        ),
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '2" (2.0mm)',
          openingQty: 15.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 15.0,
        ),
        DailyMovementEntry(
          itemName: 'MS Angle',
          category: 'MS Angle',
          size: '25x3',
          openingQty: 5.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 5.0,
        ),
      ];

      final pdfBytes = await PdfReportService.generateDailySummaryPdf(
        date: DateTime(2026, 9, 2),
        entries: entries,
        selectedMode: 'Detailed',
        flowMode: 'Detailed',
        location: 'ALL',
        activeOnly: false,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, true);

      final tokens = extractPdfTextTokens(pdfBytes);
      final combined = tokens.join(' ');

      // In All Sizes mode, the inactive sizes are preserved in the table
      expect(combined.contains('2"'), isTrue);
      expect(combined.contains('25x3'), isTrue);
      expect(combined.contains('27.240'), isTrue);
      expect(combined.contains('+27.240'), isFalse);
      expect(combined.contains('56.170'), isTrue);
      expect(combined.contains('-56.170'), isFalse);
      expect(combined.contains('-28.930'), isTrue);
      expect(combined.contains('OVERALL TOTAL MOVEMENT'), isTrue);
    });

    test(
        'generateDailySummaryPdf in Detailed mode for single category preserves registered sizes',
        () async {
      final singleCatEntries = [
        DailyMovementEntry(
          itemName: 'MS Angle',
          category: 'MS Angle',
          size: '25x3',
          openingQty: 5.0,
          inQty: 0.0,
          outQty: 0.0,
          closingQty: 5.0,
        ),
        DailyMovementEntry(
          itemName: 'MS Angle',
          category: 'MS Angle',
          size: '25x5',
          openingQty: 10.0,
          inQty: 1.5,
          outQty: 0.5,
          closingQty: 11.0,
        ),
      ];

      final pdfBytes = await PdfReportService.generateDailySummaryPdf(
        date: DateTime(2026, 9, 2),
        entries: singleCatEntries,
        selectedMode: 'Detailed',
        flowMode: 'Detailed',
        location: 'YARD',
        activeOnly: false,
      );

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, true);

      final header = String.fromCharCodes(pdfBytes.take(4));
      expect(header, '%PDF');

      final tokens = extractPdfTextTokens(pdfBytes);
      final combined = tokens.join(' ');

      expect(combined.contains('\u2014'), isFalse);
      expect(combined.contains('\u2013'), isFalse);
      // Single category includes the zero-movement size
      expect(combined.contains('25x3'), isTrue);
      expect(combined.contains('25x5'), isTrue);
      expect(combined.contains('CATEGORY TOTAL'), isTrue);
      expect(combined.contains('1.500'), isTrue);
      expect(combined.contains('+1.500'), isFalse);
      expect(combined.contains('0.500'), isTrue);
      expect(combined.contains('-0.500'), isFalse);
      expect(combined.contains('1.000'), isTrue);
      expect(combined.contains('+1.000'), isFalse);
      expect(combined.contains('Net: 1.000 MT'), isTrue);
    });

    test('generateDailySummaryPdf filters by Inward and Outward flowMode',
        () async {
      final entries = [
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 5.0,
          outQty: 0.0,
          closingQty: 15.0,
        ),
        DailyMovementEntry(
          itemName: 'Flats',
          category: 'Flats',
          size: '25x5',
          openingQty: 10.0,
          inQty: 0.0,
          outQty: 3.0,
          closingQty: 7.0,
        ),
      ];

      final inwardPdf = await PdfReportService.generateDailySummaryPdf(
        date: DateTime(2026, 9, 2),
        entries: entries,
        selectedMode: 'Summary',
        flowMode: 'Inward',
      );
      final inwardText = extractPdfTextTokens(inwardPdf).join(' ');
      expect(inwardText.contains('DAILY INWARD STOCK MOVEMENT'), isTrue);
      expect(inwardText.contains('MS PIPE'), isTrue);
      expect(inwardText.contains('FLATS'), isFalse);

      final outwardPdf = await PdfReportService.generateDailySummaryPdf(
        date: DateTime(2026, 9, 2),
        entries: entries,
        selectedMode: 'Detailed',
        isOutward: true,
        flowMode: 'Outward',
      );
      final outwardTokens = extractPdfTextTokens(outwardPdf);
      final outwardText = outwardTokens.join(' ');
      expect(outwardText.contains('DAILY OUTWARD STOCK MOVEMENT'), isTrue);
      expect(outwardText.contains('DETAILED'), isTrue);
      expect(outwardText.contains('FLATS'), isTrue);
      expect(outwardText.contains('MS PIPE'), isFalse);
      // Outward column & overall Outward total are unsigned, while Net Qty is signed negative
      expect(outwardTokens, contains('3.000'));
      expect(outwardText.contains('3.000 MT'), isTrue);
      expect(outwardText.contains('Net: -3.000 MT'), isTrue);
    });

    test(
        'generateDailySummaryPdf enforces unsigned Inward/Outward and signed negative / unsigned non-negative Net across Summary and Detailed PDFs',
        () async {
      final entries = [
        // Positive net: 2.470 - 0.500 = 1.970
        DailyMovementEntry(
          itemName: 'MS Pipe',
          category: 'MS Pipe',
          size: '15 NB',
          openingQty: 10.0,
          inQty: 2.470,
          outQty: 0.500,
          closingQty: 11.970,
        ),
        // Negative net: 0.490 - 1.000 = -0.510
        DailyMovementEntry(
          itemName: 'MS Angle',
          category: 'MS Angle',
          size: '25x3',
          openingQty: 10.0,
          inQty: 0.490,
          outQty: 1.000,
          closingQty: 9.490,
        ),
        // Near-zero negative net (-0.0002 -> must format as 0.000, never -0.000)
        DailyMovementEntry(
          itemName: 'Flats',
          category: 'Flats',
          size: '25x5',
          openingQty: 5.0,
          inQty: 1.000,
          outQty: 1.0002,
          closingQty: 4.9998,
        ),
      ];

      // Grand totals: In = 3.960, Out = 2.5002 -> 2.500, Net = 1.4598 -> 1.460
      for (final mode in ['Summary', 'Detailed']) {
        final pdfBytes = await PdfReportService.generateDailySummaryPdf(
          date: DateTime(2026, 9, 2),
          entries: entries,
          selectedMode: mode,
          flowMode: 'Net Qty',
          location: 'ALL',
        );
        final text = extractPdfTextTokens(pdfBytes).join(' ');

        // Inward & Outward are unsigned (no + or -)
        expect(text.contains('2.470'), isTrue);
        expect(text.contains('+2.470'), isFalse);
        expect(text.contains('0.500'), isTrue);
        expect(text.contains('-0.500'), isFalse);
        expect(text.contains('1.000'), isTrue);
        expect(text.contains('-1.000'), isFalse);

        // Positive Net has no +, negative Net has -, near-zero has no -0.000
        expect(text.contains('1.970'), isTrue);
        expect(text.contains('+1.970'), isFalse);
        expect(text.contains('-0.510'), isTrue);
        expect(text.contains('-0.000'), isFalse);
        expect(text.contains('1.460 MT'), isTrue);
        expect(text.contains('+1.460'), isFalse);

        if (mode == 'Detailed') {
          expect(text.contains('Net: 1.970 MT'), isTrue);
          expect(text.contains('Net: -0.510 MT'), isTrue);
          expect(text.contains('Net: 0.000 MT'), isTrue);
        }
      }
    });
  });

  group('Stock Sheet PDF Generator Tests', () {
    test(
        'strips MS Pipe (1-27)/(28-53) prefixes, normalizes x, highlights negative stock, and adds totals',
        () async {
      final rows = <Map<String, dynamic>>[
        {
          'category_name': 'MS Pipe',
          'size_label': '1.5" × 0.75"   40 × 20 (2.0)',
          'unit_weight_kg': 11,
          'current_stock_mt': -0.010,
        },
        for (int i = 2; i <= 53; i++)
          {
            'category_name': 'MS Pipe',
            'size_label': 'Size $i × 10',
            'unit_weight_kg': 5,
            'current_stock_mt': 1.000,
          },
      ];

      final pdfBytes = await generateStockSheetPdfBytes(
        selectedRows: rows,
        activeLocation: 'YARD',
        currentDateStr: '09/12/2026',
      );

      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

      final tokens = extractPdfTextTokens(pdfBytes);
      final combined = tokens.join(' ');

      expect(combined.contains('MS Pipe (1-27)'), isFalse);
      expect(combined.contains('MS Pipe (28-53)'), isFalse);
      expect(combined.contains('1.5"x0.75" 40x20'), isTrue);
      expect(combined.contains('Items 1-27'), isTrue);
      expect(combined.contains('Items 28-53'), isTrue);
      expect(combined.contains('-0.010 MT'), isTrue);
      expect(combined.contains('Total MS PIPE: 51.990 MT'), isTrue);
      expect(combined.contains('TOTAL MS PIPE'), isTrue);
      expect(combined.contains('51.990 MT'), isTrue);
    });
  });
}
