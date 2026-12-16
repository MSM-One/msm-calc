import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/models/report_models.dart';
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

List<String> _extractPdfTextTokens(Uint8List bytes) {
  final List<String> tokens = [];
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
      for (int i = 0; i < decompressedStr.length; i++) {
        if (decompressedStr.codeUnitAt(i) != 40 /* '(' */) continue;
        final StringBuffer sb = StringBuffer();
        i++;
        while (i < decompressedStr.length) {
          final int code = decompressedStr.codeUnitAt(i);
          if (code == 92 /* '\\' */ && i + 1 < decompressedStr.length) {
            i++;
            sb.writeCharCode(decompressedStr.codeUnitAt(i));
          } else if (code == 41 /* ')' */) {
            break;
          } else {
            sb.writeCharCode(code);
          }
          i++;
        }
        final val = sb.toString();
        if (val.isNotEmpty) {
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

  group('Stock Movement Summary PDF Template Tests', () {
    test(
        'renders MSM One header, scope with ALL fallback, TOTAL INVENTORY hero, 2-column 3-decimal MT table, and standard footer',
        () async {
      final entries = [
        StockMovementEntry(
          category: 'MS Pipe',
          item: 'MS Pipe',
          sizes: [
            StockSizeMovement(
              label: '1" (1.2mm)',
              opening: 100.0,
              inQty: 50.0,
              outQty: 7.690,
              closing: 142.310,
            ),
          ],
        ),
        StockMovementEntry(
          category: 'CR Sheet',
          item: 'CR Sheet',
          sizes: [
            StockSizeMovement(
              label: '2mm',
              opening: 10.0,
              inQty: 0.0,
              outQty: 5.0,
              closing: 5.000,
            ),
          ],
        ),
        StockMovementEntry(
          category: 'Safety Tape',
          item: 'Safety Tape',
          sizes: [
            StockSizeMovement(
              label: 'Standard',
              opening: 2.0,
              inQty: 1.0,
              outQty: 0.0,
              closing: 3.000,
            ),
          ],
        ),
        StockMovementEntry(
          category: 'MS Angle',
          item: 'MS Angle',
          sizes: [
            StockSizeMovement(
              label: '25x3',
              opening: 200.0,
              inQty: 0.0,
              outQty: 4.882,
              closing: 195.118,
            ),
          ],
        ),
      ];

      final bytes = await PdfReportService.generateMovementReport(
        startDate: DateTime(2026, 12, 16),
        endDate: DateTime(2026, 12, 16),
        location: '   ', // Blank falls back to ALL
        entries: entries,
        isDetailed: false,
      );

      expect(String.fromCharCodes(bytes.take(4)), '%PDF');

      final tokens = _extractPdfTextTokens(bytes);
      final combined = tokens.join(' ');

      // Title, brand & scope line
      expect(combined, contains('MSM One'));
      expect(combined, contains('STOCK MOVEMENT SUMMARY'));
      expect(
        combined,
        contains('Location: ALL | Period: 16 Dec 2026 to 16 Dec 2026'),
      );

      // Summary hero block (142.310 + 5.000 + 3.000 + 195.118 = 345.428 MT)
      expect(combined, contains('TOTAL INVENTORY'));
      expect(combined, contains('345.428 MT'));

      // Two-column Category Closing table headers and 3-decimal MT cells
      expect(combined, contains('ITEM NAME'));
      expect(combined, contains('Closing (MT)'));
      expect(combined, contains('MS PIPE'));
      expect(combined, contains('142.310'));
      expect(combined, contains('MS ANGLE'));
      expect(combined, contains('195.118'));
      expect(combined, contains('CR SHEET'));
      expect(combined, contains('5.000'));
      // Unit-keyword category still renders 3 decimals under Closing (MT)
      expect(combined, contains('SAFETY TAPE'));
      expect(combined, contains('3.000'));

      // Canonical ordering places MS PIPE before CR SHEET
      expect(
        combined.indexOf('MS PIPE'),
        lessThan(combined.indexOf('CR SHEET')),
      );

      // Standard stamp & footer
      expect(combined, contains('Generated by MSM One |'));
      expect(
        combined,
        contains(
            'Prepared By: Relationship Manager | Measurement Units: Metric Tons (MT)'),
      );
      expect(combined, contains('From steel to structure'));
      expect(combined, contains('Page 1 of 1'));
    });

    test(
        'generateInventorySummaryPdf preserves explicit location and negative closing MT formatting',
        () async {
      final entries = [
        StockMovementEntry(
          category: 'GATE Channel',
          item: 'GATE Channel',
          sizes: [
            StockSizeMovement(
              label: '40x20',
              opening: 1.0,
              inQty: 0.0,
              outQty: 3.5,
              closing: -2.500,
            ),
          ],
        ),
      ];

      final bytes = await PdfReportService.generateInventorySummaryPdf(
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 16),
        location: 'YARD',
        entries: entries,
      );

      final combined = _extractPdfTextTokens(bytes).join(' ');
      expect(combined, contains('STOCK MOVEMENT SUMMARY'));
      expect(
        combined,
        contains('Location: YARD | Period: 01 Dec 2026 to 16 Dec 2026'),
      );
      expect(combined, contains('-2.500 MT'));
      expect(combined, contains('GATE CHANNEL'));
      expect(combined, contains('-2.500'));
    });
  });
}
