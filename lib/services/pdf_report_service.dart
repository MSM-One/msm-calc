import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../utils/file_download_helper.dart' as download_helper;

import '../utils/formatters.dart';

import '../models/loading_labour_pdf_model.dart';
import '../models/report_models.dart';
import '../models/stock_models.dart';
import '../services/data_repository.dart';
import '../services/loading_labour_calculator.dart';
import '../utils/sorting_utils.dart';
import '../utils/item_order_util.dart';
import '../utils/report_filename.dart';

class PdfReportService {
  static final PdfColor logoRed = PdfColor.fromHex('#C61A22');
  static final PdfColor inwardGreen = PdfColor.fromHex('#16A34A');
  static final PdfColor outwardRed = PdfColor.fromHex('#DC2626');
  static final PdfColor mutedSlate = PdfColor.fromHex('#94A3B8');

  static String _fmtUnsignedCell(double val, {bool includeUnit = false}) {
    if (!val.isFinite || (val.abs() * 1000).round() == 0) return '-';
    return formatDisplayMT(val, unsigned: true, includeUnit: includeUnit);
  }

  static String _fmtNetCell(
    double val, {
    bool includeUnit = false,
    bool dashOnZero = false,
  }) {
    if (!val.isFinite || (val * 1000).round() == 0) {
      return dashOnZero ? '-' : (includeUnit ? '0.000 MT' : '0.000');
    }
    return formatDisplayMT(val, unsigned: false, includeUnit: includeUnit);
  }

  static PdfColor _netPdfColor(double val) {
    return isNegativeDisplayMT(val) ? outwardRed : inwardGreen;
  }

  static Future<pw.ImageProvider?> _loadLogo() async {
    try {
      final data = await rootBundle.load('assets/dashboard_logo.jpg');
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (e) {
      // Suppress logo loading errors as per user request
      return null;
    }
  }

  static Future<pw.ImageProvider?> _loadBrandLogo() async {
    try {
      final data = await rootBundle.load('assets/sTEEL MART .jpg');
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (e) {
      return null;
    }
  }

  static Future<pw.ImageProvider?> _loadLetterhead() async {
    try {
      final data = await rootBundle.load('assets/Steel Marat Letterhead.png');
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (e) {
      return null;
    }
  }

  static pw.Document _createDocument() {
    return pw.Document(
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
    );
  }

  static Future<Uint8List> generateMovementReport({
    required DateTime startDate,
    required DateTime endDate,
    required String location,
    required List<StockMovementEntry> entries,
    bool isDetailed = true,
    String? reportTitle,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');
    final dateRange = '${df.format(startDate)} to ${df.format(endDate)}';
    final String effectiveLocation =
        location.trim().isEmpty ? 'ALL' : location.trim();

    // Summary Stats
    final double totalBalance = entries.fold(0, (sum, e) => sum + e.closing);

    // Grouping: Category -> Item Entry
    Map<String, List<StockMovementEntry>> nested = {};
    for (var e in entries) {
      final String cat = DataRepository.canonicalizeCategory(e.category);
      nested.putIfAbsent(cat, () => []);
      nested[cat]!.add(e);
    }
    final categories = nested.keys.toList()
      ..sort(SortingUtils.compareCategories);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            reportTitle ??
                (isDetailed
                    ? 'DETAILED STOCK MOVEMENT REPORT'
                    : 'STOCK MOVEMENT SUMMARY'),
            'Location: $effectiveLocation | Period: $dateRange',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          content.add(pw.Center(
              child: pw.Column(children: [
            pw.Text('TOTAL INVENTORY',
                style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text(formatDisplayMT(totalBalance),
                style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: isNegativeDisplayMT(totalBalance)
                        ? outwardRed
                        : logoRed)),
          ])));
          content.add(pw.SizedBox(height: 15));

          if (!isDetailed) {
            List<List<String>> summaryData = [];
            for (var cat in categories) {
              double catTotal = 0;
              for (var e in nested[cat]!) {
                catTotal += e.closing;
              }
              summaryData.add([
                cat.toUpperCase(),
                formatDisplayMT(catTotal, includeUnit: false),
              ]);
            }

            content.add(
              pw.Center(
                child: pw.SizedBox(
                  width: 250,
                  child: pw.TableHelper.fromTextArray(
                    border: pw.TableBorder.all(
                        color: PdfColors.grey300, width: 0.5),
                    headerDecoration: pw.BoxDecoration(color: logoRed),
                    headerStyle: pw.TextStyle(
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 10),
                    cellStyle: const pw.TextStyle(fontSize: 10),
                    cellPadding: const pw.EdgeInsets.symmetric(
                        vertical: 3, horizontal: 8),
                    rowDecoration:
                        const pw.BoxDecoration(color: PdfColors.grey50),
                    columnWidths: {
                      0: const pw.FixedColumnWidth(
                          160), // Item Name Category (e.g., MS PIPE, MS ANGLE)
                      1: const pw.FixedColumnWidth(90), // Closing (MT)
                    },
                    headers: ['ITEM NAME', 'Closing (MT)'],
                    data: summaryData,
                    cellAlignments: {
                      0: pw.Alignment.centerLeft,
                      1: pw.Alignment.centerRight
                    },
                  ),
                ),
              ),
            );
          } else {
            for (var cat in categories) {
              final items = nested[cat]!;
              items.sort(
                  (a, b) => SortingUtils.compareCategories(a.item, b.item));

              content.add(
                pw.Center(
                  child: pw.SizedBox(
                    width: 400,
                    child: pw.Container(
                      width: double.infinity,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 8),
                      decoration:
                          const pw.BoxDecoration(color: PdfColors.grey200),
                      child: pw.Text(cat.toUpperCase(),
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 10,
                              color: PdfColors.red900)),
                    ),
                  ),
                ),
              );
              content.add(pw.SizedBox(height: 5));

              List<List<dynamic>> tableData = [];
              double catCl = 0;

              for (var itemEntry in items) {
                itemEntry.sizes.sort(
                    (a, b) => SortingUtils.compareSizes(a.label, b.label));
                for (var s in itemEntry.sizes) {
                  tableData.add([
                    pw.Text('${itemEntry.item} ${_pSizeLabel(cat, s.label)}',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.normal,
                            fontSize: 10,
                            color: PdfColors.black)),
                    pw.Text(formatDisplayMT(s.opening, includeUnit: false),
                        style: pw.TextStyle(
                            fontSize: 10,
                            color: isNegativeDisplayMT(s.opening)
                                ? outwardRed
                                : PdfColors.black)),
                    pw.Text(
                        formatDisplayMT(s.inQty,
                            unsigned: true, includeUnit: false),
                        style: pw.TextStyle(
                            fontSize: 10,
                            color: (s.inQty.abs() * 1000).round() > 0
                                ? inwardGreen
                                : PdfColors.black)),
                    pw.Text(
                        formatDisplayMT(s.outQty,
                            unsigned: true, includeUnit: false),
                        style: pw.TextStyle(
                            fontSize: 10,
                            color: (s.outQty.abs() * 1000).round() > 0
                                ? outwardRed
                                : PdfColors.black)),
                    pw.Text(formatDisplayMT(s.closing, includeUnit: false),
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                            color: isNegativeDisplayMT(s.closing)
                                ? outwardRed
                                : PdfColors.black)),
                  ]);
                  catCl += s.closing;
                }
              }

              content.add(
                pw.Center(
                  child: pw.SizedBox(
                    width: 450,
                    child: pw.TableHelper.fromTextArray(
                      border: pw.TableBorder.all(
                          color: PdfColors.grey200, width: 0.5),
                      headerDecoration: pw.BoxDecoration(color: logoRed),
                      headerStyle: pw.TextStyle(
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 10),
                      cellStyle: const pw.TextStyle(fontSize: 10),
                      cellPadding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 4),
                      oddRowDecoration:
                          const pw.BoxDecoration(color: PdfColors.grey50),
                      headerAlignment: pw.Alignment.centerRight,
                      cellAlignment: pw.Alignment.centerRight,
                      columnWidths: {
                        0: const pw.FixedColumnWidth(170), // Size Description
                        1: const pw.FixedColumnWidth(65), // Opening (MT)
                        2: const pw.FixedColumnWidth(65), // Inward (MT)
                        3: const pw.FixedColumnWidth(65), // Outward (MT)
                        4: const pw.FixedColumnWidth(70), // Closing (MT)
                      },
                      headers: [
                        'Size Description',
                        'Opening',
                        'Inward',
                        'Outward',
                        'Closing'
                      ],
                      data: tableData,
                      cellAlignments: {
                        0: pw.Alignment.centerLeft,
                        1: pw.Alignment.centerRight,
                        2: pw.Alignment.centerRight,
                        3: pw.Alignment.centerRight,
                        4: pw.Alignment.centerRight,
                      },
                    ),
                  ),
                ),
              );

              content.add(
                pw.Center(
                  child: pw.SizedBox(
                    width: 450,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 6, horizontal: 8),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey100,
                        border:
                            pw.Border.all(color: PdfColors.grey400, width: 1.5),
                      ),
                      child: pw.Row(
                        children: [
                          pw.Expanded(
                              flex: 3,
                              child: pw.Text('TOTAL CATEGORY',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold,
                                      fontSize: 11,
                                      color: PdfColors.black))),
                          pw.Spacer(),
                          pw.Expanded(
                              flex: 1,
                              child: pw.Text(
                                  formatDisplayMT(catCl, includeUnit: false),
                                  textAlign: pw.TextAlign.right,
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold,
                                      fontSize: 11,
                                      color: isNegativeDisplayMT(catCl)
                                          ? outwardRed
                                          : PdfColors.black))),
                        ],
                      ),
                    ),
                  ),
                ),
              );
              content.add(pw.SizedBox(height: 15));
            }
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateInventorySummaryPdf({
    required DateTime startDate,
    required DateTime endDate,
    required String location,
    required List<StockMovementEntry> entries,
  }) async {
    return generateMovementReport(
      startDate: startDate,
      endDate: endDate,
      location: location,
      entries: entries,
      isDetailed: false,
    );
  }

  static String _pFormat(double val, String cat, {bool unsigned = false}) {
    final lower = cat.toLowerCase();
    bool isUnit = lower.contains('tape') ||
        lower.contains('wheel') ||
        lower.contains('safety') ||
        lower.contains('packing');
    if (isUnit) {
      final int rounded = val.round();
      return (unsigned ? rounded.abs() : rounded).toString();
    }
    return formatDisplayMT(val, unsigned: unsigned, includeUnit: false);
  }

  /// Returns the size label with a conditional " kg" suffix.
  /// Excluded categories: Sqr Bar, Round Bar, Flats, Barbed Wire, GATE Channel.
  static String _pSizeLabel(String category, String sizeLabel,
      [double? unitWeight]) {
    return getFormattedSizeDisplay(sizeLabel, unitWeight);
  }

  static Future<Uint8List> generateLowStockCategoryPdf({
    required String categoryName,
    required List<ItemVariant> items,
    bool isDetailed = true,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    double total = items.fold(0.0, (sum, e) => sum + e.availableStockMT);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            'LOW STOCK REPORT: ${categoryName.toUpperCase()}',
            'Generated on ${df.format(now)}',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          content.add(
            pw.Container(
              width: double.infinity,
              padding:
                  const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
              decoration: const pw.BoxDecoration(color: PdfColors.red50),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                      'CATEGORY: ${categoryName.toUpperCase()} | Total: ${total.abs().toStringAsFixed(3)} MT',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 11,
                          color: PdfColors.red900)),
                  pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('TOTAL STOCK',
                            style: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.grey700)),
                        pw.Text('${total.abs().toStringAsFixed(3)} MT',
                            style: pw.TextStyle(
                                fontSize: 14,
                                fontWeight: pw.FontWeight.bold,
                                color: logoRed)),
                      ])
                ],
              ),
            ),
          );
          content.add(pw.SizedBox(height: 15));

          if (isDetailed) {
            List<List<String>> tableData = items.map((e) {
              double unitWeight = lookupSizeWeight(e.size);
              if (unitWeight == 0) {
                unitWeight = _extractUnitWeight(e.size);
              }
              final String formattedSize =
                  _pSizeLabel(e.itemName, e.size, unitWeight);
              return [
                '${e.itemName} - $formattedSize',
                (e.availableStockMT).toStringAsFixed(3),
              ];
            }).toList();

            content.add(
              pw.TableHelper.fromTextArray(
                border:
                    pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                headerDecoration: pw.BoxDecoration(color: logoRed),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 10),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                oddRowDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey100),
                rowDecoration: const pw.BoxDecoration(color: PdfColors.white),
                headers: ['Size Description', 'Low Stock Qty'],
                data: tableData,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight
                },
                columnWidths: {
                  0: const pw.FlexColumnWidth(3.5),
                  1: const pw.FlexColumnWidth(1)
                },
              ),
            );
          } else {
            content.add(
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border:
                      pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('SUMMARY VIEW',
                        style: const pw.TextStyle(
                            fontSize: 10, color: PdfColors.grey700)),
                    pw.Text('All items combined in this category',
                        style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ),
            );
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateCategoryMovementPdf({
    required String categoryName,
    required DateTime startDate,
    required DateTime endDate,
    required String location,
    required Map<String, List<StockMovementEntry>> items,
    required double totalClosing,
    bool isDetailed = true,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final df = DateFormat('dd MMM yyyy');
    final dateRange = '${df.format(startDate)} to ${df.format(endDate)}';
    final String effectiveLocation =
        location.trim().isEmpty ? 'ALL' : location.trim();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            'CATEGORY STOCK REPORT: ${categoryName.toUpperCase()}',
            'Location: $location | Period: $dateRange',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          content.add(pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('CATEGORY: ${categoryName.toUpperCase()}',
                    style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey900)),
                pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('TOTAL CLOSING',
                          style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.grey700)),
                      pw.Text(formatDisplayMT(totalClosing),
                          style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                              color: isNegativeDisplayMT(totalClosing)
                                  ? outwardRed
                                  : logoRed)),
                    ])
              ]));
          content.add(pw.SizedBox(height: 15));

          if (!isDetailed) {
            // Summary view only shows the category total
            content.add(pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius:
                      const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Category Summary Total',
                          style: pw.TextStyle(
                              fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      pw.Text(formatDisplayMT(totalClosing),
                          style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                              color: isNegativeDisplayMT(totalClosing)
                                  ? outwardRed
                                  : logoRed)),
                    ])));
            return content;
          }

          double catIn = 0;
          double catOut = 0;
          double catCl = 0;

          List<List<String>> tableData = [];

          final sortedItems = items.keys.toList()
            ..sort(SortingUtils.compareCategories);

          for (var itemName in sortedItems) {
            final entries = items[itemName]!;
            for (var entry in entries) {
              entry.sizes
                  .sort((a, b) => SortingUtils.compareSizes(a.label, b.label));
              for (var size in entry.sizes) {
                catIn += size.inQty.abs();
                catOut += size.outQty.abs();
                catCl += size.closing;
                tableData.add([
                  _pSizeLabel(categoryName, size.label),
                  _pFormat(size.inQty, categoryName, unsigned: true),
                  _pFormat(size.outQty, categoryName, unsigned: true),
                  _pFormat(size.closing, categoryName),
                ]);
              }
            }
          }

          if (tableData.isEmpty) {
            tableData.add(['No size-wise movement data found', '-', '-', '-']);
          }

          content.add(
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              headerDecoration: pw.BoxDecoration(color: logoRed),
              headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 8),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding:
                  const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 4),
              rowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1),
                2: const pw.FlexColumnWidth(1),
                3: const pw.FlexColumnWidth(1),
              },
              headers: ['ITEM SPECIFICATION', 'IN', 'OUT', 'CLOSE'],
              data: tableData,
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
            ),
          );

          content.add(
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: PdfColors.grey400, width: 1.5),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('CATEGORY TOTAL',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 8,
                          color: PdfColors.black)),
                  pw.Text(formatDisplayMT(catCl),
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 8,
                          color: isNegativeDisplayMT(catCl)
                              ? outwardRed
                              : PdfColors.black)),
                ],
              ),
            ),
          );

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, DateTime.now()),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateDeadStockPdf({
    required List<DeadStockEntry> entries,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            'NON-MOVING STOCK REPORT', 'Generated on ${df.format(now)}', logo),
        build: (context) {
          List<pw.Widget> content = [];

          // Group by category
          Map<String, List<DeadStockEntry>> grouped = {};
          for (var e in entries) {
            grouped.putIfAbsent(e.category, () => []);
            grouped[e.category]!.add(e);
          }
          final sortedCats = grouped.keys.toList()
            ..sort(SortingUtils.compareCategories);

          for (var cat in sortedCats) {
            final catItems = grouped[cat]!;
            catItems.sort((a, b) {
              int cmp = SortingUtils.compareCategories(a.itemName, b.itemName);
              if (cmp != 0) return cmp;
              return SortingUtils.compareSizes(a.size, b.size);
            });

            content.add(
              pw.Center(
                child: pw.SizedBox(
                  width: 460,
                  child: pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 4, horizontal: 8),
                    decoration:
                        const pw.BoxDecoration(color: PdfColors.grey200),
                    child: pw.Text(cat.toUpperCase(),
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                            color: PdfColors.red900)),
                  ),
                ),
              ),
            );
            content.add(pw.SizedBox(height: 5));

            List<List<String>> tableData = catItems
                .map((e) => [
                      e.itemName,
                      _pSizeLabel(e.category, e.size),
                      e.currentQty.toStringAsFixed(3),
                      e.daysSinceLastMovement == -1
                          ? '-'
                          : '${e.daysSinceLastMovement} Days'
                    ])
                .toList();

            content.add(
              pw.Center(
                child: pw.SizedBox(
                  width: 460,
                  child: pw.TableHelper.fromTextArray(
                    border: pw.TableBorder.all(
                        color: PdfColors.grey200, width: 0.5),
                    headerDecoration: pw.BoxDecoration(color: logoRed),
                    headerStyle: pw.TextStyle(
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 8),
                    cellStyle: const pw.TextStyle(fontSize: 8),
                    cellPadding: const pw.EdgeInsets.symmetric(
                        vertical: 2, horizontal: 4),
                    oddRowDecoration:
                        const pw.BoxDecoration(color: PdfColors.grey50),
                    headers: [
                      'Item Name',
                      'Size Spec',
                      'Dead Stock (MT)',
                      'Duration'
                    ],
                    data: tableData,
                    cellAlignments: {
                      0: pw.Alignment.centerLeft,
                      1: pw.Alignment.centerLeft,
                      2: pw.Alignment.centerRight,
                      3: pw.Alignment.center,
                    },
                    columnWidths: {
                      0: const pw.FlexColumnWidth(1.2),
                      1: const pw.FlexColumnWidth(2.0),
                      2: const pw.FlexColumnWidth(1.2),
                      3: const pw.FlexColumnWidth(1.0),
                    },
                  ),
                ),
              ),
            );
            content.add(pw.SizedBox(height: 15));
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateDeadStockCategoryPdf({
    required String categoryName,
    required List<DeadStockEntry> entries,
    bool isDetailed = true,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            'NON-MOVING STOCK REPORT: ${categoryName.toUpperCase()}',
            'Generated on ${df.format(now)}',
            logo),
        build: (context) {
          if (isDetailed) {
            List<List<String>> tableData = entries.map((e) {
              double unitWeight = lookupSizeWeight(e.size);
              if (unitWeight == 0) {
                unitWeight = _extractUnitWeight(e.size);
              }
              final String formattedSize =
                  _pSizeLabel(e.itemName, e.size, unitWeight);
              return [
                '${e.itemName} - $formattedSize',
                e.currentQty.toStringAsFixed(3),
              ];
            }).toList();

            return [
              pw.SizedBox(height: 10),
              pw.TableHelper.fromTextArray(
                border:
                    pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                headerDecoration: pw.BoxDecoration(color: logoRed),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 8),
                cellPadding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                oddRowDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey50),
                headers: ['Size Description', 'Non-Moving Qty'],
                data: tableData,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight,
                },
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1.2),
                },
              ),
            ];
          } else {
            double total = entries.fold(0, (sum, e) => sum + e.currentQty);
            return [
              pw.SizedBox(height: 10),
              pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(12),
                  decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                  child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('SUMMARY TOTAL:',
                            style:
                                pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        pw.Text('${total.toStringAsFixed(3)} MT',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                                color: logoRed,
                                fontSize: 14)),
                      ])),
              pw.SizedBox(height: 10),
              pw.Text('Items in this category: ${entries.length}',
                  style: const pw.TextStyle(fontSize: 10)),
            ];
          }
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateDailySummaryPdf({
    required DateTime date,
    required List<DailyMovementEntry> entries,
    String selectedMode = 'Summary',
    bool isOutward = false,
    String flowMode = 'Inward',
    DateTime? startDate,
    DateTime? endDate,
    String location = 'ALL',
    bool activeOnly = true,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    // Determine if this is a single-day or range report
    final DateTime effectiveStart = startDate ?? date;
    final DateTime effectiveEnd = endDate ?? date;
    final bool isSameDay = effectiveStart.year == effectiveEnd.year &&
        effectiveStart.month == effectiveEnd.month &&
        effectiveStart.day == effectiveEnd.day;

    final String normalizedFlow = flowMode.toLowerCase().trim();
    final bool isInwardOnly = normalizedFlow == 'inward' && !isOutward;
    final bool isOutwardOnly = normalizedFlow == 'outward' || isOutward;
    final bool isNetQty = normalizedFlow == 'net qty';

    final String headerTitle = isInwardOnly
        ? (selectedMode == 'Detailed'
            ? "DAILY INWARD STOCK MOVEMENT (DETAILED)"
            : "DAILY INWARD STOCK MOVEMENT")
        : (isOutwardOnly
            ? (selectedMode == 'Detailed'
                ? "DAILY OUTWARD STOCK MOVEMENT (DETAILED)"
                : "DAILY OUTWARD STOCK MOVEMENT")
            : (isNetQty
                ? (selectedMode == 'Detailed'
                    ? "NET QUANTITY REPORT (DETAILED)"
                    : "NET QUANTITY REPORT (MT)")
                : (selectedMode == 'Detailed'
                    ? "DAILY STOCK MOVEMENT SUMMARY (DETAILED)"
                    : "DAILY STOCK MOVEMENT SUMMARY")));

    final String locationLabel = location == 'ALL'
        ? 'All Locations'
        : (location.toUpperCase() == 'YARD' ? 'Yard' : location);
    final String dateSubtitle = isSameDay
        ? 'Date: ${df.format(effectiveStart)} | Location: $locationLabel'
        : 'Period: ${df.format(effectiveStart)} - ${df.format(effectiveEnd)} | Location: $locationLabel';

    pw.Widget buildDetailedCell(
      String text, {
      bool isHeader = false,
      pw.TextAlign align = pw.TextAlign.center,
      bool isBold = false,
      PdfColor? color,
      double fontSize = 8.5,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: fontSize,
            color: color ??
                (isHeader ? PdfColors.white : PdfColor.fromHex('#1E293B')),
            fontWeight: (isHeader || isBold)
                ? pw.FontWeight.bold
                : pw.FontWeight.normal,
          ),
        ),
      );
    }

    pw.Widget buildSummaryCell(
      String text, {
      bool isHeader = false,
      pw.TextAlign align = pw.TextAlign.center,
      bool isBold = false,
      PdfColor? color,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.all(5),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: 9,
            color: color ?? (isHeader ? PdfColors.white : PdfColors.black),
            fontWeight: (isHeader || isBold)
                ? pw.FontWeight.bold
                : pw.FontWeight.normal,
          ),
        ),
      );
    }

    double extractUnitWeight(String sizeLabel) {
      if (sizeLabel.isEmpty) return 0.0;
      try {
        final RegExp regex = RegExp(r'\(([^)]+)\)');
        final match = regex.firstMatch(sizeLabel);
        if (match != null) {
          final String val = match.group(1)!.replaceAll(RegExp(r'[^0-9.]'), '');
          if (sizeLabel.contains("1.2")) return 4.0;
          if (sizeLabel.contains("1.6")) return 4.0;
          if (sizeLabel.contains("2.0")) return 5.0;
          return double.tryParse(val) ?? 0.0;
        }
      } catch (_) {}
      return 0.0;
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) =>
            _buildProfessionalHeader(headerTitle, dateSubtitle, logo),
        build: (context) {
          List<pw.Widget> content = [];
          content.add(pw.SizedBox(height: 10));

          if (selectedMode == 'Summary') {
            // Group by Category uniquely
            Map<String, Map<String, double>> summaryMap = {};
            for (var e in entries) {
              final String rawCat = e.itemName.isNotEmpty
                  ? e.itemName
                  : (e.category.isNotEmpty ? e.category : 'Other');
              final String categoryGroup =
                  DataRepository.canonicalizeCategory(rawCat);
              summaryMap.putIfAbsent(
                  categoryGroup,
                  () => {
                        'open': 0.0,
                        'in': 0.0,
                        'out': 0.0,
                        'closing': 0.0,
                      });
              summaryMap[categoryGroup]!['open'] =
                  (summaryMap[categoryGroup]!['open'] ?? 0.0) + e.openingQty;
              summaryMap[categoryGroup]!['in'] =
                  (summaryMap[categoryGroup]!['in'] ?? 0.0) + e.inQty;
              summaryMap[categoryGroup]!['out'] =
                  (summaryMap[categoryGroup]!['out'] ?? 0.0) + e.outQty;
              summaryMap[categoryGroup]!['closing'] =
                  (summaryMap[categoryGroup]!['closing'] ?? 0.0) + e.closingQty;
            }
            final summaryCategories = summaryMap.entries.where((entry) {
              if (isInwardOnly) return (entry.value['in'] ?? 0.0) > 0.0001;
              if (isOutwardOnly) return (entry.value['out'] ?? 0.0) > 0.0001;
              return true;
            }).toList()
              ..sort((a, b) => SortingUtils.compareCategories(a.key, b.key));

            final double grandIn = summaryCategories.fold(
                0.0, (sum, entry) => sum + (entry.value['in'] ?? 0.0));
            final double grandOut = summaryCategories.fold(
                0.0, (sum, entry) => sum + (entry.value['out'] ?? 0.0));
            final double grandNet = grandIn - grandOut;

            content.add(
              pw.Center(
                child: pw.Table(
                  tableWidth: pw.TableWidth.max,
                  border:
                      pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                  columnWidths: const {
                    0: pw.FixedColumnWidth(25), // #
                    1: pw.FlexColumnWidth(3), // Category / Material
                    2: pw.FlexColumnWidth(2), // Inward (MT)
                    3: pw.FlexColumnWidth(2), // Outward (MT)
                    4: pw.FlexColumnWidth(2), // Net Qty (MT)
                  },
                  children: [
                    pw.TableRow(
                      decoration:
                          const pw.BoxDecoration(color: PdfColors.red800),
                      children: [
                        buildSummaryCell('#',
                            isHeader: true, align: pw.TextAlign.center),
                        buildSummaryCell('Category / Material',
                            isHeader: true, align: pw.TextAlign.left),
                        buildSummaryCell('Inward (MT)',
                            isHeader: true, align: pw.TextAlign.right),
                        buildSummaryCell('Outward (MT)',
                            isHeader: true, align: pw.TextAlign.right),
                        buildSummaryCell('Net Qty (MT)',
                            isHeader: true, align: pw.TextAlign.right),
                      ],
                    ),
                    ...summaryCategories.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      final rowBg =
                          idx % 2 == 1 ? PdfColors.grey50 : PdfColors.white;
                      final inVal = (item.value['in'] ?? 0.0).abs();
                      final outVal = (item.value['out'] ?? 0.0).abs();
                      final netVal = inVal - outVal;
                      final bool hasIn = (inVal * 1000).round() > 0;
                      final bool hasOut = (outVal * 1000).round() > 0;
                      final bool hasActivity = hasIn || hasOut;

                      return pw.TableRow(
                        decoration: pw.BoxDecoration(color: rowBg),
                        children: [
                          buildSummaryCell('${idx + 1}',
                              align: pw.TextAlign.center),
                          buildSummaryCell(item.key.toUpperCase(),
                              align: pw.TextAlign.left),
                          buildSummaryCell(_fmtUnsignedCell(inVal),
                              align: pw.TextAlign.right,
                              isBold: hasIn,
                              color: hasIn ? inwardGreen : mutedSlate),
                          buildSummaryCell(_fmtUnsignedCell(outVal),
                              align: pw.TextAlign.right,
                              isBold: hasOut,
                              color: hasOut ? outwardRed : mutedSlate),
                          buildSummaryCell(
                              hasActivity
                                  ? _fmtNetCell(netVal, dashOnZero: false)
                                  : '-',
                              align: pw.TextAlign.right,
                              isBold: hasActivity,
                              color: hasActivity
                                  ? _netPdfColor(netVal)
                                  : mutedSlate),
                        ],
                      );
                    }),
                    // Prominent TOTAL Summary Row at Table Bottom
                    pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#F1F5F9'),
                      ),
                      children: [
                        buildSummaryCell('',
                            align: pw.TextAlign.center, isBold: true),
                        buildSummaryCell('TOTAL',
                            align: pw.TextAlign.left, isBold: true),
                        buildSummaryCell(
                            _fmtUnsignedCell(grandIn, includeUnit: true),
                            align: pw.TextAlign.right,
                            isBold: true,
                            color: (grandIn.abs() * 1000).round() > 0
                                ? inwardGreen
                                : mutedSlate),
                        buildSummaryCell(
                            _fmtUnsignedCell(grandOut, includeUnit: true),
                            align: pw.TextAlign.right,
                            isBold: true,
                            color: (grandOut.abs() * 1000).round() > 0
                                ? outwardRed
                                : mutedSlate),
                        buildSummaryCell(
                            _fmtNetCell(grandNet,
                                includeUnit: true, dashOnZero: false),
                            align: pw.TextAlign.right,
                            isBold: true,
                            color: _netPdfColor(grandNet)),
                      ],
                    ),
                  ],
                ),
              ),
            );
          } else {
            // Detailed Mode
            // Group by category
            Map<String, List<DailyMovementEntry>> detailedMap = {};
            for (var e in entries) {
              final String rawCat = e.itemName.isNotEmpty
                  ? e.itemName
                  : (e.category.isNotEmpty ? e.category : 'Other');
              final String categoryGroup =
                  DataRepository.canonicalizeCategory(rawCat);
              detailedMap.putIfAbsent(categoryGroup, () => []);
              detailedMap[categoryGroup]!.add(e);
            }
            final sortedCategories = detailedMap.keys.toList()
              ..sort(SortingUtils.compareCategories);

            for (var cat in sortedCategories) {
              final catEntries = detailedMap[cat]!;
              catEntries
                  .sort((a, b) => SortingUtils.compareSizes(a.size, b.size));

              // Filter sizes based on flowMode & activeOnly:
              final List<DailyMovementEntry> displayEntries;
              if (isInwardOnly) {
                displayEntries =
                    catEntries.where((e) => e.inQty.abs() > 0.0001).toList();
                if (displayEntries.isEmpty) continue;
              } else if (isOutwardOnly) {
                displayEntries =
                    catEntries.where((e) => e.outQty.abs() > 0.0001).toList();
                if (displayEntries.isEmpty) continue;
              } else {
                displayEntries = activeOnly
                    ? catEntries
                        .where((e) =>
                            e.inQty.abs() > 0.0001 || e.outQty.abs() > 0.0001)
                        .toList()
                    : catEntries;
              }

              // Compute Category Totals across displayed entries in category
              double catIn = 0;
              double catOut = 0;
              for (var e in displayEntries) {
                catIn += e.inQty.abs();
                catOut += e.outQty.abs();
              }
              final double catNet = catIn - catOut;

              // If activeOnly and entire category had zero movements today:
              if (activeOnly && displayEntries.isEmpty) {
                content.add(
                  pw.Center(
                    child: pw.SizedBox(
                      width: 500,
                      child: pw.Container(
                        margin: const pw.EdgeInsets.only(bottom: 6),
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 5, horizontal: 10),
                        decoration: pw.BoxDecoration(
                          color: PdfColor.fromHex('#F8FAFC'),
                          borderRadius:
                              const pw.BorderRadius.all(pw.Radius.circular(4)),
                          border: pw.Border.all(
                              color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
                        ),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              '${cat.toUpperCase()} - No Transactions Today',
                              style: pw.TextStyle(
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColor.fromHex('#475569'),
                              ),
                            ),
                            pw.Text(
                              'Net: 0.000 MT',
                              style: pw.TextStyle(
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColor.fromHex('#94A3B8'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
                continue;
              }

              // Category Header Banner
              content.add(
                pw.Center(
                  child: pw.SizedBox(
                    width: 500,
                    child: pw.Container(
                      width: double.infinity,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 8),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#F1F5F9'),
                        borderRadius: const pw.BorderRadius.vertical(
                          top: pw.Radius.circular(4),
                        ),
                        border: pw.Border.all(
                            color: PdfColor.fromHex('#CBD5E1'), width: 0.5),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            cat.toUpperCase(),
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 9.5,
                              color: PdfColor.fromHex('#D32F2F'),
                            ),
                          ),
                          pw.Text(
                            'Net: ${formatDisplayMT(catNet)}',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 9,
                              color: _netPdfColor(catNet),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              List<pw.TableRow> tableRows = [];

              // 5-Column Sub-header Row:
              // [ # | SIZE & SECTION | INWARD (MT) | OUTWARD (MT) | NET QTY (MT) ]
              tableRows.add(
                pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: logoRed,
                  ),
                  children: [
                    buildDetailedCell('#',
                        isHeader: true, align: pw.TextAlign.center),
                    buildDetailedCell('SIZE & SECTION',
                        isHeader: true, align: pw.TextAlign.left),
                    buildDetailedCell('INWARD (MT)',
                        isHeader: true, align: pw.TextAlign.right),
                    buildDetailedCell('OUTWARD (MT)',
                        isHeader: true, align: pw.TextAlign.right),
                    buildDetailedCell('NET QTY (MT)',
                        isHeader: true, align: pw.TextAlign.right),
                  ],
                ),
              );

              for (var i = 0; i < displayEntries.length; i++) {
                final e = displayEntries[i];
                double weight = lookupSizeWeight(e.size);
                if (weight == 0) {
                  weight = extractUnitWeight(e.size);
                }
                final String sizeDesc = formatSizeLabel(e.size, cat, weight);
                final rowBg =
                    i % 2 == 1 ? PdfColor.fromHex('#F8FAFC') : PdfColors.white;

                final double netVal = e.inQty.abs() - e.outQty.abs();
                final bool hasRowIn = (e.inQty.abs() * 1000).round() > 0;
                final bool hasRowOut = (e.outQty.abs() * 1000).round() > 0;
                final bool hasRowActivity = hasRowIn || hasRowOut;

                tableRows.add(
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: rowBg),
                    children: [
                      // 1. # (width: 25, center)
                      buildDetailedCell(
                        '${i + 1}',
                        align: pw.TextAlign.center,
                        color: mutedSlate,
                      ),
                      // 2. SIZE & SECTION (flex: 4, left, bold dark slate)
                      buildDetailedCell(
                        sizeDesc,
                        align: pw.TextAlign.left,
                        isBold: true,
                        color: PdfColor.fromHex('#1E293B'),
                      ),
                      // 3. INWARD (MT) (flex: 2, right, #16A34A green, unsigned)
                      buildDetailedCell(
                        _fmtUnsignedCell(e.inQty),
                        align: pw.TextAlign.right,
                        isBold: hasRowIn,
                        color: hasRowIn ? inwardGreen : mutedSlate,
                      ),
                      // 4. OUTWARD (MT) (flex: 2, right, #DC2626 red, unsigned)
                      buildDetailedCell(
                        _fmtUnsignedCell(e.outQty),
                        align: pw.TextAlign.right,
                        isBold: hasRowOut,
                        color: hasRowOut ? outwardRed : mutedSlate,
                      ),
                      // 5. NET QTY (MT) (flex: 2, right, - when < 0 in #DC2626, unsigned when >= 0 in #16A34A)
                      buildDetailedCell(
                        hasRowActivity
                            ? _fmtNetCell(netVal, dashOnZero: false)
                            : '-',
                        align: pw.TextAlign.right,
                        isBold: hasRowActivity,
                        color:
                            hasRowActivity ? _netPdfColor(netVal) : mutedSlate,
                      ),
                    ],
                  ),
                );
              }

              final bool hasCatIn = (catIn.abs() * 1000).round() > 0;
              final bool hasCatOut = (catOut.abs() * 1000).round() > 0;
              final bool hasCatActivity = hasCatIn || hasCatOut;

              // Dedicated CATEGORY TOTAL row
              tableRows.add(
                pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('#F1F5F9'),
                  ),
                  children: [
                    buildDetailedCell('', align: pw.TextAlign.center),
                    buildDetailedCell(
                      'CATEGORY TOTAL',
                      align: pw.TextAlign.left,
                      isBold: true,
                      color: PdfColor.fromHex('#0F172A'),
                    ),
                    buildDetailedCell(
                      _fmtUnsignedCell(catIn),
                      align: pw.TextAlign.right,
                      isBold: true,
                      color: hasCatIn ? inwardGreen : mutedSlate,
                    ),
                    buildDetailedCell(
                      _fmtUnsignedCell(catOut),
                      align: pw.TextAlign.right,
                      isBold: true,
                      color: hasCatOut ? outwardRed : mutedSlate,
                    ),
                    buildDetailedCell(
                      hasCatActivity
                          ? _fmtNetCell(catNet, dashOnZero: false)
                          : '-',
                      align: pw.TextAlign.right,
                      isBold: true,
                      color: hasCatActivity ? _netPdfColor(catNet) : mutedSlate,
                    ),
                  ],
                ),
              );

              content.add(
                pw.Center(
                  child: pw.SizedBox(
                    width: 500,
                    child: pw.Table(
                      border: pw.TableBorder.all(
                        color: PdfColor.fromHex('#CBD5E1'),
                        width: 0.5,
                      ),
                      columnWidths: const {
                        0: pw.FixedColumnWidth(25), // #
                        1: pw.FlexColumnWidth(4), // SIZE & SECTION
                        2: pw.FlexColumnWidth(2), // INWARD (MT)
                        3: pw.FlexColumnWidth(2), // OUTWARD (MT)
                        4: pw.FlexColumnWidth(2), // NET QTY (MT)
                      },
                      children: tableRows,
                    ),
                  ),
                ),
              );
              content.add(pw.SizedBox(height: 12));
            }

            // Overall Total Row for Detailed Mode
            final filteredOverallEntries = isInwardOnly
                ? entries.where((e) => e.inQty.abs() > 0.0001)
                : (isOutwardOnly
                    ? entries.where((e) => e.outQty.abs() > 0.0001)
                    : entries);
            double overallIn = 0;
            double overallOut = 0;
            for (var e in filteredOverallEntries) {
              overallIn += e.inQty.abs();
              overallOut += e.outQty.abs();
            }
            final double overallNet = overallIn - overallOut;
            final bool hasOverallIn = (overallIn.abs() * 1000).round() > 0;
            final bool hasOverallOut = (overallOut.abs() * 1000).round() > 0;

            content.add(
              pw.Center(
                child: pw.SizedBox(
                  width: 500,
                  child: pw.Container(
                    margin: const pw.EdgeInsets.only(top: 6, bottom: 8),
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#F1F5F9'),
                      borderRadius:
                          const pw.BorderRadius.all(pw.Radius.circular(6)),
                      border: pw.Border.all(
                        color: PdfColor.fromHex('#CBD5E1'),
                        width: 1.0,
                      ),
                    ),
                    child: pw.Row(
                      children: [
                        pw.SizedBox(width: 25),
                        pw.Expanded(
                          flex: 4,
                          child: pw.Text(
                            'OVERALL TOTAL MOVEMENT',
                            style: pw.TextStyle(
                              color: PdfColor.fromHex('#0F172A'),
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 9.5,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          flex: 2,
                          child: pw.Text(
                            _fmtUnsignedCell(overallIn, includeUnit: true),
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              color: hasOverallIn ? inwardGreen : mutedSlate,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 9,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          flex: 2,
                          child: pw.Text(
                            _fmtUnsignedCell(overallOut, includeUnit: true),
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              color: hasOverallOut ? outwardRed : mutedSlate,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 9,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          flex: 2,
                          child: pw.Text(
                            _fmtNetCell(overallNet,
                                includeUnit: true, dashOnZero: false),
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              color: _netPdfColor(overallNet),
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 9.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateConsolidatedStockPdf({
    required List<ConsolidatedStockEntry> entries,
    required String location,
    required String dateRange,
    String? reportTitle,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();

    // Summary Stats
    final double totalInv = entries.fold(0, (sum, e) => sum + e.totalQty);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            reportTitle ?? 'STOCK OVERVIEW REPORT',
            'Location: $location | Date: $dateRange',
            logo),
        build: (context) => [
          pw.Center(
              child: pw.Column(children: [
            pw.Text('TOTAL INVENTORY',
                style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text('${totalInv.toStringAsFixed(3)} MT',
                style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: totalInv < 0 ? PdfColors.red700 : logoRed)),
          ])),
          pw.SizedBox(height: 15),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headerDecoration: pw.BoxDecoration(color: logoRed),
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding:
                const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(1.2),
              2: const pw.FlexColumnWidth(1.2),
              3: const pw.FlexColumnWidth(1.2),
            },
            headers: ['ITEM NAME', 'YARD (MT)', 'FACTORY (MT)', 'TOTAL (MT)'],
            data: entries
                .map((e) => [
                      e.item.toUpperCase(),
                      pw.Text(e.yardQty.toStringAsFixed(3),
                          style: pw.TextStyle(
                              color: e.yardQty < 0
                                  ? PdfColors.red700
                                  : PdfColors.black)),
                      pw.Text(e.factoryQty.toStringAsFixed(3),
                          style: pw.TextStyle(
                              color: e.factoryQty < 0
                                  ? PdfColors.red700
                                  : PdfColors.black)),
                      pw.Text(e.totalQty.toStringAsFixed(3),
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              color:
                                  e.totalQty < 0 ? PdfColors.red700 : logoRed)),
                    ])
                .toList(),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
        ],
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateLowStockPdf({
    required List<Map<String, dynamic>> lowStockItemsList,
    String location = 'ALL',
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    // 1. Group items by canonical category
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var item in lowStockItemsList) {
      final rawCat = (item['category_name'] ??
              item['category'] ??
              item['item_name'] ??
              item['itemName'] ??
              'General')
          .toString()
          .trim();
      final cat = DataRepository.canonicalizeCategory(rawCat);
      grouped.putIfAbsent(cat, () => []);
      grouped[cat]!.add(item);
    }
    final categories = grouped.keys.toList()..sort(ItemOrderUtil.compare);

    double grandTotal = 0.0;
    for (var item in lowStockItemsList) {
      final qty = double.tryParse((item['net_stock_mt'] ??
                  item['low_stock_qty'] ??
                  item['qty'] ??
                  item['currentStockMT'] ??
                  0)
              .toString()) ??
          0.0;
      grandTotal += qty;
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
          'LOW STOCK REPORT',
          'Period: As of ${df.format(now)} | Location: $location | Generated: ${df.format(now)}',
          logo,
        ),
        build: (context) {
          final List<pw.Widget> content = [];

          content.add(pw.Center(
            child: pw.Column(children: [
              pw.Text('TOTAL LOW STOCK QUANTITY',
                  style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey700)),
              pw.SizedBox(height: 2),
              pw.Text('${grandTotal.toStringAsFixed(3)} MT',
                  style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: grandTotal < 0 ? PdfColors.red700 : logoRed)),
            ]),
          ));
          content.add(pw.SizedBox(height: 16));

          for (final cat in categories) {
            final items = grouped[cat]!;

            // Sort: Out of stock (0.000) & Deficit (<0) first, then lowest positive stock, then size
            items.sort((a, b) {
              final double qtyA = double.tryParse((a['net_stock_mt'] ??
                          a['low_stock_qty'] ??
                          a['qty'] ??
                          a['currentStockMT'] ??
                          0)
                      .toString()) ??
                  0.0;
              final double qtyB = double.tryParse((b['net_stock_mt'] ??
                          b['low_stock_qty'] ??
                          b['qty'] ??
                          b['currentStockMT'] ??
                          0)
                      .toString()) ??
                  0.0;

              final bool aCritical = qtyA <= 0.0001;
              final bool bCritical = qtyB <= 0.0001;
              if (aCritical && !bCritical) return -1;
              if (!aCritical && bCritical) return 1;

              final qtyComp = qtyA.compareTo(qtyB);
              if (qtyComp != 0) return qtyComp;

              final sizeA =
                  (a['size_label'] ?? a['size_description'] ?? a['size'] ?? '')
                      .toString();
              final sizeB =
                  (b['size_label'] ?? b['size_description'] ?? b['size'] ?? '')
                      .toString();
              return SortingUtils.compareSizes(sizeA, sizeB);
            });

            double catTotal = 0.0;
            int rowIdx = 1;
            final List<pw.TableRow> rows = [];

            // Table Header: [ # | Size Description | Current Stock (MT) | Status ]
            rows.add(
              pw.TableRow(
                decoration: pw.BoxDecoration(color: logoRed),
                children: [
                  pw.Container(
                    alignment: pw.Alignment.center,
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 4, horizontal: 4),
                    child: pw.Text('#',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8)),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.centerLeft,
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 4, horizontal: 6),
                    child: pw.Text('Size Description',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8)),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.centerRight,
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 4, horizontal: 6),
                    child: pw.Text('Current Stock (MT)',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8)),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.center,
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 4, horizontal: 4),
                    child: pw.Text('Status',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8)),
                  ),
                ],
              ),
            );

            for (final item in items) {
              final double qty = double.tryParse((item['net_stock_mt'] ??
                          item['low_stock_qty'] ??
                          item['qty'] ??
                          item['currentStockMT'] ??
                          0)
                      .toString()) ??
                  0.0;
              catTotal += qty;

              final bool isDeficit = qty < -0.0001;
              final bool isZero = !isDeficit && qty.abs() <= 0.0001;
              final String status = isDeficit
                  ? 'DEFICIT'
                  : (isZero ? 'OUT OF STOCK' : 'LOW STOCK');
              final PdfColor statusColor = (isDeficit || isZero)
                  ? PdfColor.fromHex('#DC2626')
                  : PdfColor.fromHex('#D97706');

              final rawSize = (item['size_label'] ??
                      item['size_description'] ??
                      item['size'] ??
                      '')
                  .toString();
              final itemName =
                  (item['item_name'] ?? item['itemName'] ?? cat).toString();
              double weight =
                  double.tryParse(item['weight']?.toString() ?? '0') ?? 0.0;
              if (weight == 0) weight = lookupSizeWeight(rawSize);
              if (weight == 0) weight = _extractUnitWeight(rawSize);
              final formattedSize = _pSizeLabel(itemName, rawSize, weight);

              final isEven = (rowIdx % 2 == 0);
              rows.add(
                pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: isEven ? PdfColors.grey100 : PdfColors.white,
                  ),
                  children: [
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 3, horizontal: 4),
                      child: pw.Text('$rowIdx',
                          style: const pw.TextStyle(
                              fontSize: 8, color: PdfColors.grey700)),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.centerLeft,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 3, horizontal: 6),
                      child: pw.Text('$itemName - $formattedSize',
                          style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.black)),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.centerRight,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 3, horizontal: 6),
                      child: pw.Text(qty.toStringAsFixed(3),
                          style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: (isDeficit || isZero)
                                  ? PdfColor.fromHex('#DC2626')
                                  : PdfColors.black)),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 3, horizontal: 4),
                      child: pw.Text(status,
                          style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: statusColor)),
                    ),
                  ],
                ),
              );
              rowIdx++;
            }

            content.add(
              pw.Inseparable(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 6),
                      decoration: pw.BoxDecoration(color: PdfColors.grey200),
                      child: pw.Text(
                        cat.toUpperCase(),
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#C61A22'),
                          fontSize: 10,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Table(
                      border: pw.TableBorder.all(
                          color: PdfColors.grey300, width: 0.5),
                      columnWidths: {
                        0: const pw.FixedColumnWidth(28),
                        1: const pw.FlexColumnWidth(4),
                        2: const pw.FlexColumnWidth(2),
                        3: const pw.FlexColumnWidth(2),
                      },
                      children: rows,
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 3, horizontal: 6),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey100,
                        border:
                            pw.Border.all(color: PdfColors.grey300, width: 0.5),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('TOTAL $cat',
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold, fontSize: 8)),
                          pw.Text('${catTotal.toStringAsFixed(3)} MT',
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold, fontSize: 8)),
                        ],
                      ),
                    ),
                    pw.SizedBox(height: 12),
                  ],
                ),
              ),
            );
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildProfessionalHeader(String title, String subtitle,
      [pw.ImageProvider? logo]) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('MSM One',
                    style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: logoRed)),
                pw.SizedBox(height: 2),
                pw.Container(
                  margin: (title
                              .toUpperCase()
                              .contains('DETAILED STOCK MOVEMENT REPORT') ||
                          title.toUpperCase().contains('DETAILED STOCK REPORT'))
                      ? const pw.EdgeInsets.only(bottom: 2)
                      : pw.EdgeInsets.zero,
                  child: pw.Text(title,
                      style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black)),
                ),
                pw.Text(subtitle,
                    style: pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.grey700,
                        fontWeight: pw.FontWeight.normal)),
              ],
            ),
            pw.Container(
              width: 30,
              height: 30,
              decoration: pw.BoxDecoration(
                color: logoRed,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Center(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text('MSM',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8)),
                    pw.Text('One',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 6)),
                  ],
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Divider(color: PdfColors.grey300, thickness: 0.5),
        pw.SizedBox(height: 4),
      ],
    );
  }

  static pw.Widget _buildSalesHeader(String title, String date, String refNo,
      [pw.ImageProvider? logo]) {
    final now = DateTime.now();
    final time = DateFormat('HH:mm').format(now);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        // Brand logo top left
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.start,
          children: [
            if (logo != null)
              pw.Container(
                height: 55,
                child: pw.AspectRatio(
                  aspectRatio: 4.88,
                  child: pw.Image(logo, fit: pw.BoxFit.contain),
                ),
              )
            else
              pw.Container(
                height: 55,
                width: 100,
                child: pw.Center(
                  child: pw.Text('METAROLL',
                      style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: logoRed)),
                ),
              ),
          ],
        ),
        pw.SizedBox(height: 12),
        // Center title & Right metadata
        pw.Stack(
          alignment: pw.Alignment.center,
          children: [
            pw.Align(
              alignment: pw.Alignment.center,
              child: pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  decoration: pw.TextDecoration.underline,
                ),
              ),
            ),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Date : $date | $time',
                      style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 2),
                  pw.Text(refNo,
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 15),
      ],
    );
  }

  static pw.Widget _buildProfessionalFooter(pw.Context context, DateTime now) {
    final df = DateFormat('dd MMM yyyy, hh:mm a');
    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey400, thickness: 0.5),
        pw.SizedBox(height: 6),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Generated by MSM One | ${df.format(now)}',
                    style: const pw.TextStyle(
                        fontSize: 7, color: PdfColors.grey600)),
                pw.SizedBox(height: 2),
                pw.Text(
                    'Prepared By: Relationship Manager | Measurement Units: Metric Tons (MT)',
                    style: const pw.TextStyle(
                        fontSize: 7, color: PdfColors.grey600)),
              ],
            ),
            pw.Text('From steel to structure',
                style:
                    const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
            pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
                style:
                    const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
          ],
        ),
      ],
    );
  }

  static Future<Uint8List> generateLowStockReport({
    required List<ItemVariant> items,
    bool isDetailed = true,
    String? reportTitle,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    // Grouping
    Map<String, List<ItemVariant>> grouped = {};
    for (var item in items) {
      grouped.putIfAbsent(item.category, () => []);
      grouped[item.category]!.add(item);
    }
    final categories = grouped.keys.toList()
      ..sort(SortingUtils.compareCategories);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            isDetailed
                ? 'LOW STOCK DETAILED REPORT'
                : 'LOW STOCK SUMMARY REPORT',
            'Generated on ${df.format(now)}',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          if (!isDetailed) {
            // Summary view: Just categories and totals
            List<List<String>> summaryData = [];
            for (var cat in categories) {
              final catItems = grouped[cat]!;
              double total =
                  catItems.fold(0, (sum, e) => sum + e.availableStockMT);
              summaryData.add([cat, total.toStringAsFixed(3)]);
            }

            content.add(
              pw.TableHelper.fromTextArray(
                border:
                    pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                headerDecoration: pw.BoxDecoration(color: logoRed),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 10),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1)
                },
                headers: ['Item', 'Stock (MT)'],
                data: summaryData,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight
                },
              ),
            );
          } else {
            // Detailed view: Category sections with item tables
            for (var cat in categories) {
              final catItems = grouped[cat]!;
              double total =
                  catItems.fold(0, (sum, e) => sum + e.availableStockMT);

              content.add(
                pw.Container(
                  width: double.infinity,
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                  decoration: const pw.BoxDecoration(color: PdfColors.red50),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(cat.toUpperCase(),
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 10,
                              color: PdfColors.red900)),
                      pw.Text('${total.toStringAsFixed(3)} MT',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 10,
                              color: PdfColors.red900)),
                    ],
                  ),
                ),
              );

              List<List<String>> tableData = catItems
                  .map((e) => [
                        '${e.itemName} - ${e.size}',
                        (e.availableStockMT).toStringAsFixed(3),
                      ])
                  .toList();

              content.add(
                pw.TableHelper.fromTextArray(
                  border:
                      pw.TableBorder.all(color: PdfColors.grey200, width: 0.5),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.red700),
                  headerStyle: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 9),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  columnWidths: {
                    0: const pw.FlexColumnWidth(3),
                    1: const pw.FlexColumnWidth(1)
                  },
                  headers: ['Item', 'Stock (MT)'],
                  data: tableData,
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight
                  },
                ),
              );
              content.add(pw.SizedBox(height: 10));
            }
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateLowStockEnhancedPdf({
    required List<Map<String, dynamic>> rows,
    required String type, // 'itemWise', 'sizeWise', 'combined'
    required String location,
    required String dateRange,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    String reportTitle = 'LOW STOCK REPORT';
    if (type == 'itemWise') reportTitle = 'LOW STOCK ITEM-WISE QTY REPORT';
    if (type == 'sizeWise') reportTitle = 'LOW STOCK SIZE-WISE QTY REPORT';
    if (type == 'combined') reportTitle = 'LOW STOCK COMBINED REPORT';

    // Calculate item-wise summary
    Map<String, double> itemSummary = {};
    for (var row in rows) {
      final cat = row['category'] as String;
      final qty = row['qty'] as double;
      itemSummary[cat] = (itemSummary[cat] ?? 0) + qty;
    }
    final sortedCats = itemSummary.keys.toList()
      ..sort(SortingUtils.compareCategories);
    final double totalLowStock =
        itemSummary.values.fold(0, (sum, v) => sum + v);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(reportTitle,
            'Location: $location | Generated: ${df.format(now)}', logo),
        build: (context) {
          List<pw.Widget> content = [];

          // Total Stats
          content.add(pw.Center(
              child: pw.Column(children: [
            pw.Text('TOTAL LOW STOCK QUANTITY',
                style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text('${totalLowStock.toStringAsFixed(3)} MT',
                style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: totalLowStock < 0 ? PdfColors.red700 : logoRed)),
          ])));
          content.add(pw.SizedBox(height: 20));

          // 1. Item-wise Section (for Item-wise and Combined)
          if (type == 'itemWise' || type == 'combined') {
            if (type == 'combined') {
              content.add(_buildSectionHeader('ITEM-WISE SUMMARY'));
              content.add(pw.SizedBox(height: 10));
            }

            List<List<String>> summaryTable = sortedCats
                .map((cat) => [
                      cat,
                      itemSummary[cat]!.toStringAsFixed(3),
                    ])
                .toList();

            content.add(
              pw.TableHelper.fromTextArray(
                border:
                    pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                headerDecoration: pw.BoxDecoration(color: logoRed),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 10),
                cellStyle: const pw.TextStyle(fontSize: 10),
                cellPadding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                headers: ['Item', 'Stock (MT)'],
                data: summaryTable,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight
                },
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1.2)
                },
              ),
            );
            content.add(pw.SizedBox(height: 20));
          }

          // 2. Size-wise Section (for Size-wise and Combined)
          if (type == 'sizeWise' || type == 'combined') {
            if (type == 'combined') {
              content.add(_buildSectionHeader('SIZE-WISE DETAILS'));
              content.add(pw.SizedBox(height: 10));
            }

            // Group rows by category for cleaner tables
            Map<String, List<Map<String, dynamic>>> groupedRows = {};
            for (var row in rows) {
              final cat = row['category'] as String;
              groupedRows.putIfAbsent(cat, () => []);
              groupedRows[cat]!.add(row);
            }

            for (var cat in sortedCats) {
              final catRows = groupedRows[cat]!;

              List<List<String>> sizeTable = catRows
                  .map((r) => [
                        '${r['item']} ${r['size']}',
                        (r['qty'] as double).toStringAsFixed(3),
                      ])
                  .toList();

              content.add(
                pw.Inseparable(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Center(
                        child: pw.SizedBox(
                          width:
                              240, // Matches the data grid envelope perfectly
                          child: pw.Container(
                            alignment: pw.Alignment.centerLeft,
                            decoration: pw.BoxDecoration(
                              color: PdfColor.fromHex(
                                  '#F5F5F5'), // Standard light grey background
                            ),
                            padding: const pw.EdgeInsets.symmetric(
                                vertical: 4, horizontal: 6),
                            child: pw.Text(
                              cat.toUpperCase(),
                              style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColor.fromHex(
                                    '#C61A22'), // Corporate brand red
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 5),
                      pw.Center(
                        child: pw.SizedBox(
                          width: 240,
                          child: pw.TableHelper.fromTextArray(
                            border: pw.TableBorder.all(
                                color: PdfColors.grey200, width: 0.5),
                            headerDecoration:
                                const pw.BoxDecoration(color: PdfColors.red700),
                            headerStyle: pw.TextStyle(
                                color: PdfColors.white,
                                fontWeight: pw.FontWeight.bold,
                                fontSize: 8),
                            cellStyle: const pw.TextStyle(fontSize: 8),
                            cellPadding: const pw.EdgeInsets.symmetric(
                                vertical: 2, horizontal: 4),
                            oddRowDecoration: const pw.BoxDecoration(
                                color: PdfColors.grey100),
                            rowDecoration:
                                const pw.BoxDecoration(color: PdfColors.white),
                            headers: ['Size Description', 'Low Stock Qty'],
                            data: sizeTable,
                            cellAlignments: {
                              0: pw.Alignment.centerLeft,
                              1: pw.Alignment.centerRight
                            },
                            columnWidths: {
                              0: const pw.FixedColumnWidth(
                                  175), // Size Description
                              1: const pw.FixedColumnWidth(
                                  65), // Low Stock Qty (MT)
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
              content.add(pw.SizedBox(height: 15));
            }
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildKpiCard(
      String title, String value, PdfColor valueColor) {
    return pw.Container(
      width: 125,
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey50,
        borderRadius: pw.BorderRadius.circular(4),
        border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 6.5,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey700)),
          pw.SizedBox(height: 2),
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: valueColor)),
        ],
      ),
    );
  }

  static pw.Widget _buildSectionHeader(String text) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border(left: pw.BorderSide(color: logoRed, width: 3)),
        color: PdfColors.grey50,
      ),
      child: pw.Text(text,
          style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 11, color: logoRed)),
    );
  }

  static Future<Uint8List> generateCombinedLowStockPdf({
    required List<ItemVariant> entries,
    required String location,
    bool isDetailed = true,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    double totalLowStock =
        entries.fold(0.0, (sum, e) => sum + e.currentStockMT);

    Map<String, List<ItemVariant>> grouped = {};
    for (var e in entries) {
      final String cat = DataRepository.canonicalizeCategory(e.category);
      grouped.putIfAbsent(cat, () => []);
      grouped[cat]!.add(e);
    }
    final categories = grouped.keys.toList()..sort(ItemOrderUtil.compare);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            isDetailed
                ? 'LOW STOCK DETAILED REPORT'
                : 'LOW STOCK SUMMARY REPORT',
            'Period: As of ${df.format(now)} | Location: $location | Generated: ${df.format(now)}',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          content.add(pw.Center(
              child: pw.Column(children: [
            pw.Text('TOTAL LOW STOCK QUANTITY',
                style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text('${totalLowStock.toStringAsFixed(3)} MT',
                style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: totalLowStock < 0 ? PdfColors.red700 : logoRed)),
          ])));
          content.add(pw.SizedBox(height: 16));

          if (isDetailed) {
            for (var cat in categories) {
              final items = grouped[cat]!;
              final uniqueItemsMap = <String, ItemVariant>{};
              for (var item in items) {
                final String uniqueKey = "${item.itemName}_${item.size}";
                if (!uniqueItemsMap.containsKey(uniqueKey)) {
                  uniqueItemsMap[uniqueKey] = item;
                } else {
                  final existing = uniqueItemsMap[uniqueKey]!;
                  uniqueItemsMap[uniqueKey] = ItemVariant(
                    itemName: existing.itemName,
                    category: existing.category,
                    size: existing.size,
                    currentStockMT:
                        existing.currentStockMT + item.currentStockMT,
                    minStock: existing.minStock,
                    location: existing.location == item.location
                        ? existing.location
                        : 'ALL',
                    yardTotal: existing.yardTotal + item.yardTotal,
                    factoryTotal: existing.factoryTotal + item.factoryTotal,
                  );
                }
              }
              final filteredItems = uniqueItemsMap.values.toList();
              if (filteredItems.isEmpty) continue;

              // Sort: Out of stock (0.000) & Deficit (<0) first, then lowest positive stock, then size
              filteredItems.sort((a, b) {
                final bool aCritical = a.currentStockMT <= 0.0001;
                final bool bCritical = b.currentStockMT <= 0.0001;
                if (aCritical && !bCritical) return -1;
                if (!aCritical && bCritical) return 1;

                final qtyComp = a.currentStockMT.compareTo(b.currentStockMT);
                if (qtyComp != 0) return qtyComp;

                return SortingUtils.compareSizes(a.size, b.size);
              });

              double catTotal =
                  filteredItems.fold(0.0, (sum, e) => sum + e.currentStockMT);

              int rowIdx = 1;
              final List<pw.TableRow> rows = [];

              // Table Header: [ # | Size Description | Current Stock (MT) | Status ]
              rows.add(
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: logoRed),
                  children: [
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 4),
                      child: pw.Text('#',
                          style: pw.TextStyle(
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 8)),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.centerLeft,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 6),
                      child: pw.Text('Size Description',
                          style: pw.TextStyle(
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 8)),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.centerRight,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 6),
                      child: pw.Text('Current Stock (MT)',
                          style: pw.TextStyle(
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 8)),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(
                          vertical: 4, horizontal: 4),
                      child: pw.Text('Status',
                          style: pw.TextStyle(
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 8)),
                    ),
                  ],
                ),
              );

              for (final e in filteredItems) {
                double unitWeight = lookupSizeWeight(e.size);
                if (unitWeight == 0) {
                  unitWeight = _extractUnitWeight(e.size);
                }
                final String formattedSize =
                    _pSizeLabel(e.itemName, e.size, unitWeight);

                final bool isDeficit = e.currentStockMT < -0.0001;
                final bool isZero =
                    !isDeficit && e.currentStockMT.abs() <= 0.0001;
                final String status = isDeficit
                    ? 'DEFICIT'
                    : (isZero ? 'OUT OF STOCK' : 'LOW STOCK');
                final PdfColor statusColor = (isDeficit || isZero)
                    ? PdfColor.fromHex('#DC2626')
                    : PdfColor.fromHex('#D97706');

                final isEven = (rowIdx % 2 == 0);
                rows.add(
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: isEven ? PdfColors.grey100 : PdfColors.white,
                    ),
                    children: [
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 3, horizontal: 4),
                        child: pw.Text('$rowIdx',
                            style: const pw.TextStyle(
                                fontSize: 8, color: PdfColors.grey700)),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.centerLeft,
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 3, horizontal: 6),
                        child: pw.Text('${e.itemName} - $formattedSize',
                            style: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.black)),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.centerRight,
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 3, horizontal: 6),
                        child: pw.Text(e.currentStockMT.toStringAsFixed(3),
                            style: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: (isDeficit || isZero)
                                    ? PdfColor.fromHex('#DC2626')
                                    : PdfColors.black)),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 3, horizontal: 4),
                        child: pw.Text(status,
                            style: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: statusColor)),
                      ),
                    ],
                  ),
                );
                rowIdx++;
              }

              content.add(
                pw.Inseparable(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 4, horizontal: 6),
                        decoration: pw.BoxDecoration(color: PdfColors.grey200),
                        child: pw.Text(
                          cat.toUpperCase(),
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#C61A22'),
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Table(
                        border: pw.TableBorder.all(
                            color: PdfColors.grey300, width: 0.5),
                        columnWidths: {
                          0: const pw.FixedColumnWidth(28),
                          1: const pw.FlexColumnWidth(4),
                          2: const pw.FlexColumnWidth(2),
                          3: const pw.FlexColumnWidth(2),
                        },
                        children: rows,
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            vertical: 3, horizontal: 6),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.grey100,
                          border: pw.Border.all(
                              color: PdfColors.grey300, width: 0.5),
                        ),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('TOTAL $cat',
                                style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                    fontSize: 8)),
                            pw.Text('${catTotal.toStringAsFixed(3)} MT',
                                style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                    fontSize: 8)),
                          ],
                        ),
                      ),
                      pw.SizedBox(height: 12),
                    ],
                  ),
                ),
              );
            }
          } else {
            // Summary Table
            List<List<String>> summaryData = categories.map((cat) {
              double total =
                  grouped[cat]!.fold(0.0, (sum, e) => sum + e.currentStockMT);
              return [cat, total.toStringAsFixed(3)];
            }).toList();

            content.add(
              pw.Center(
                child: pw.SizedBox(
                  width: 320,
                  child: pw.TableHelper.fromTextArray(
                    border: pw.TableBorder.all(
                        color: PdfColors.grey200, width: 0.5),
                    headerDecoration: pw.BoxDecoration(color: logoRed),
                    headerStyle: pw.TextStyle(
                        color: PdfColors.white,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 9),
                    cellStyle: const pw.TextStyle(fontSize: 9),
                    cellPadding: const pw.EdgeInsets.symmetric(
                        vertical: 4, horizontal: 8),
                    oddRowDecoration:
                        const pw.BoxDecoration(color: PdfColors.grey100),
                    rowDecoration:
                        const pw.BoxDecoration(color: PdfColors.white),
                    headers: ['Category', 'Total Low Stock (MT)'],
                    data: summaryData,
                    cellAlignments: {
                      0: pw.Alignment.centerLeft,
                      1: pw.Alignment.centerRight
                    },
                    columnWidths: {
                      0: const pw.FlexColumnWidth(3),
                      1: const pw.FlexColumnWidth(2),
                    },
                  ),
                ),
              ),
            );
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateCombinedDeadStockPdf({
    required List<DeadStockEntry> entries,
    required String location,
    bool isDetailed = true,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final now = DateTime.now();
    final df = DateFormat('dd MMM yyyy');

    double totalDeadStock = entries.fold(0.0, (sum, e) => sum + e.currentQty);

    Map<String, List<DeadStockEntry>> grouped = {};
    for (var e in entries) {
      final String cat = DataRepository.canonicalizeCategory(e.category);
      grouped.putIfAbsent(cat, () => []);
      grouped[cat]!.add(e);
    }
    final categories = grouped.keys.toList()
      ..sort(SortingUtils.compareCategories);

    final String periodStr = (startDate != null && endDate != null)
        ? 'Period: ${df.format(startDate)} to ${df.format(endDate)} | '
        : '';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            isDetailed
                ? 'NON-MOVING STOCK DETAILED REPORT'
                : 'NON-MOVING STOCK SUMMARY REPORT',
            '${periodStr}Location: $location | Generated: ${df.format(now)}',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          content.add(pw.Center(
              child: pw.Column(children: [
            pw.Text('TOTAL NON-MOVING STOCK QUANTITY',
                style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text('${totalDeadStock.toStringAsFixed(3)} MT',
                style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: totalDeadStock < 0 ? PdfColors.red700 : logoRed)),
          ])));
          content.add(pw.SizedBox(height: 20));

          if (isDetailed) {
            for (var cat in categories) {
              final items = grouped[cat]!;
              items.sort((a, b) {
                int cmp =
                    SortingUtils.compareCategories(a.itemName, b.itemName);
                if (cmp != 0) return cmp;
                return SortingUtils.compareSizes(a.size, b.size);
              });
              double catTotal = items.fold(0.0, (sum, e) => sum + e.currentQty);

              content.add(
                pw.Container(
                  width: double.infinity,
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  child: pw.Text(cat.toUpperCase(),
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 10,
                          color: PdfColors.red900)),
                ),
              );

              List<List<String>> tableData = items.map((e) {
                double unitWeight = lookupSizeWeight(e.size);
                if (unitWeight == 0) {
                  unitWeight = _extractUnitWeight(e.size);
                }
                final String formattedSize =
                    _pSizeLabel(e.itemName, e.size, unitWeight);
                return [
                  '${e.itemName} - $formattedSize',
                  e.currentQty.toStringAsFixed(3),
                ];
              }).toList();

              content.add(
                pw.TableHelper.fromTextArray(
                  border:
                      pw.TableBorder.all(color: PdfColors.grey200, width: 0.5),
                  headerDecoration: pw.BoxDecoration(color: logoRed),
                  headerStyle: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 8),
                  cellStyle: const pw.TextStyle(fontSize: 8),
                  cellPadding:
                      const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  oddRowDecoration:
                      const pw.BoxDecoration(color: PdfColors.grey50),
                  headers: ['Size Description', 'Non-Moving Qty'],
                  data: tableData,
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight
                  },
                  columnWidths: {
                    0: const pw.FlexColumnWidth(3.5),
                    1: const pw.FlexColumnWidth(1)
                  },
                ),
              );

              content.add(
                pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                  decoration: const pw.BoxDecoration(
                      color: PdfColor(0.89, 0.117, 0.14, 0.1)),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('TOTAL $cat',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 8)),
                      pw.Text('${catTotal.toStringAsFixed(3)} MT',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 8,
                              color:
                                  catTotal < 0 ? PdfColors.red700 : logoRed)),
                    ],
                  ),
                ),
              );
              content.add(pw.SizedBox(height: 15));
            }
          } else {
            // Summary Table
            List<List<String>> summaryData = categories.map((cat) {
              double total =
                  grouped[cat]!.fold(0.0, (sum, e) => sum + e.currentQty);
              return [cat, total.toStringAsFixed(3)];
            }).toList();

            content.add(
              pw.TableHelper.fromTextArray(
                border:
                    pw.TableBorder.all(color: PdfColors.grey200, width: 0.5),
                headerDecoration: pw.BoxDecoration(color: logoRed),
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellPadding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                oddRowDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey50),
                headers: ['Category', 'Total Qty (MT)'],
                data: summaryData,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight
                },
              ),
            );
          }

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateSalesDocumentPdf({
    required SalesDocumentModel model,
  }) async {
    final doc = _createDocument();
    final brandLogo = await _loadBrandLogo();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 0,
          marginRight: 0,
          marginTop: 32,
          marginBottom: 75,
        ),
        margin:
            const pw.EdgeInsets.only(left: 0, right: 0, top: 32, bottom: 75),
        header: (context) {
          if (context.pageNumber == 1) {
            return pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 32),
              child: _buildSalesHeader(
                  model.title.toUpperCase(), model.date, model.srNo, brandLogo),
            );
          } else {
            return pw.Padding(
              padding:
                  const pw.EdgeInsets.only(left: 32, right: 32, bottom: 20),
              child: brandLogo != null
                  ? pw.Container(
                      height: 55,
                      alignment: pw.Alignment.centerLeft,
                      child: pw.AspectRatio(
                        aspectRatio: 4.88,
                        child: pw.Image(brandLogo, fit: pw.BoxFit.contain),
                      ),
                    )
                  : pw.SizedBox(height: 55),
            );
          }
        },
        footer: (context) {
          return pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Center(
                child: pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
                  decoration: const pw.BoxDecoration(
                    color: PdfColor.fromInt(0xFFCCCCCC),
                  ),
                  child: pw.Text(
                    '***This is a system-generated ${model.title.toLowerCase()} and does not require a signature.***',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 8,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
              _buildInvoiceFooter(context, model),
            ],
          );
        },
        build: (context) {
          return [
            // Client Section
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 32),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('To,',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 10)),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    model.firmName.endsWith(',')
                        ? model.firmName
                        : '${model.firmName},',
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold, fontSize: 10),
                  ),
                  pw.Text('Address: ${model.address}',
                      style: const pw.TextStyle(fontSize: 10)),
                  if (model.email.isNotEmpty)
                    pw.Text('E: ${model.email}',
                        style: const pw.TextStyle(fontSize: 10)),
                  if (model.mobile.isNotEmpty)
                    pw.Text('M: ${model.mobile}',
                        style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ),
            pw.SizedBox(height: 15),

            // Subject
            if (model.subject.isNotEmpty) ...[
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 32),
                child: pw.RichText(
                  text: pw.TextSpan(
                    children: [
                      pw.TextSpan(
                        text: 'Sub: ',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                      ),
                      pw.TextSpan(
                        text: model.subject,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.normal, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 15),
            ],

            // Inquiry Reference Block
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 32),
                child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Sir/Ma\'am,',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 10)),
                      pw.SizedBox(height: 4),
                      pw.Text(
                          'With reference to the above subject, we sincerely thank you for your valued inquiry.',
                          style: const pw.TextStyle(fontSize: 10)),
                      pw.SizedBox(height: 8),
                      pw.Text('-   Our ${model.title} detailed below:',
                          style: const pw.TextStyle(fontSize: 10)),
                    ])),
            pw.SizedBox(height: 15),

            // Custom Integrated Items & Summary Table
            ..._buildCustomInvoiceTableRows(model),

            // Force Terms & Conditions onto a new page
            pw.NewPage(),

            _buildTermsAndConditionsGrid(model),
          ];
        },
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateProformaInvoiceReplicaPdf({
    required SalesDocumentModel model,
  }) async {
    final doc = _createDocument();
    final brandLogo = await _loadBrandLogo();
    final now = DateTime.now();
    final time = DateFormat('HH:mm').format(now);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 0,
          marginRight: 0,
          marginTop: 32,
          marginBottom: 75,
        ),
        margin:
            const pw.EdgeInsets.only(left: 0, right: 0, top: 32, bottom: 75),
        header: (context) {
          if (context.pageNumber == 1) {
            return pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 32),
              child: _buildReplicaHeader(model.title.toUpperCase(), model.date,
                  time, model.srNo, brandLogo),
            );
          } else {
            return pw.Padding(
              padding:
                  const pw.EdgeInsets.only(left: 32, right: 32, bottom: 20),
              child: brandLogo != null
                  ? pw.Container(
                      height: 55,
                      alignment: pw.Alignment.centerLeft,
                      child: pw.AspectRatio(
                        aspectRatio: 4.88,
                        child: pw.Image(brandLogo, fit: pw.BoxFit.contain),
                      ),
                    )
                  : pw.SizedBox(height: 55),
            );
          }
        },
        footer: (context) {
          return pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Center(
                child: pw.Container(
                  padding:
                      const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
                  decoration: const pw.BoxDecoration(
                    color: PdfColor.fromInt(0xFFCCCCCC),
                  ),
                  child: pw.Text(
                    '***This is a system-generated ${model.title.toLowerCase()} and does not require a signature.***',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 8,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
              _buildInvoiceFooter(context, model),
            ],
          );
        },
        build: (context) {
          return [
            // Recipient Section
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 32),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('To,',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 10)),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    model.firmName.endsWith(',')
                        ? model.firmName
                        : '${model.firmName},',
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold, fontSize: 10),
                  ),
                  pw.Text('Address: ${model.address}',
                      style: const pw.TextStyle(fontSize: 10)),
                  if (model.email.isNotEmpty)
                    pw.Text('E: ${model.email}',
                        style: const pw.TextStyle(fontSize: 10)),
                  if (model.mobile.isNotEmpty)
                    pw.Text('M: ${model.mobile}',
                        style: const pw.TextStyle(fontSize: 10)),
                  if (model.gstNo.isNotEmpty)
                    pw.Text('GSTIN: ${model.gstNo}',
                        style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ),
            pw.SizedBox(height: 15),

            // Subject
            if (model.subject.isNotEmpty) ...[
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 32),
                child: pw.RichText(
                  text: pw.TextSpan(
                    children: [
                      pw.TextSpan(
                        text: 'Sub: ',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                      ),
                      pw.TextSpan(
                        text: model.subject,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.normal, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 15),
            ],

            // Inquiry Reference Block
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 32),
                child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Sir/Ma\'am,',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 10)),
                      pw.SizedBox(height: 4),
                      pw.Text(
                          'With reference to the above subject, we sincerely thank you for your valued inquiry.',
                          style: const pw.TextStyle(fontSize: 10)),
                      pw.SizedBox(height: 8),
                      pw.Text('-   Our ${model.title} detailed below:',
                          style: const pw.TextStyle(fontSize: 10)),
                    ])),
            pw.SizedBox(height: 15),

            // Custom Integrated Items & Summary Table
            ..._buildCustomInvoiceTableRows(model),

            // Force Terms & Conditions onto a new page
            pw.NewPage(),

            _buildTermsAndConditionsGrid(model),
          ];
        },
      ),
    );

    return doc.save();
  }

  static List<pw.Widget> _buildCustomInvoiceTableRows(
      SalesDocumentModel model) {
    const headerRed =
        PdfColor.fromInt(0xFFDE2030); // Bright red from screenshot
    const rowGrey = PdfColor.fromInt(0xFFF2F2F2);
    const amountBg = PdfColor.fromInt(
        0xFFFFEBEE); // Light pink/red background for amount in words
    const borderColor = PdfColors.white;

    bool isQuotation = model.title.toLowerCase().contains('quotation');
    bool hasNos = model.items.any((item) => item.nos > 0);

    final columnWidths = isQuotation
        ? (hasNos
            ? {
                0: const pw.FlexColumnWidth(6),
                1: const pw.FlexColumnWidth(22),
                2: const pw.FlexColumnWidth(24),
                3: const pw.FlexColumnWidth(13),
                4: const pw.FlexColumnWidth(13),
                5: const pw.FlexColumnWidth(17),
              }
            : {
                0: const pw.FlexColumnWidth(6),
                1: const pw.FlexColumnWidth(30),
                2: const pw.FlexColumnWidth(20),
                3: const pw.FlexColumnWidth(15),
                4: const pw.FlexColumnWidth(20),
              })
        : {
            0: const pw.FlexColumnWidth(6),
            1: const pw.FlexColumnWidth(22),
            2: const pw.FlexColumnWidth(24),
            3: const pw.FlexColumnWidth(13),
            4: const pw.FlexColumnWidth(13),
            5: const pw.FlexColumnWidth(17),
          };

    pw.Widget cell(
      String text, {
      bool isHeader = false,
      bool isBold = false,
      pw.TextAlign align = pw.TextAlign.center,
      PdfColor? textColor,
    }) {
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        alignment: align == pw.TextAlign.left
            ? pw.Alignment.centerLeft
            : (align == pw.TextAlign.right
                ? pw.Alignment.centerRight
                : pw.Alignment.center),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            color: textColor ?? (isHeader ? PdfColors.white : PdfColors.black),
            fontWeight: (isHeader || isBold)
                ? pw.FontWeight.bold
                : pw.FontWeight.normal,
            fontSize: 9,
          ),
        ),
      );
    }

    double totalQty = 0;
    for (var item in model.items) {
      totalQty += item.qty;
    }

    List<pw.TableRow> tableRows = [];

    if (isQuotation) {
      if (hasNos) {
        tableRows.add(
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: headerRed),
            children: [
              cell('Sr.\nNo.', isHeader: true),
              cell('Description of\nGoods', isHeader: true),
              cell('Sizes', isHeader: true),
              cell('NOS', isHeader: true),
              cell('QTY', isHeader: true),
              cell('Net Rate', isHeader: true),
            ],
          ),
        );
      } else {
        tableRows.add(
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: headerRed),
            children: [
              cell('Sr.\nNo.', isHeader: true),
              cell('Description of\nGoods', isHeader: true),
              cell('Sizes', isHeader: true),
              cell('QTY', isHeader: true),
              cell('Net Rate', isHeader: true),
            ],
          ),
        );
      }
    } else {
      tableRows.add(
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: headerRed),
          children: [
            cell('Sr.\nNo.', isHeader: true),
            cell('Description of\nGoods', isHeader: true),
            cell('Sizes', isHeader: true),
            cell('QTY\n(MT)', isHeader: true),
            cell('Rate\n(MT)', isHeader: true),
            cell('Total', isHeader: true),
          ],
        ),
      );
    }

    for (int i = 0; i < model.items.length; i++) {
      final item = model.items[i];
      if (isQuotation) {
        if (hasNos) {
          tableRows.add(
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: rowGrey),
              children: [
                cell((i + 1).toString()),
                cell(item.description, align: pw.TextAlign.left),
                cell(_pSizeLabel(item.description, item.size, item.unitWeight)),
                cell(item.nos == 0 ? '-' : item.nos.toString()),
                cell(item.qty.toStringAsFixed(3)),
                cell(item.rate.toStringAsFixed(2), align: pw.TextAlign.right),
              ],
            ),
          );
        } else {
          tableRows.add(
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: rowGrey),
              children: [
                cell((i + 1).toString()),
                cell(item.description, align: pw.TextAlign.left),
                cell(_pSizeLabel(item.description, item.size, item.unitWeight)),
                cell(item.qty.toStringAsFixed(3)),
                cell(item.rate.toStringAsFixed(2), align: pw.TextAlign.right),
              ],
            ),
          );
        }
      } else {
        tableRows.add(
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: rowGrey),
            children: [
              cell((i + 1).toString()),
              cell(item.description, align: pw.TextAlign.left),
              cell(_pSizeLabel(item.description, item.size, item.unitWeight)),
              cell(item.qty.toStringAsFixed(3)),
              cell(item.rate.toStringAsFixed(2), align: pw.TextAlign.right),
              cell(item.total.toStringAsFixed(2), align: pw.TextAlign.right),
            ],
          ),
        );
      }
    }

    if (!isQuotation) {
      tableRows.add(
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: rowGrey),
          children: [
            cell(''),
            cell(''),
            cell('Total', isBold: true, align: pw.TextAlign.right),
            cell(totalQty.toStringAsFixed(3), isBold: true),
            cell(''),
            cell(model.subtotal.toStringAsFixed(2),
                isBold: true, align: pw.TextAlign.right),
          ],
        ),
      );
      if (model.freight > 0) {
        tableRows.add(
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: rowGrey),
            children: [
              cell(''),
              cell(''),
              cell(''),
              cell(''),
              cell('Freight', isBold: true, align: pw.TextAlign.right),
              cell(model.freight.toStringAsFixed(2),
                  isBold: true, align: pw.TextAlign.right),
            ],
          ),
        );
      }
      tableRows.add(
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: rowGrey),
          children: [
            cell(''),
            cell(''),
            cell(''),
            cell(''),
            cell('GST @18%', isBold: true, align: pw.TextAlign.right),
            cell(model.gst.toStringAsFixed(2),
                isBold: true, align: pw.TextAlign.right),
          ],
        ),
      );
      tableRows.add(
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: rowGrey),
          children: [
            cell(''),
            cell(''),
            cell(''),
            cell(''),
            cell('Total', isBold: true, align: pw.TextAlign.right),
            cell(model.grandTotal.toStringAsFixed(2),
                isBold: true, align: pw.TextAlign.right),
          ],
        ),
      );
    }

    // Assemble the Table wrapped in padding
    final tableWidget = pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 32),
      child: pw.Table(
        columnWidths: columnWidths,
        border: const pw.TableBorder(
          left: pw.BorderSide(color: borderColor, width: 1),
          right: pw.BorderSide(color: borderColor, width: 1),
          top: pw.BorderSide(color: borderColor, width: 1),
          bottom: pw.BorderSide(color: borderColor, width: 1),
          horizontalInside: pw.BorderSide(color: borderColor, width: 1),
          verticalInside: pw.BorderSide(color: borderColor, width: 1),
        ),
        children: tableRows,
      ),
    );

    // Amount in words block wrapped in padding
    final amountInWordsWidget = pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 32),
      child: pw.Container(
        width: double.infinity,
        decoration: const pw.BoxDecoration(
          color: amountBg,
          border: pw.Border(
            left: pw.BorderSide(color: borderColor, width: 1),
            right: pw.BorderSide(color: borderColor, width: 1),
            bottom: pw.BorderSide(color: borderColor, width: 1),
          ),
        ),
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Amount in Words:',
                style: pw.TextStyle(
                    color: PdfColors.red700,
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            pw.Text(model.amountInWords,
                style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9,
                    color: PdfColors.black)),
          ],
        ),
      ),
    );

    return [
      tableWidget,
      amountInWordsWidget,
    ];
  }

  static pw.Widget _buildReplicaHeader(
      String title, String date, String time, String refNo,
      [pw.ImageProvider? logo]) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        // Brand logo top left
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.start,
          children: [
            if (logo != null)
              pw.Container(
                height: 55,
                child: pw.AspectRatio(
                  aspectRatio: 4.88,
                  child: pw.Image(logo, fit: pw.BoxFit.contain),
                ),
              )
            else
              pw.Container(
                height: 55,
                width: 100,
                child: pw.Center(
                  child: pw.Text('METAROLL',
                      style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: logoRed)),
                ),
              ),
          ],
        ),
        pw.SizedBox(height: 12),
        // Center title & Right metadata
        pw.Stack(
          alignment: pw.Alignment.center,
          children: [
            pw.Align(
              alignment: pw.Alignment.center,
              child: pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  decoration: pw.TextDecoration.underline,
                ),
              ),
            ),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Date : $date | $time',
                      style: const pw.TextStyle(fontSize: 10)),
                  pw.SizedBox(height: 2),
                  pw.Text(refNo,
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 15),
      ],
    );
  }

  static Map<String, String> _parseTermsAndConditions(String termsText) {
    final Map<String, String> result = {
      'Rates': 'FOR',
      'Payment Terms': '100% Payment in Advance.',
      'Unloading': 'At your end at your cost.',
      'Weight Tolerance':
          'You should allow Weight tolerance of + 0.5% between your & our Scale no deduction should be made for such tolerance.',
      'Delivery':
          'FOR, Delivery will be made within 4-6 days from the receipt of your confirmed order and advance payment.',
      'Transport': 'Inclusive above rate',
    };

    if (termsText.trim().isEmpty) {
      return result;
    }

    final lines = termsText.split('\n');
    bool hasParsedAny = false;
    final Map<String, String> parsed = {};

    for (var line in lines) {
      var trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      trimmed = trimmed.replaceFirst(RegExp(r'^\d+[\.\-\s]+'), '');
      trimmed = trimmed.replaceFirst(RegExp(r'^[\-\*•]\s*'), '');

      final colonIdx = trimmed.indexOf(':');
      if (colonIdx != -1) {
        final key = trimmed.substring(0, colonIdx).trim();
        final val = trimmed.substring(colonIdx + 1).trim();
        if (key.isNotEmpty && val.isNotEmpty) {
          hasParsedAny = true;
          String normalizedKey = key;
          final lowerKey = key.toLowerCase();
          if (lowerKey == 'rates' || lowerKey == 'rate') {
            normalizedKey = 'Rates';
          } else if (lowerKey.contains('payment')) {
            normalizedKey = 'Payment Terms';
          } else if (lowerKey == 'unloading') {
            normalizedKey = 'Unloading';
          } else if (lowerKey.contains('tolerance')) {
            normalizedKey = 'Weight Tolerance';
          } else if (lowerKey == 'delivery') {
            normalizedKey = 'Delivery';
          } else if (lowerKey == 'transport') {
            normalizedKey = 'Transport';
          }
          parsed[normalizedKey] = val;
        }
      }
    }

    if (hasParsedAny) {
      for (var key in parsed.keys) {
        result[key] = parsed[key]!;
      }
    }

    return result;
  }

  static pw.Widget _buildTermsAndConditionsGrid(SalesDocumentModel model) {
    final termsMap = _parseTermsAndConditions(model.terms);

    final freightVal = model.freightRatePerMt;
    termsMap['Transport'] =
        (freightVal > 0) ? 'Inclusive above rate' : 'Exclusive above rate';

    termsMap['Weight Tolerance'] =
        'You should allow Weight tolerance of + 0.5% between your & our Scale no deduction should be made for such tolerance.';

    termsMap['Delivery'] =
        'FOR, Delivery will be made within 4-6 days from the receipt of your confirmed order and advance payment.';

    pw.Widget buildGridRow(String label, pw.Widget valueWidget) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 110,
              child: pw.Text(
                label,
                style:
                    pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.normal),
              ),
            ),
            pw.SizedBox(
              width: 15,
              child: pw.Text(
                ':',
                style:
                    pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.normal),
              ),
            ),
            pw.Expanded(
              child: valueWidget,
            ),
          ],
        ),
      );
    }

    pw.Widget buildTextValue(String text) {
      return pw.Text(
        text,
        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.normal),
      );
    }

    pw.Widget buildNestedBankRow(String label, String value) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 90,
              child: pw.Text(
                label,
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
            pw.Text(' : ', style: const pw.TextStyle(fontSize: 9)),
            pw.Expanded(
              child: pw.Text(
                value,
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
          ],
        ),
      );
    }

    final List<pw.Widget> rows = [];

    rows.add(
      pw.Center(
        child: pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 12),
          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 16),
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFE0E0E0),
          ),
          child: pw.Text(
            '!! Terms & Conditions !!',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
              color: PdfColors.black,
            ),
          ),
        ),
      ),
    );

    termsMap.forEach((key, value) {
      rows.add(buildGridRow(key, buildTextValue(value)));
    });

    rows.add(pw.SizedBox(height: 8));

    rows.add(
      buildGridRow(
        'Bank Details',
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            buildNestedBankRow(
                'Name of Company', 'Metarolls Steel Mart Private Limited'),
            buildNestedBankRow('Name of Bank',
                model.bankName.isNotEmpty ? model.bankName : 'ICICI Bank'),
            buildNestedBankRow('Account No.',
                model.accNo.isNotEmpty ? model.accNo : '777705854699'),
            buildNestedBankRow('IFSC Code',
                model.ifsc.isNotEmpty ? model.ifsc : 'ICIC0006469'),
            buildNestedBankRow('Branch',
                model.branch.isNotEmpty ? model.branch : 'Jalna Branch'),
          ],
        ),
      ),
    );

    rows.add(pw.SizedBox(height: 8));

    rows.add(
      buildGridRow(
        'Billing Details',
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Metarolls Steel Mart Private Limited,',
                style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 2),
            pw.Text(
                'Gut No. 48, Adjacent to MIDC, Phase II, Daregaon, Jalna - 431203',
                style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 2),
            pw.Text('GSTIN/UIN: 27AARCM5928R1ZB            PAN: AARCM5928R',
                style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 2),
            pw.Text('State Name: Maharashtra  State Code: 27',
                style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 2),
            pw.Text('CIN: U24109MH2023PTC415890',
                style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 2),
            pw.Row(
              children: [
                pw.Text('Email: ', style: const pw.TextStyle(fontSize: 9)),
                pw.Text(
                  'metarollssteelmart@metarolls.com',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.blue700,
                    decoration: pw.TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 32),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  static pw.Widget _buildInvoiceFooter(
      pw.Context context, SalesDocumentModel model) {
    final PdfColor brandRed = PdfColor.fromHex('#DE2030');
    final PdfColor lightPink = PdfColor.fromHex('#E57373');
    final PdfColor greyText = PdfColor.fromHex('#555555');
    final PdfColor darkGrey = PdfColor.fromHex('#333333');

    // Custom Map Pin Painter
    final mapPin = pw.CustomPaint(
      size: const PdfPoint(8, 12),
      painter: (PdfGraphics canvas, PdfPoint size) {
        final double cx = size.x / 2;
        final double r = size.x / 2;
        final double cy = size.y - r;

        // Outer Pin Shape
        canvas.drawEllipse(cx, cy, r, r);
        canvas.setFillColor(brandRed);
        canvas.fillPath();

        canvas.moveTo(cx - r * 0.8, cy);
        canvas.lineTo(cx, 0);
        canvas.lineTo(cx + r * 0.8, cy);
        canvas.closePath();
        canvas.setFillColor(brandRed);
        canvas.fillPath();

        // Inner white dot
        canvas.drawEllipse(cx, cy, r * 0.4, r * 0.4);
        canvas.setFillColor(PdfColors.white);
        canvas.fillPath();
      },
    );

    // Custom Mail Envelope Painter
    final mailEnvelope = pw.Container(
      width: 11,
      height: 8,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: brandRed, width: 0.8),
      ),
      child: pw.CustomPaint(
        painter: (PdfGraphics canvas, PdfPoint size) {
          canvas
            ..moveTo(0, size.y)
            ..lineTo(size.x / 2, size.y / 2)
            ..lineTo(size.x, size.y)
            ..setStrokeColor(brandRed)
            ..setLineWidth(0.8)
            ..strokePath();
        },
      ),
    );

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 32),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // Column 1: Red Block + Company Name & CIN
          pw.Expanded(
            flex: 4,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: 45,
                  height: 22,
                  decoration: pw.BoxDecoration(
                    color: lightPink,
                    borderRadius: pw.BorderRadius.circular(2),
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Metarolls Steel Mart Private Limited',
                        style: pw.TextStyle(
                          color: brandRed,
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 8.5,
                        ),
                      ),
                      pw.SizedBox(height: 1),
                      pw.Text(
                        '[CIN No: U24109MH2023PTC415890]',
                        style: pw.TextStyle(
                          color: darkGrey,
                          fontSize: 7.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 15),

          // Column 2: Map Pin + Reg Office
          pw.Expanded(
            flex: 4,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: mapPin,
                ),
                pw.SizedBox(width: 6),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Reg Office & Manufacturing Unit',
                        style: pw.TextStyle(
                          color: darkGrey,
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 7.5,
                        ),
                      ),
                      pw.SizedBox(height: 1),
                      pw.Text(
                        'Gut no. 48 Adjacent to, MIDC, Phase II,',
                        style: pw.TextStyle(
                          color: greyText,
                          fontSize: 7.5,
                        ),
                      ),
                      pw.Text(
                        'Daregaon, Jalna - 431203 (MH) INDIA.',
                        style: pw.TextStyle(
                          color: greyText,
                          fontSize: 7.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 15),

          // Column 3: Mail Icon + Email
          pw.Expanded(
            flex: 3,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 3),
                  child: mailEnvelope,
                ),
                pw.SizedBox(width: 6),
                pw.Expanded(
                  child: pw.Text(
                    'metarollssteelmart@metarolls.com',
                    style: pw.TextStyle(
                      color: greyText,
                      fontSize: 7.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> generateStockLedgerReport({
    required List<StockTransaction> transactions,
    required DateTime currentDate,
    DateTime? startDate,
    DateTime? endDate,
    String? filename,
  }) async {
    final doc = _createDocument();
    final logo = await _loadLogo();
    final df = DateFormat('dd MMM yyyy HH:mm');
    final dfShort = DateFormat('dd MMM yyyy');

    // Fetch true SKU opening balances from backend RPC if date range is provided
    Map<String, Map<String, dynamic>> skuOpeningMap = {};
    if (startDate != null && endDate != null) {
      try {
        skuOpeningMap = await DataRepository.fetchStockLedgerDataFromRpc(
          startDate: startDate,
          endDate: endDate,
          selectedLocation: 'ALL',
        );
      } catch (e) {
        debugPrint(
            '[generateStockLedgerReport] Error fetching opening map: $e');
      }
    }

    // 1. Group transactions by Category, and within category group by Item & Size variant
    final Map<String, List<StockTransaction>> groupedByCat = {};
    for (var tx in transactions) {
      final String rawCat =
          tx.category.trim().isNotEmpty && tx.category != 'General'
              ? tx.category.trim()
              : tx.itemName.trim();
      final String cat = DataRepository.canonicalizeCategory(rawCat);
      groupedByCat.putIfAbsent(cat, () => []);
      groupedByCat[cat]!.add(tx);
    }

    final sortedCategories = groupedByCat.keys.toList()
      ..sort(SortingUtils.compareCategories);

    // Compute Executive KPI Cards data & per-category rows
    double globalTotalOpen = 0.0;
    double globalTotalIn = 0.0;
    double globalTotalOut = 0.0;
    double globalTotalNetClosing = 0.0;

    final Map<String, List<Map<String, dynamic>>> categoryRowsMap = {};
    final Map<String, Map<String, double>> categorySubtotalsMap = {};

    for (var cat in sortedCategories) {
      final catTxs = groupedByCat[cat]!;
      final Map<String, List<StockTransaction>> variantMap = {};
      for (var tx in catTxs) {
        final key = "${tx.itemName}_${tx.size}";
        variantMap.putIfAbsent(key, () => []);
        variantMap[key]!.add(tx);
      }

      double catTotalOpen = 0.0;
      double catTotalIn = 0.0;
      double catTotalOut = 0.0;
      double catTotalClosing = 0.0;

      List<Map<String, dynamic>> rows = [];

      for (var variantKey in variantMap.keys) {
        final variantTxs = variantMap[variantKey]!
          ..sort((a, b) {
            final cmp =
                a.canonicalReportDateIst.compareTo(b.canonicalReportDateIst);
            return cmp != 0 ? cmp : a.dateTime.compareTo(b.dateTime);
          });

        final double initialVariantOpen = skuOpeningMap[variantKey]?['opening']
                is num
            ? (skuOpeningMap[variantKey]!['opening'] as num).toDouble()
            : (double.tryParse(
                    skuOpeningMap[variantKey]?['opening']?.toString() ?? '') ??
                0.0);

        double runningStock = initialVariantOpen;
        catTotalOpen += initialVariantOpen;

        for (var txn in variantTxs) {
          double opening = runningStock;
          double inward = 0.0;
          double outward = 0.0;

          if (txn.type == 'IN' || txn.type == 'RETURN') {
            inward = txn.qtyMT;
          } else if (txn.type == 'OUT' || txn.type == 'TRANSFER') {
            outward = txn.qtyMT;
          } else if (txn.type == 'ADJUSTMENT') {
            if (txn.qtyMT >= 0) {
              inward = txn.qtyMT;
            } else {
              outward = -txn.qtyMT;
            }
          }

          double closing = opening + inward - outward;
          runningStock = closing;

          catTotalIn += inward;
          catTotalOut += outward;

          // Handle size label formatting
          final String sizeLabel = txn.size;
          double unitWeight = lookupSizeWeight(sizeLabel);
          if (unitWeight == 0) {
            unitWeight = _extractUnitWeight(sizeLabel);
          }
          final String formattedSize =
              _pSizeLabel(txn.itemName, sizeLabel, unitWeight);

          rows.add({
            'dateTime': txn.dateTime,
            'reportDate': txn.canonicalReportDateIst,
            'date': DateFormat('dd-MM-yy').format(txn.canonicalReportDateIst),
            'item': "${txn.itemName} - $formattedSize",
            'open': opening,
            'in': inward,
            'out': outward,
            'closing': closing,
            'isNeg': closing < 0,
          });
        }
      }

      catTotalClosing = catTotalOpen + catTotalIn - catTotalOut;

      // Sort category rows chronologically (by canonical IST date descending)
      rows.sort((a, b) {
        final cmp = (b['reportDate'] as DateTime)
            .compareTo(a['reportDate'] as DateTime);
        return cmp != 0
            ? cmp
            : (b['dateTime'] as DateTime).compareTo(a['dateTime'] as DateTime);
      });
      categoryRowsMap[cat] = rows;
      categorySubtotalsMap[cat] = {
        'open': catTotalOpen,
        'in': catTotalIn,
        'out': catTotalOut,
        'closing': catTotalClosing,
      };

      globalTotalOpen += catTotalOpen;
      globalTotalIn += catTotalIn;
      globalTotalOut += catTotalOut;
      globalTotalNetClosing += catTotalClosing;
    }

    final String periodStr = (startDate != null && endDate != null)
        ? 'Period: ${dfShort.format(startDate)} to ${dfShort.format(endDate)} | '
        : '';

    final primaryThemeColor = PdfColor.fromHex('#C81E1E');
    final zebraBg = PdfColor.fromHex('#F9FAFB');
    final softGreen = inwardGreen;
    final softCrimson = outwardRed;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (context) => _buildProfessionalHeader(
            'STOCK LEDGER & RECONCILIATION REPORT',
            '${periodStr}Generated: ${df.format(currentDate)}',
            logo),
        build: (context) {
          List<pw.Widget> content = [];

          // 1. Executive KPI Header Cards (4 Columns)
          content.add(
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildKpiCard(
                    'TOTAL OPENING STOCK',
                    formatDisplayMT(globalTotalOpen),
                    isNegativeDisplayMT(globalTotalOpen)
                        ? outwardRed
                        : PdfColors.grey700),
                _buildKpiCard('TOTAL INWARD STOCK',
                    formatDisplayMT(globalTotalIn, unsigned: true), softGreen),
                _buildKpiCard(
                    'TOTAL OUTWARD STOCK',
                    formatDisplayMT(globalTotalOut, unsigned: true),
                    softCrimson),
                _buildKpiCard(
                    'TOTAL NET CLOSING',
                    formatDisplayMT(globalTotalNetClosing),
                    _netPdfColor(globalTotalNetClosing)),
              ],
            ),
          );
          content.add(pw.SizedBox(height: 14));

          // 2. Render Categories with Headers, Tables, Subtotals
          for (var cat in sortedCategories) {
            final catRows = categoryRowsMap[cat]!;
            final subtotals = categorySubtotalsMap[cat]!;

            content.add(
              pw.Container(
                width: double.infinity,
                padding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                decoration: pw.BoxDecoration(color: primaryThemeColor),
                child: pw.Text(
                  cat.toUpperCase(),
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9.5,
                    color: PdfColors.white,
                  ),
                ),
              ),
            );
            content.add(pw.SizedBox(height: 4));

            List<List<dynamic>> tableData = [];
            for (int i = 0; i < catRows.length; i++) {
              final r = catRows[i];
              final double inVal = (r['in'] is num)
                  ? (r['in'] as num).toDouble()
                  : (double.tryParse(r['in']?.toString() ?? '') ?? 0.0);
              final double outVal = (r['out'] is num)
                  ? (r['out'] as num).toDouble()
                  : (double.tryParse(r['out']?.toString() ?? '') ?? 0.0);
              final double openVal = (r['open'] is num)
                  ? (r['open'] as num).toDouble()
                  : (double.tryParse(r['open']?.toString() ?? '') ?? 0.0);
              final double closingVal = (r['closing'] is num)
                  ? (r['closing'] as num).toDouble()
                  : (double.tryParse(r['closing']?.toString() ?? '') ?? 0.0);

              tableData.add([
                r['date'] as String,
                r['item'] as String,
                formatDisplayMT(openVal, includeUnit: false),
                formatDisplayMT(inVal, unsigned: true, includeUnit: false),
                formatDisplayMT(outVal, unsigned: true, includeUnit: false),
                formatDisplayMT(closingVal, includeUnit: false),
                isNegativeDisplayMT(closingVal) ? "Negative Stock" : "Normal",
              ]);
            }

            content.add(
              pw.TableHelper.fromTextArray(
                border:
                    pw.TableBorder.all(color: PdfColors.grey200, width: 0.5),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey200),
                headerStyle: pw.TextStyle(
                    color: PdfColors.black,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 8),
                cellStyle: const pw.TextStyle(fontSize: 7.5),
                cellPadding:
                    const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                oddRowDecoration: pw.BoxDecoration(color: zebraBg),
                headers: [
                  'Date',
                  'Item & Sizes',
                  'Open (MT)',
                  'Inward (MT)',
                  'Outward (MT)',
                  'Closing (MT)',
                  'Status'
                ],
                data: tableData,
                cellAlignments: {
                  0: pw.Alignment.center,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                  5: pw.Alignment.centerRight,
                  6: pw.Alignment.center,
                },
                columnWidths: {
                  0: const pw.FixedColumnWidth(60),
                  1: const pw.FixedColumnWidth(170),
                  2: const pw.FixedColumnWidth(55),
                  3: const pw.FixedColumnWidth(55),
                  4: const pw.FixedColumnWidth(55),
                  5: const pw.FixedColumnWidth(55),
                  6: const pw.FixedColumnWidth(70),
                },
              ),
            );

            // Category Subtotal Row
            content.add(pw.SizedBox(height: 2));
            content.add(
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('CATEGORY SUBTOTAL (${cat.toUpperCase()})',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 7.5,
                            color: PdfColors.black)),
                    pw.Row(
                      children: [
                        pw.Text(
                            'In: ${formatDisplayMT(subtotals['in']!, unsigned: true)}  |  ',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                                fontSize: 7.5,
                                color: softGreen)),
                        pw.Text(
                            'Out: ${formatDisplayMT(subtotals['out']!, unsigned: true)}  |  ',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                                fontSize: 7.5,
                                color: softCrimson)),
                        pw.Text(
                            'Closing: ${formatDisplayMT(subtotals['closing']!)}',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                                fontSize: 7.5,
                                color: _netPdfColor(subtotals['closing']!))),
                      ],
                    ),
                  ],
                ),
              ),
            );

            content.add(pw.SizedBox(height: 12));
          }

          // 3. Authorized Signature Block
          content.add(pw.SizedBox(height: 20));
          content.add(
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                        width: 140, height: 1, color: PdfColors.grey400),
                    pw.SizedBox(height: 4),
                    pw.Text('Prepared By',
                        style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                        width: 140, height: 1, color: PdfColors.grey400),
                    pw.SizedBox(height: 4),
                    pw.Text('Authorized Signature',
                        style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey700)),
                  ],
                ),
              ],
            ),
          );

          return content;
        },
        footer: (context) => _buildProfessionalFooter(context, currentDate),
      ),
    );

    final bytes = await doc.save();
    final effectiveFilename = filename ??
        ReportFilename.build(
          tabId: 'ledger',
          startDate: startDate ?? currentDate,
          endDate: endDate ?? currentDate,
        );

    if (kIsWeb) {
      download_helper.downloadFile(bytes, effectiveFilename);
    } else {
      final directory = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final file = File("${directory.path}/$effectiveFilename");
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: 'Stock Ledger Report');
    }
  }

  static Future<Uint8List> generateLoadingReportPdf({
    required LoadingLabourResult result,
    required DateTime startDate,
    required DateTime endDate,
    required String location,
    required String movementFilter, // 'All' | 'Inward' | 'Outward'
    required bool isDetailed,
    String searchQuery = '',
  }) async {
    final doc = _createDocument();
    final now = DateTime.now();
    final generatedDf = DateFormat('d MMM yyyy, hh:mm a');
    final PdfColor charcoal = PdfColor.fromHex('#1F2937');
    final PdfColor borderGrey = PdfColor.fromHex('#CBD5E1');
    final PdfColor surfaceLight = PdfColor.fromHex('#F8FAFC');
    final PdfColor headingFill = PdfColor.fromHex('#F1F5F9');

    final model = LoadingLabourPdfModel.fromResult(
      result: result,
      startDate: startDate,
      endDate: endDate,
      location: location,
      movementFilter: movementFilter,
      isDetailed: isDetailed,
      searchQuery: searchQuery,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        header: (context) => _buildLoadingReportHeader(),
        build: (context) => [
          // Scope & generation metadata
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: pw.BoxDecoration(
              color: surfaceLight,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              border: pw.Border.all(color: borderGrey, width: 0.5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  model.scopeLine,
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: charcoal,
                  ),
                ),
                if (model.searchNote != null) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    model.searchNote!,
                    style: pw.TextStyle(
                      fontSize: 8,
                      color: PdfColor.fromHex('#334155'),
                    ),
                  ),
                ],
                pw.SizedBox(height: 2),
                pw.Text(
                  'Generated on: ${generatedDf.format(now)}',
                  style: const pw.TextStyle(
                    fontSize: 7.5,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),

          // Three boxes: TOTAL LABOUR (largest), HAND, CRANE
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 14,
                child: _buildLoadingKpiBox(
                  box: model.totalBox,
                  isPrimary: true,
                  charcoal: charcoal,
                  borderColor: charcoal,
                  backgroundColor: surfaceLight,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                flex: 10,
                child: _buildLoadingKpiBox(
                  box: model.handBox,
                  isPrimary: false,
                  charcoal: charcoal,
                  borderColor: borderGrey,
                  backgroundColor: PdfColors.white,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                flex: 10,
                child: _buildLoadingKpiBox(
                  box: model.craneBox,
                  isPrimary: false,
                  charcoal: charcoal,
                  borderColor: borderGrey,
                  backgroundColor: PdfColors.white,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),

          // Unloading vs Loading split line
          pw.Text(
            model.splitLine,
            style: const pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey800,
            ),
          ),

          if (model.unassignedNote != null) ...[
            pw.SizedBox(height: 3),
            pw.Text(
              model.unassignedNote!,
              style: const pw.TextStyle(
                fontSize: 7.5,
                color: PdfColors.grey700,
              ),
            ),
          ],
          pw.SizedBox(height: 10),

          if (model.isDetailed)
            _buildLoadingDetailedPdfTable(
              model: model,
              charcoal: charcoal,
              borderGrey: borderGrey,
              headingFill: headingFill,
              surfaceLight: surfaceLight,
            )
          else
            _buildLoadingSummaryPdfTable(
              model: model,
              charcoal: charcoal,
              borderGrey: borderGrey,
              surfaceLight: surfaceLight,
            ),
        ],
        footer: (context) => _buildProfessionalFooter(context, now),
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildLoadingKpiBox({
    required LoadingPdfKpiBox box,
    required bool isPrimary,
    required PdfColor charcoal,
    required PdfColor borderColor,
    required PdfColor backgroundColor,
  }) {
    return pw.Container(
      constraints: const pw.BoxConstraints(minHeight: 52),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(
        color: backgroundColor,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        border: pw.Border.all(
          color: borderColor,
          width: isPrimary ? 1.1 : 0.6,
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(
            box.title,
            style: pw.TextStyle(
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey700,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            box.chargeText,
            style: pw.TextStyle(
              fontSize: isPrimary ? 12.5 : 10.5,
              fontWeight: pw.FontWeight.bold,
              color: charcoal,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            box.mtText,
            style: const pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildLoadingCell(
    String text, {
    pw.Alignment alignment = pw.Alignment.centerLeft,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor color = PdfColors.black,
    double fontSize = 8,
    pw.EdgeInsets padding =
        const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4.5),
  }) {
    return pw.Container(
      alignment: alignment,
      padding: padding,
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
        ),
      ),
    );
  }

  static pw.Widget _buildLoadingSummaryPdfTable({
    required LoadingLabourPdfModel model,
    required PdfColor charcoal,
    required PdfColor borderGrey,
    required PdfColor surfaceLight,
  }) {
    const columnWidths = <int, pw.TableColumnWidth>{
      0: pw.FlexColumnWidth(2.4),
      1: pw.FixedColumnWidth(68),
      2: pw.FixedColumnWidth(68),
      3: pw.FixedColumnWidth(68),
      4: pw.FixedColumnWidth(84),
    };

    pw.TableRow buildHeaderRow() => pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(color: charcoal),
          children: [
            _buildLoadingCell('Material',
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell('Hand MT',
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell('Crane MT',
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell('Total MT',
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell('Labour Rs.',
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
          ],
        );

    final List<pw.TableRow> tableRows = [buildHeaderRow()];
    final rows = model.summaryRows;
    final t = model.totalRow;

    if (rows.isEmpty) {
      // Single atomic TOTAL row when no materials exist
      tableRows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: charcoal),
          children: [
            _buildLoadingCell('TOTAL',
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell(t.handMtText,
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell(t.craneMtText,
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell(t.totalMtText,
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
            _buildLoadingCell(t.totalChargeText,
                alignment: pw.Alignment.centerRight,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 8),
          ],
        ),
      );
    } else {
      for (int i = 0; i < rows.length - 1; i++) {
        final r = rows[i];
        tableRows.add(
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? surfaceLight : PdfColors.white,
            ),
            children: [
              _buildLoadingCell(r.materialName,
                  fontWeight: pw.FontWeight.bold, color: charcoal),
              _buildLoadingCell(r.handMtText,
                  alignment: pw.Alignment.centerRight, color: charcoal),
              _buildLoadingCell(r.craneMtText,
                  alignment: pw.Alignment.centerRight, color: charcoal),
              _buildLoadingCell(r.totalMtText,
                  alignment: pw.Alignment.centerRight, color: charcoal),
              _buildLoadingCell(r.labourChargeText,
                  alignment: pw.Alignment.centerRight,
                  fontWeight: pw.FontWeight.bold,
                  color: charcoal),
            ],
          ),
        );
      }

      // Pair final material row + TOTAL in one TableRow so TOTAL never orphans on a page.
      final int lastIdx = rows.length - 1;
      final last = rows[lastIdx];
      final PdfColor lastBg = lastIdx.isOdd ? surfaceLight : PdfColors.white;

      pw.Widget pairedCell(
        String topText,
        String bottomText, {
        pw.Alignment alignment = pw.Alignment.centerLeft,
        pw.FontWeight topWeight = pw.FontWeight.normal,
      }) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Container(
              color: lastBg,
              child: _buildLoadingCell(
                topText,
                alignment: alignment,
                fontWeight: topWeight,
                color: charcoal,
              ),
            ),
            pw.Container(
              color: charcoal,
              child: _buildLoadingCell(
                bottomText,
                alignment: alignment,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
          ],
        );
      }

      tableRows.add(
        pw.TableRow(
          children: [
            pairedCell(last.materialName, 'TOTAL',
                topWeight: pw.FontWeight.bold),
            pairedCell(last.handMtText, t.handMtText,
                alignment: pw.Alignment.centerRight),
            pairedCell(last.craneMtText, t.craneMtText,
                alignment: pw.Alignment.centerRight),
            pairedCell(last.totalMtText, t.totalMtText,
                alignment: pw.Alignment.centerRight),
            pairedCell(last.labourChargeText, t.totalChargeText,
                alignment: pw.Alignment.centerRight,
                topWeight: pw.FontWeight.bold),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: borderGrey, width: 0.5),
      columnWidths: columnWidths,
      children: tableRows,
    );
  }

  static pw.Widget _buildLoadingDetailedPdfTable({
    required LoadingLabourPdfModel model,
    required PdfColor charcoal,
    required PdfColor borderGrey,
    required PdfColor headingFill,
    required PdfColor surfaceLight,
  }) {
    final List<String> headers = [
      if (model.showDateColumn) 'Date',
      'Size',
      if (model.showLocationColumn) 'Location',
      if (model.showDirectionColumn) 'IN/OUT',
      'Method',
      'Qty MT',
      'Labour Rs.',
    ];

    final Map<int, pw.TableColumnWidth> columnWidths = {};
    final List<bool> rightAligned = [];
    int col = 0;
    if (model.showDateColumn) {
      columnWidths[col++] = const pw.FixedColumnWidth(72);
      rightAligned.add(false);
    }
    columnWidths[col++] = const pw.FlexColumnWidth(2.2); // Size
    rightAligned.add(false);
    if (model.showLocationColumn) {
      columnWidths[col++] = const pw.FixedColumnWidth(54);
      rightAligned.add(false);
    }
    if (model.showDirectionColumn) {
      columnWidths[col++] = const pw.FixedColumnWidth(38);
      rightAligned.add(false);
    }
    columnWidths[col++] = const pw.FixedColumnWidth(66); // Method
    rightAligned.add(false);
    columnWidths[col++] = const pw.FixedColumnWidth(58); // Qty MT
    rightAligned.add(true);
    columnWidths[col++] = const pw.FixedColumnWidth(72); // Labour Rs.
    rightAligned.add(true);

    final int qtyColIdx = headers.length - 2;
    final int chargeColIdx = headers.length - 1;

    pw.TableRow buildHeaderRow() => pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(color: charcoal),
          children: [
            for (int cIdx = 0; cIdx < headers.length; cIdx++)
              _buildLoadingCell(
                headers[cIdx],
                alignment: rightAligned[cIdx]
                    ? pw.Alignment.centerRight
                    : pw.Alignment.centerLeft,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 7.5,
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              ),
          ],
        );

    final List<pw.TableRow> tableRows = [buildHeaderRow()];
    final groups = model.detailedGroups;
    final t = model.totalRow;

    if (groups.isEmpty) {
      tableRows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: charcoal),
          children: [
            for (int cIdx = 0; cIdx < headers.length; cIdx++)
              _buildLoadingCell(
                cIdx == 0
                    ? 'TOTAL'
                    : (cIdx == qtyColIdx
                        ? t.totalMtText
                        : (cIdx == chargeColIdx ? t.totalChargeText : '')),
                alignment: rightAligned[cIdx]
                    ? pw.Alignment.centerRight
                    : pw.Alignment.centerLeft,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 7.5,
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              ),
          ],
        ),
      );
    } else {
      for (int gIdx = 0; gIdx < groups.length; gIdx++) {
        final group = groups[gIdx];
        final bool isLastGroup = gIdx == groups.length - 1;

        // Material heading row
        tableRows.add(
          pw.TableRow(
            decoration: pw.BoxDecoration(color: headingFill),
            children: [
              for (int cIdx = 0; cIdx < headers.length; cIdx++)
                _buildLoadingCell(
                  cIdx == 0 ? group.materialName : '',
                  fontWeight: pw.FontWeight.bold,
                  color: charcoal,
                  fontSize: 7.5,
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 5, vertical: 3.5),
                ),
            ],
          ),
        );

        for (int eIdx = 0; eIdx < group.entries.length; eIdx++) {
          final e = group.entries[eIdx];
          final List<String> vals = [
            if (model.showDateColumn) e.dateText,
            e.size,
            if (model.showLocationColumn) e.location,
            if (model.showDirectionColumn) e.direction,
            e.methodLabel,
            e.qtyMtText,
            e.labourChargeText,
          ];
          tableRows.add(
            pw.TableRow(
              decoration: pw.BoxDecoration(
                color: eIdx.isOdd ? surfaceLight : PdfColors.white,
              ),
              children: [
                for (int cIdx = 0; cIdx < vals.length; cIdx++)
                  _buildLoadingCell(
                    vals[cIdx],
                    alignment: rightAligned[cIdx]
                        ? pw.Alignment.centerRight
                        : pw.Alignment.centerLeft,
                    fontWeight: cIdx == chargeColIdx
                        ? pw.FontWeight.bold
                        : pw.FontWeight.normal,
                    color: charcoal,
                    fontSize: 7.5,
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 5, vertical: 3.2),
                  ),
              ],
            ),
          );
        }

        // Subtotal row (and on the very last group, pair Subtotal + TOTAL atomically)
        final List<String> subVals = List.generate(headers.length, (cIdx) {
          if (cIdx == 0) return 'Subtotal (${group.materialName})';
          if (cIdx == qtyColIdx) return group.subtotalMtText;
          if (cIdx == chargeColIdx) return group.subtotalChargeText;
          return '';
        });

        if (!isLastGroup) {
          tableRows.add(
            pw.TableRow(
              decoration: pw.BoxDecoration(color: surfaceLight),
              children: [
                for (int cIdx = 0; cIdx < subVals.length; cIdx++)
                  _buildLoadingCell(
                    subVals[cIdx],
                    alignment: rightAligned[cIdx]
                        ? pw.Alignment.centerRight
                        : pw.Alignment.centerLeft,
                    fontWeight: pw.FontWeight.bold,
                    color: charcoal,
                    fontSize: 7.5,
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 5, vertical: 3.5),
                  ),
              ],
            ),
          );
        } else {
          final List<String> totalVals = List.generate(headers.length, (cIdx) {
            if (cIdx == 0) return 'TOTAL';
            if (cIdx == qtyColIdx) return t.totalMtText;
            if (cIdx == chargeColIdx) return t.totalChargeText;
            return '';
          });

          tableRows.add(
            pw.TableRow(
              children: [
                for (int cIdx = 0; cIdx < headers.length; cIdx++)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Container(
                        color: surfaceLight,
                        child: _buildLoadingCell(
                          subVals[cIdx],
                          alignment: rightAligned[cIdx]
                              ? pw.Alignment.centerRight
                              : pw.Alignment.centerLeft,
                          fontWeight: pw.FontWeight.bold,
                          color: charcoal,
                          fontSize: 7.5,
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 5, vertical: 3.5),
                        ),
                      ),
                      pw.Container(
                        color: charcoal,
                        child: _buildLoadingCell(
                          totalVals[cIdx],
                          alignment: rightAligned[cIdx]
                              ? pw.Alignment.centerRight
                              : pw.Alignment.centerLeft,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                          fontSize: 7.5,
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 5, vertical: 4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        }
      }
    }

    return pw.Table(
      border: pw.TableBorder.all(color: borderGrey, width: 0.5),
      columnWidths: columnWidths,
      children: tableRows,
    );
  }

  static pw.Widget _buildLoadingReportHeader() {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Metaroll Steel Mart',
                    style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: logoRed)),
                pw.SizedBox(height: 2),
                pw.Text('Loading & Labour Report',
                    style: pw.TextStyle(
                        fontSize: 10.5,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.black)),
              ],
            ),
            pw.Container(
              width: 30,
              height: 30,
              decoration: pw.BoxDecoration(
                color: logoRed,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Center(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    pw.Text('MSM',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 8)),
                    pw.Text('One',
                        style: pw.TextStyle(
                            color: PdfColors.white,
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 6)),
                  ],
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Divider(color: PdfColors.grey300, thickness: 0.5),
        pw.SizedBox(height: 6),
      ],
    );
  }
}

double _extractUnitWeight(String sizeLabel) {
  if (sizeLabel.isEmpty) return 0.0;
  try {
    final RegExp regex = RegExp(r'\(([^)]+)\)');
    final match = regex.firstMatch(sizeLabel);
    if (match != null) {
      final String val = match.group(1)!.replaceAll(RegExp(r'[^0-9.]'), '');
      if (sizeLabel.contains("1.2")) return 4.0;
      if (sizeLabel.contains("1.6")) return 4.0;
      if (sizeLabel.contains("2.0")) return 5.0;
      return double.tryParse(val) ?? 0.0;
    }
  } catch (_) {}
  return 0.0;
}
