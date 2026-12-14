import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_permissions.dart';
import '../../models/report_models.dart';
import '../../models/stock_models.dart';
import '../../services/access_guard.dart';
import '../../services/csv_report_service.dart';
import '../../services/data_repository.dart';
import '../../services/loading_labour_calculator.dart';
import '../../services/pdf_report_service.dart';
import '../../services/stock_notifier.dart';
import '../../services/supabase_realtime_service.dart';
import '../../services/report_calculators.dart';
import '../../utils/file_download_helper.dart' as download_helper;
import '../../utils/formatters.dart';
import '../../utils/item_order_util.dart';
import '../../utils/sorting_utils.dart';
import '../../widgets/motion_toast.dart';
import '../../widgets/reports/enterprise_low_stock_table.dart';
import '../../widgets/reports/enterprise_stock_movement_table.dart';
import '../../widgets/reports/report_bottom_action_bar.dart';
import '../../widgets/reports/reports_export_toolbar.dart';
import '../../widgets/reports/reports_sub_tab_bar.dart';
import '../../widgets/reports/stock_reports_kpi_banner.dart';
import 'loading_labour_screen.dart';
import 'stock_ledger_screen.dart';
import 'todays_summary_screen.dart';

/// Enterprise Stock Reports Dashboard Screen.
/// Refactored to highest enterprise UI/UX analytics standard:
/// 1. Top 4-card metric strip (Total Yard Stock, Inward, Outward, Critical Alerts)
/// 2. Sub-report SegmentedControl / FilterBar
/// 3. Standardized high-contrast Data Tables with Canonical Category Ordering
/// 4. Compact Export Toolbar (Date Picker, Search, Location, PDF & CSV export)
class ReportsDashboardScreen extends StatefulWidget {
  final String? initialTabId;

  const ReportsDashboardScreen({super.key, this.initialTabId});

  @override
  State<ReportsDashboardScreen> createState() => _ReportsDashboardScreenState();
}

class _ReportsDashboardScreenState extends State<ReportsDashboardScreen> {
  // Navigation & Tabs
  late String _activeTabId;
  List<ReportSubTabItem> _availableTabs = [];

  // Filter State
  DateTime _startDate =
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  DateTime _endDate =
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  String _selectedDatePreset = 'Today';
  String _locationFilter = 'ALL';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  // View Modes
  bool _isDetailedView = false;
  String _todaySummaryTabMode = 'Detailed';
  String _todaySummaryFlowMode = 'Net Qty';
  String _loadingFlowMode = 'All';
  bool _loadingDetailedView = false;
  String? _loadError;
  final bool showActiveOnly = true; // Hardcoded default, always active

  // Expansion Sets
  final Set<String> _expandedMovementCategories = {};
  final Set<String> _expandedLowStockCategories = {};

  // Data Loading & Reports
  bool _isLoading = false;
  bool _isPdfExporting = false;
  bool _isCsvExporting = false;
  final Map<String, bool> _categoryDownloading = {};
  StreamSubscription<RealtimeSyncEvent>? _syncSubscription;

  // Data Lists
  List<StockTransaction> _rawTransactions = [];
  List<StockMovementEntry> _stockReport = [];
  Map<String, Map<String, List<StockMovementEntry>>> _groupedReport = {};
  List<DeadStockEntry> _deadStockReport = [];
  List<DailyMovementEntry> _dailyMovementReport = [];

  // Filtered Datasets
  List<StockMovementEntry> _filteredStockReport = [];
  Map<String, Map<String, List<StockMovementEntry>>> _filteredGroupedReport = {};
  List<ItemVariant> _filteredLowStock = [];
  List<DeadStockEntry> _filteredDeadStock = [];
  List<DailyMovementEntry> _filteredDailyMovement = [];

  // Metrics
  double _kpiTotalStockMT = 0.0;
  double _kpiInwardMT = 0.0;
  double _kpiOutwardMT = 0.0;
  int _kpiCriticalAlertsCount = 0;

  @override
  void initState() {
    super.initState();
    _activeTabId = widget.initialTabId ?? 'today';
    if (_activeTabId == 'ledger') {
      final now = DateTime.now();
      _selectedDatePreset = 'This Month';
      _startDate = DateTime(now.year, now.month, 1);
      _endDate = DateTime(now.year, now.month, now.day);
    }

    _initTabs();
    stockRefreshNotifier.addListener(_onStockDataChanged);
    _syncSubscription = SupabaseRealtimeService.instance.syncStream.listen((_) {
      if (mounted) _loadReports(forceRefresh: true);
    });

    _loadReports();
  }

  @override
  void dispose() {
    _syncSubscription?.cancel();
    stockRefreshNotifier.removeListener(_onStockDataChanged);
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onStockDataChanged() {
    if (!mounted) return;
    _loadReports(forceRefresh: true);
  }

  void _initTabs() {
    final user = DataRepository.currentUserNotifier.value;
    final List<ReportSubTabItem> allTabs = [
      const ReportSubTabItem(
        id: 'today',
        label: "Today's Summary",
        icon: Icons.today_rounded,
        permission: AppPermissions.reportsTodaySummary,
      ),
      const ReportSubTabItem(
        id: 'movement',
        label: 'Stock Movement',
        icon: Icons.swap_vert_rounded,
        permission: AppPermissions.reportsMovement,
      ),
      const ReportSubTabItem(
        id: 'ledger',
        label: 'Stock Ledger',
        icon: Icons.receipt_long_rounded,
        permission: AppPermissions.reportStockLedger,
      ),
      const ReportSubTabItem(
        id: 'low',
        label: 'Low Stock',
        icon: Icons.warning_amber_rounded,
        permission: AppPermissions.reportLowStock,
      ),
      const ReportSubTabItem(
        id: 'nonmoving',
        label: 'Non-Moving',
        icon: Icons.hourglass_empty_rounded,
        permission: AppPermissions.reportsNonMoving,
      ),
      const ReportSubTabItem(
        id: 'loading',
        label: 'Loading & Labour',
        icon: Icons.engineering_rounded,
        permission: AppPermissions.reportsMovement,
      ),
    ];

    _availableTabs = allTabs.where((tab) {
      if (tab.permission == null) return true;
      if (user != null) {
        return user.hasPermission(tab.permission!);
      }
      return AccessGuard.can(tab.permission!);
    }).toList();

    if (_availableTabs.isEmpty) {
      _availableTabs = allTabs;
    }

    if (!_availableTabs.any((t) => t.id == _activeTabId)) {
      _activeTabId = _availableTabs.first.id;
    }
  }

  void _onTabSelected(String tabId) {
    if (_activeTabId == tabId) return;
    setState(() {
      _activeTabId = tabId;
      if (tabId == 'today' &&
          (_selectedDatePreset == 'This Week' ||
              _selectedDatePreset == 'This Month' ||
              _selectedDatePreset == 'Last Month')) {
        _onDatePresetSelected('Today');
      } else if (tabId == 'ledger' &&
          (_selectedDatePreset == 'Today' ||
              _selectedDatePreset == 'Yesterday' ||
              _selectedDatePreset == 'This Week')) {
        _onDatePresetSelected('This Month');
      }
    });
  }

  void _onSearchChanged(String query) {
    if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() {
        _searchQuery = query;
        _applySearchFilters();
      });
    });
  }

  void _onDatePresetSelected(String preset) {
    final now = DateTime.now();
    DateTime start = DateTime(now.year, now.month, now.day);
    DateTime end = DateTime(now.year, now.month, now.day);

    if (preset == 'Today') {
      start = DateTime(now.year, now.month, now.day);
      end = DateTime(now.year, now.month, now.day);
    } else if (preset == 'Yesterday') {
      final yest = now.subtract(const Duration(days: 1));
      start = DateTime(yest.year, yest.month, yest.day);
      end = DateTime(yest.year, yest.month, yest.day);
    } else if (preset == 'This Week') {
      start = now.subtract(Duration(days: now.weekday - 1));
      start = DateTime(start.year, start.month, start.day);
      end = DateTime(now.year, now.month, now.day);
    } else if (preset == 'This Month') {
      start = DateTime(now.year, now.month, 1);
      end = DateTime(now.year, now.month, now.day);
    } else if (preset == 'Last Month') {
      final prevMonth = DateTime(now.year, now.month - 1, 1);
      final lastDayPrevMonth = DateTime(now.year, now.month, 0);
      start = prevMonth;
      end = lastDayPrevMonth;
    } else if (preset == 'Custom') {
      _selectCustomDateRange();
      return;
    }

    setState(() {
      _selectedDatePreset = preset;
      _startDate = start;
      _endDate = end;
    });

    _loadReports();
  }

  Future<void> _selectCustomDateRange() async {
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      initialDateRange: (_endDate.isBefore(todayEnd) ||
              _endDate.isAtSameMomentAs(todayEnd))
          ? DateTimeRange(start: _startDate, end: _endDate)
          : DateTimeRange(
              start: now.subtract(const Duration(days: 7)),
              end: now,
            ),
      firstDate: DateTime(2020),
      lastDate: todayEnd,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFD32F2F),
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDatePreset = 'Custom';
        _startDate = picked.start;
        _endDate = DateTime(
            picked.end.year, picked.end.month, picked.end.day, 23, 59, 59);
      });
      _loadReports();
    }
  }

  Future<void> _loadReports({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      await DataRepository.ensureMasterLookupData();
      final erpData = await DataRepository.getERPStockAsync(null);
      final locations = erpData['locations'] as List<dynamic>? ?? [];

      final rpcStockEntries = await DataRepository.fetchStockMovementEntries(
        startDate: _startDate,
        endDate: _endDate,
        location: _locationFilter,
      );

      final txList = await DataRepository.fetchStockMovement(
        startDate: _startDate,
        endDate: _endDate,
        location: _locationFilter,
      );

      _processData(txList, locations, rpcStockEntries);
    } catch (e, st) {
      debugPrint('[ReportsDashboardScreen] load error: $e');
      debugPrint('[ReportsDashboardScreen] stackTrace: $st');
      if (mounted) {
        _loadError = 'Could not load report data. Please try again.';
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _processData(
    List<StockTransaction> txs,
    List<dynamic> locations, [
    List<StockMovementEntry>? rpcStockEntries,
  ]) {
    if (!mounted) return;
    try {
      _rawTransactions = txs;
      List<StockTransaction> visibleTxs = txs.where((tx) {
        final typeUpper = tx.type.trim().toUpperCase();
        return !tx.isReversed &&
            typeUpper != 'PURCHASE' &&
            !tx.txnId.startsWith('S-17') &&
            !tx.txnId.startsWith('IN_V_');
      }).toList();

      if (_locationFilter != 'ALL') {
        final filterLoc = StockUtils.normalizeLocation(_locationFilter);
        visibleTxs = visibleTxs.where((tx) {
          final rowLoc = StockUtils.normalizeLocation(tx.location);
          final toLoc = StockUtils.normalizeLocation(tx.toLocation ?? '');
          return rowLoc == filterLoc || toLoc == filterLoc;
        }).toList();
      }

      if (rpcStockEntries != null && rpcStockEntries.isNotEmpty) {
        _stockReport = rpcStockEntries;
        _groupedReport =
            ReportCalculators.groupStocksByCategoryAndItem(_stockReport);
      } else {
        _stockReport = ReportCalculators.calculateStockMovement(
            visibleTxs, locations, _startDate, _endDate, _locationFilter);
        _groupedReport =
            ReportCalculators.groupStocksByCategoryAndItem(_stockReport);
      }

      try {
        _deadStockReport = ReportCalculators.calculateDeadStock(
            visibleTxs, locations, _endDate);
      } catch (_) {
        _deadStockReport = [];
      }

      try {
        _dailyMovementReport = ReportCalculators.calculateDailyMovement(
          visibleTxs,
          DateTimeRange(start: _startDate, end: _endDate),
          _stockReport,
        );
      } catch (_) {
        _dailyMovementReport = [];
      }

      _recomputeKpis();
      _applySearchFilters();
    } catch (e) {
      debugPrint('[ReportsDashboardScreen] process data error: $e');
    }
  }

  void _recomputeKpis() {
    _kpiTotalStockMT =
        _stockReport.fold(0.0, (sum, item) => sum + item.closing);
    _kpiInwardMT =
        _stockReport.fold(0.0, (sum, item) => sum + item.inQty);
    _kpiOutwardMT =
        _stockReport.fold(0.0, (sum, item) => sum + item.outQty);

    // Synchronize top Alerts KPI with low stock count matching locationFilter
    final lowStockForLocation = ReportCalculators.calculateLowStock(
      inventory: DataRepository.inventoryListNotifier.value,
      locationFilter: _locationFilter,
    );
    _kpiCriticalAlertsCount = lowStockForLocation.length;

    // Expand all categories by default for high visual density
    _expandedMovementCategories.clear();
    _expandedMovementCategories.addAll(_groupedReport.keys);
  }

  void _applySearchFilters() {
    final query = _searchQuery.toLowerCase().trim();

    // Stock Movement Filtering
    _filteredStockReport = _stockReport.where((e) {
      if (query.isEmpty) return true;
      final matchName = e.item.toLowerCase().contains(query);
      final matchCat = e.category.toLowerCase().contains(query);
      final matchSize =
          e.sizes.any((s) => s.label.toLowerCase().contains(query));
      return matchName || matchCat || matchSize;
    }).toList();

    _filteredGroupedReport =
        ReportCalculators.groupStocksByCategoryAndItem(_filteredStockReport);

    // Low Stock Filtering
    _filteredLowStock = ReportCalculators.calculateLowStock(
      inventory: DataRepository.inventoryListNotifier.value,
      locationFilter: _locationFilter,
      searchQuery: query,
    );

    // Auto-expand categories containing matching sizes when search query is entered
    if (query.isNotEmpty) {
      for (final item in _filteredLowStock) {
        final cat = DataRepository.canonicalizeCategory(
            item.category.isNotEmpty ? item.category : item.itemName);
        _expandedLowStockCategories.add(cat);
      }
    }

    // Non-Moving Filtering
    _filteredDeadStock = _deadStockReport.where((e) {
      if (query.isEmpty) return true;
      return e.itemName.toLowerCase().contains(query) ||
          e.category.toLowerCase().contains(query) ||
          e.size.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) {
        int catComp = ItemOrderUtil.compare(a.category, b.category);
        if (catComp != 0) return catComp;
        return a.itemName.compareTo(b.itemName);
      });

    // Daily Movement Filtering
    _filteredDailyMovement = _dailyMovementReport.where((e) {
      if (query.isEmpty) return true;
      return e.itemName.toLowerCase().contains(query) ||
          e.category.toLowerCase().contains(query) ||
          e.size.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) {
        int catComp = ItemOrderUtil.compare(a.category, b.category);
        if (catComp != 0) return catComp;
        return SortingUtils.compareSizes(a.size, b.size);
      });
  }

  // ───────────────────────────────────────────────────────────────────────────
  // EXPORT HANDLERS (PDF & CSV)
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> _handleExportPdf() async {
    if (_isPdfExporting) return;
    setState(() => _isPdfExporting = true);

    try {
      if (_activeTabId == 'movement') {
        if (_filteredStockReport.isEmpty) {
          MotionToast.show(context, 'No stock movement data to export',
              isError: true);
          return;
        }
        final bytes = await PdfReportService.generateMovementReport(
          startDate: _startDate,
          endDate: _endDate,
          location: _locationFilter,
          entries: _filteredStockReport,
          isDetailed: _isDetailedView,
        );
        final filename =
            'MSM_Stock_Movement_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';
        await _saveAndSharePdf(bytes, filename, 'MSM Stock Movement Report');
      } else if (_activeTabId == 'today') {
        if (_filteredDailyMovement.isEmpty) {
          MotionToast.show(context, "No today's summary data to export",
              isError: true);
          return;
        }
        final bytes = await PdfReportService.generateDailySummaryPdf(
          date: _startDate,
          entries: _filteredDailyMovement,
          selectedMode: _todaySummaryTabMode,
          isOutward: _todaySummaryFlowMode == 'Outward',
          flowMode: _todaySummaryFlowMode,
          startDate: _startDate,
          endDate: _endDate,
          location: _locationFilter,
          activeOnly: showActiveOnly,
        );
        final isDetailed = _todaySummaryTabMode == 'Detailed';
        final filename = isDetailed
            ? 'MSM_Daily_Movement_Detailed_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf'
            : 'MSM_Daily_Summary_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';
        await _saveAndSharePdf(
            bytes,
            filename,
            isDetailed
                ? 'MSM Detailed Stock Movement Report'
                : 'MSM Daily Summary Report');
      } else if (_activeTabId == 'low') {
        if (_filteredLowStock.isEmpty) {
          MotionToast.show(context, 'No low stock data to export',
              isError: true);
          return;
        }
        final bytes = await PdfReportService.generateCombinedLowStockPdf(
          entries: _filteredLowStock,
          location: _locationFilter,
          isDetailed: _isDetailedView,
          startDate: _startDate,
          endDate: _endDate,
        );
        final filename =
            'MSM_Low_Stock_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';
        await _saveAndSharePdf(bytes, filename, 'MSM Low Stock Report');
      } else if (_activeTabId == 'nonmoving') {
        if (_filteredDeadStock.isEmpty) {
          MotionToast.show(context, 'No non-moving stock data to export',
              isError: true);
          return;
        }
        final bytes = await PdfReportService.generateCombinedDeadStockPdf(
          entries: _filteredDeadStock,
          location: _locationFilter,
          isDetailed: _isDetailedView,
          startDate: _startDate,
          endDate: _endDate,
        );
        final filename =
            'MSM_Non_Moving_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';
        await _saveAndSharePdf(bytes, filename, 'MSM Non-Moving Stock Report');
      } else if (_activeTabId == 'ledger') {
        final allTxs = DataRepository.allTransactionsNotifier.value;
        final filterLoc = StockUtils.normalizeLocation(_locationFilter);
        final filteredTxs = allTxs.where((tx) {
          if (tx.isReversed) return false;
          if (filterLoc != 'ALL') {
            final txLoc = StockUtils.normalizeLocation(tx.location);
            final toLoc = StockUtils.normalizeLocation(tx.toLocation ?? '');
            if (txLoc != filterLoc && toLoc != filterLoc) {
              return false;
            }
          }
          final txDate =
              DateTime(tx.dateTime.year, tx.dateTime.month, tx.dateTime.day);
          final filterStart =
              DateTime(_startDate.year, _startDate.month, _startDate.day);
          final filterEnd =
              DateTime(_endDate.year, _endDate.month, _endDate.day);

          if (!((txDate.isAtSameMomentAs(filterStart) ||
                  txDate.isAfter(filterStart)) &&
              (txDate.isAtSameMomentAs(filterEnd) ||
                  txDate.isBefore(filterEnd)))) {
            return false;
          }
          return true;
        }).toList();

        if (filteredTxs.isEmpty) {
          MotionToast.show(context, 'No transactions to export', isError: true);
          return;
        }

        await PdfReportService.generateStockLedgerReport(
          transactions: filteredTxs,
          currentDate: DateTime.now(),
          startDate: _startDate,
          endDate: _endDate,
        );
        return;
      } else if (_activeTabId == 'loading') {
        final loadingResult = _computeLoadingResult();
        if (loadingResult.lines.isEmpty) {
          MotionToast.show(context, 'No loading & labour data to export',
              isError: true);
          return;
        }
        final bytes = await PdfReportService.generateLoadingReportPdf(
          result: loadingResult,
          startDate: _startDate,
          endDate: _endDate,
          location: _locationFilter,
          movementFilter: _loadingFlowMode,
          isDetailed: _loadingDetailedView,
        );
        final fromStr = DateFormat('yyyyMMdd').format(_startDate);
        final toStr = DateFormat('yyyyMMdd').format(_endDate);
        final filename = 'MSM_Loading_Report_${fromStr}_$toStr.pdf';
        await _saveAndSharePdf(
            bytes, filename, 'MSM Loading & Labour Report');
      }
    } catch (e, st) {
      debugPrint('[ReportsDashboardScreen] PDF Export error: $e');
      debugPrint('[ReportsDashboardScreen] stackTrace: $st');
      if (mounted) {
        MotionToast.show(context, 'Failed to export PDF: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isPdfExporting = false);
      }
    }
  }

  Future<void> _handleExportCsv() async {
    if (_isCsvExporting) return;
    setState(() => _isCsvExporting = true);

    try {
      if (_activeTabId == 'movement') {
        if (_filteredStockReport.isEmpty) {
          MotionToast.show(context, 'No data to export to CSV', isError: true);
          return;
        }
        await CsvReportService.exportStockMovementCsv(
          startDate: _startDate,
          endDate: _endDate,
          location: _locationFilter,
          entries: _filteredStockReport,
        );
      } else if (_activeTabId == 'today') {
        if (_filteredDailyMovement.isEmpty) {
          MotionToast.show(context, 'No data to export to CSV', isError: true);
          return;
        }
        await CsvReportService.exportTodaySummaryCsv(
          flowMode: _todaySummaryFlowMode,
          entries: _filteredDailyMovement,
          location: _locationFilter,
        );
      } else if (_activeTabId == 'low') {
        if (_filteredLowStock.isEmpty) {
          MotionToast.show(context, 'No data to export to CSV', isError: true);
          return;
        }
        await CsvReportService.exportLowStockCsv(
          items: _filteredLowStock,
          location: _locationFilter,
        );
      } else if (_activeTabId == 'nonmoving') {
        if (_filteredDeadStock.isEmpty) {
          MotionToast.show(context, 'No data to export to CSV', isError: true);
          return;
        }
        await CsvReportService.exportDeadStockCsv(
          entries: _filteredDeadStock,
          location: _locationFilter,
        );
      } else if (_activeTabId == 'ledger') {
        final allTxs = DataRepository.allTransactionsNotifier.value;
        await CsvReportService.exportStockLedgerCsv(
          transactions: allTxs,
          location: _locationFilter,
        );
      }
      if (mounted) {
        MotionToast.show(context, 'CSV Exported successfully!');
      }
    } catch (e, st) {
      debugPrint('[ReportsDashboardScreen] CSV Export error: $e');
      debugPrint('[ReportsDashboardScreen] stackTrace: $st');
      if (mounted) {
        MotionToast.show(context, 'Failed to export CSV: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isCsvExporting = false);
      }
    }
  }

  Future<void> _exportCategoryPdf(
      String category, Map<String, List<StockMovementEntry>> items) async {
    if (_categoryDownloading[category] == true) return;
    setState(() => _categoryDownloading[category] = true);

    try {
      final double total =
          items.values.expand((x) => x).fold(0.0, (s, e) => s + e.closing);

      final bytes = await PdfReportService.generateCategoryMovementPdf(
        categoryName: category,
        startDate: _startDate,
        endDate: _endDate,
        location: _locationFilter,
        items: items,
        totalClosing: total,
        isDetailed: _isDetailedView,
      );

      final safeName =
          category.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
      final filename =
          '${safeName}_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';

      await _saveAndSharePdf(bytes, filename, 'MSM $category Report');
    } catch (e, st) {
      debugPrint('[ReportsDashboardScreen] category PDF error: $e');
      debugPrint('[ReportsDashboardScreen] stackTrace: $st');
      if (mounted) {
        MotionToast.show(context, 'Failed to export $category report',
            isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _categoryDownloading[category] = false);
      }
    }
  }

  Future<void> _exportCategoryDailySummaryPdf(String category) async {
    if (_categoryDownloading[category] == true) return;
    setState(() => _categoryDownloading[category] = true);

    try {
      final catEntries = _filteredDailyMovement.where((e) {
        final rawCat = e.itemName.isNotEmpty
            ? e.itemName
            : (e.category.isNotEmpty ? e.category : 'Other');
        return DataRepository.canonicalizeCategory(rawCat).toLowerCase() ==
            category.toLowerCase();
      }).toList();

      if (catEntries.isEmpty) {
        MotionToast.show(context, 'No data to export for $category', isError: true);
        return;
      }

      final bytes = await PdfReportService.generateDailySummaryPdf(
        date: _startDate,
        entries: catEntries,
        selectedMode: 'Detailed',
        isOutward: _todaySummaryFlowMode == 'Outward',
        flowMode: _todaySummaryFlowMode,
        startDate: _startDate,
        endDate: _endDate,
        location: _locationFilter,
        activeOnly: showActiveOnly,
      );

      final safeName = category.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
      final filename = 'MSM_${safeName}_daily_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';
      await _saveAndSharePdf(bytes, filename, 'MSM $category Daily Summary Report');
    } catch (e, st) {
      debugPrint('[ReportsDashboardScreen] category daily PDF error: $e');
      debugPrint('[ReportsDashboardScreen] stackTrace: $st');
      if (mounted) {
        MotionToast.show(context, 'Failed to export $category report', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _categoryDownloading[category] = false);
      }
    }
  }

  Future<void> _exportCategoryLowStockPdf(
      String category, List<ItemVariant> items) async {
    if (_categoryDownloading[category] == true) return;
    setState(() => _categoryDownloading[category] = true);

    try {
      final bytes = await PdfReportService.generateCombinedLowStockPdf(
        entries: items,
        location: _locationFilter,
        isDetailed: true,
        startDate: _startDate,
        endDate: _endDate,
      );

      final safeName =
          category.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
      final filename =
          'MSM_${safeName}_low_stock_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf';

      await _saveAndSharePdf(bytes, filename, 'MSM $category Low Stock Report');
    } catch (e, st) {
      debugPrint('[ReportsDashboardScreen] category low stock PDF error: $e');
      debugPrint('[ReportsDashboardScreen] stackTrace: $st');
      if (mounted) {
        MotionToast.show(context, 'Failed to export $category report',
            isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _categoryDownloading[category] = false);
      }
    }
  }

  Future<void> _saveAndSharePdf(
      Uint8List bytes, String filename, String shareText) async {
    if (kIsWeb) {
      download_helper.downloadFile(bytes, filename);
    } else {
      final directory = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/$filename');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: shareText);
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // UI BUILD
  // ───────────────────────────────────────────────────────────────────────────

  LoadingLabourResult _computeLoadingResult() {
    return LoadingLabourCalculator.calculate(
      _rawTransactions,
      startDate: _startDate,
      endDate: _endDate,
      locationFilter: _locationFilter,
      movementFilter: _loadingFlowMode,
      searchQuery: _searchQuery,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isWide = MediaQuery.of(context).size.width > 760;
    final LoadingLabourResult? loadingResult =
        _activeTabId == 'loading' ? _computeLoadingResult() : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC), // Slate 50
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded,
              color: Color(0xFF0F172A), size: 22),
          tooltip: 'Back to Dashboard',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushReplacementNamed('/home');
            }
          },
        ),
        title: const Text(
          "Stock & Inventory Reports",
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: -0.2,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: const Border(
          bottom: BorderSide(
            color: Color(0xFFE2E8F0),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded,
                color: Color(0xFF0F172A), size: 20),
            tooltip: "Refresh Reports",
            onPressed: () => _loadReports(forceRefresh: true),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 20 : 12, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Compact Metric Ribbon (wraps cleanly across widths)
                  if (_activeTabId == 'loading' && loadingResult != null)
                    StockReportsKpiBanner.loadingLabour(result: loadingResult)
                  else
                    StockReportsKpiBanner(
                      totalStockMT: _kpiTotalStockMT,
                      inwardMT: _kpiInwardMT,
                      outwardMT: _kpiOutwardMT,
                      criticalAlertsCount: _kpiCriticalAlertsCount,
                      locationLabel: _locationFilter == 'ALL'
                          ? 'All Locations'
                          : (_locationFilter == 'YARD'
                              ? 'Yard Stock'
                              : 'Factory Stock'),
                      dateRangeLabel: _selectedDatePreset == 'Custom'
                          ? '${DateFormat('dd MMM').format(_startDate)} - ${DateFormat('dd MMM').format(_endDate)}'
                          : _selectedDatePreset,
                      onTotalStockTap: () => _onTabSelected('movement'),
                      onInwardTap: () {
                        setState(() {
                          _todaySummaryFlowMode = 'Inward';
                          _onTabSelected('today');
                        });
                      },
                      onOutwardTap: () {
                        setState(() {
                          _todaySummaryFlowMode = 'Outward';
                          _onTabSelected('today');
                        });
                      },
                      onAlertsTap: () => _onTabSelected('low'),
                    ),
                  const SizedBox(height: 10),

                  // 2. Sub-Report Tab Switcher Bar
                  ReportsSubTabBar(
                    activeTabId: _activeTabId,
                    tabs: _availableTabs,
                    onTabSelected: _onTabSelected,
                  ),
                  const SizedBox(height: 10),

                  // 3. Compact Export Toolbar
                  ReportsExportToolbar(
                    startDate: _startDate,
                    endDate: _endDate,
                    selectedDatePreset: _selectedDatePreset,
                    locationFilter: _locationFilter,
                    searchController: _searchController,
                    onSearch: _onSearchChanged,
                    onDateRangeTap: _selectCustomDateRange,
                    onPresetSelected: _onDatePresetSelected,
                    onLocationChanged: (val) {
                      if (val != null) {
                        setState(() => _locationFilter = val);
                        _loadReports();
                      }
                    },
                    onRefresh: () => _loadReports(forceRefresh: true),
                    onExportPdf: _handleExportPdf,
                    onExportCsv: _handleExportCsv,
                    isPdfLoading: _isPdfExporting,
                    isCsvLoading: _isCsvExporting,
                    showViewToggle: _activeTabId == 'movement' ||
                        _activeTabId == 'low' ||
                        _activeTabId == 'today' ||
                        _activeTabId == 'loading',
                    isDetailedView: _activeTabId == 'today'
                        ? _todaySummaryTabMode == 'Detailed'
                        : (_activeTabId == 'loading'
                            ? _loadingDetailedView
                            : _isDetailedView),
                    onViewToggle: (val) {
                      setState(() {
                        _isDetailedView = val;
                        if (_activeTabId == 'today') {
                          _todaySummaryTabMode = val ? 'Detailed' : 'Summary';
                        } else if (_activeTabId == 'loading') {
                          _loadingDetailedView = val;
                        } else if (_activeTabId == 'low') {
                          if (val) {
                            final cats = _filteredLowStock
                                .map((e) => DataRepository.canonicalizeCategory(
                                    e.category.isNotEmpty
                                        ? e.category
                                        : e.itemName))
                                .toSet();
                            _expandedLowStockCategories.addAll(cats);
                          } else {
                            _expandedLowStockCategories.clear();
                          }
                        }
                      });
                    },
                    todayTabMode: _todaySummaryTabMode,
                    onTodayTabModeChanged: (val) {
                      setState(() {
                        _todaySummaryTabMode = val;
                        _isDetailedView = val == 'Detailed';
                      });
                    },
                    todayFlowMode: _todaySummaryFlowMode,
                    onTodayFlowModeChanged: (val) =>
                        setState(() => _todaySummaryFlowMode = val),
                    loadingFlowMode: _loadingFlowMode,
                    onLoadingFlowModeChanged: (val) =>
                        setState(() => _loadingFlowMode = val),
                    activeOnly: showActiveOnly,
                    activeTabId: _activeTabId,
                  ),
                  const SizedBox(height: 10),

                  // Main Sub-Report Body
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFFD32F2F),
                            ),
                          )
                        : _buildActiveTabContent(loadingResult),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabContent([LoadingLabourResult? loadingResult]) {
    switch (_activeTabId) {
      case 'today':
        return TodaySummaryTab(
          isLoading: _isLoading,
          filteredDailyMovement: _filteredDailyMovement,
          selectedTab: _todaySummaryTabMode,
          selectedFlow: _todaySummaryFlowMode,
          dateRangeLabel: _selectedDatePreset.toLowerCase(),
          emptyState: _buildEmptyState(
            title: 'No movements for ${_selectedDatePreset.toLowerCase()}',
            subtitle: 'No stock movements recorded in this period',
          ),
          onTabChanged: (tab) {
            setState(() {
              _todaySummaryTabMode = tab;
              _isDetailedView = tab == 'Detailed';
            });
          },
          onFlowChanged: (flow) {
            setState(() => _todaySummaryFlowMode = flow);
          },
          onExportCategoryPdf: _exportCategoryDailySummaryPdf,
          onExportPdf: _handleExportPdf,
          isPdfLoading: _isPdfExporting,
          categoryDownloading: _categoryDownloading,
          activeOnly: showActiveOnly,
        );

      case 'movement':
        return EnterpriseStockMovementTable(
          groupedReport: _filteredGroupedReport,
          isDetailed: _isDetailedView,
          expandedCategories: _expandedMovementCategories,
          onCategoryToggle: (cat) {
            setState(() {
              if (_expandedMovementCategories.contains(cat)) {
                _expandedMovementCategories.remove(cat);
              } else {
                _expandedMovementCategories.add(cat);
              }
            });
          },
          onExportCategoryPdf: _exportCategoryPdf,
          onExportPdf: _handleExportPdf,
          isPdfLoading: _isPdfExporting,
          categoryDownloading: _categoryDownloading,
          locationFilter: _locationFilter,
          activeOnly: showActiveOnly,
          emptyState: _buildEmptyState(
            title: 'No stock movement records',
            subtitle: 'No transactions found for the selected period & location',
          ),
        );

      case 'ledger':
        return StockLedgerScreen(
          isLoading: _isLoading,
          isDesktop: false,
          searchQuery: _searchQuery,
          startDate: _startDate,
          endDate: _endDate,
          locationFilter: _locationFilter,
        );

      case 'low':
        return _buildLowStockContent();

      case 'nonmoving':
        return _buildNonMovingContent();

      case 'loading':
        return LoadingLabourTab(
          isLoading: _isLoading,
          errorMessage: _loadError,
          onRetry: () => _loadReports(forceRefresh: true),
          result: loadingResult ?? _computeLoadingResult(),
          isDetailed: _loadingDetailedView,
          movementFilter: _loadingFlowMode,
          onExportPdf: _handleExportPdf,
          isPdfLoading: _isPdfExporting,
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildLowStockContent() {
    if (_filteredLowStock.isEmpty) {
      return _buildEmptyState(
        title: 'All items well stocked',
        subtitle: 'No items currently below safety threshold levels',
      );
    }

    final double totalLowStock = _filteredLowStock.fold(
      0.0,
      (sum, item) => sum + item.currentStockMT,
    );

    return Column(
      children: [
        Expanded(
          child: EnterpriseLowStockTable(
            items: _filteredLowStock,
            isDetailed: _isDetailedView,
            expandedCategories: _expandedLowStockCategories,
            onCategoryToggle: (cat) {
              setState(() {
                if (_expandedLowStockCategories.contains(cat)) {
                  _expandedLowStockCategories.remove(cat);
                } else {
                  _expandedLowStockCategories.add(cat);
                }
              });
            },
            onExportCategoryPdf: _exportCategoryLowStockPdf,
            onExportPdf: _handleExportPdf,
            isPdfLoading: _isPdfExporting,
            categoryDownloading: _categoryDownloading,
            locationFilter: _locationFilter,
            emptyState: _buildEmptyState(
              title: 'All items well stocked',
              subtitle: 'No items currently below safety threshold levels',
            ),
          ),
        ),
        ReportBottomActionBar(
          barKey: const Key('low_stock_total_qty_bottom_bar'),
          label: 'Total Low Stock Qty',
          totalQty: totalLowStock,
          onExportPdf: _handleExportPdf,
          isPdfLoading: _isPdfExporting,
          badgeColor: const Color(0xFFFEE2E2),
          badgeTextColor: const Color(0xFFDC2626),
        ),
      ],
    );
  }

  Widget _buildNonMovingContent() {
    if (_filteredDeadStock.isEmpty) {
      return _buildEmptyState(
        title: 'No non-moving stock',
        subtitle: 'All items have active movements in the selected period',
      );
    }

    final double totalNonMoving = _filteredDeadStock.fold(
      0.0,
      (sum, item) => sum + item.currentQty,
    );

    final df = DateFormat('dd MMM yyyy');
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            itemCount: _filteredDeadStock.length,
            itemBuilder: (context, index) {
              final item = _filteredDeadStock[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x04000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.hourglass_empty_rounded,
                        size: 20,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.itemName} - ${item.size}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Category: ${item.category} • Inactive for ${item.daysSinceLastMovement} days',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          if (item.lastMovementDate != null)
                            Text(
                              'Last moved: ${df.format(item.lastMovementDate!)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatDisplayMT(item.currentQty),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: isNegativeDisplayMT(item.currentQty)
                                ? const Color(0xFFDC2626)
                                : const Color(0xFF0F172A),
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Balance',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        ReportBottomActionBar(
          barKey: const Key('non_moving_total_qty_bottom_bar'),
          label: 'Total Non-Moving Qty',
          totalQty: totalNonMoving,
          onExportPdf: _handleExportPdf,
          isPdfLoading: _isPdfExporting,
          badgeColor: const Color(0xFFFEF3C7),
          badgeTextColor: const Color(0xFFD97706),
        ),
      ],
    );
  }

  Widget _buildEmptyState({
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.analytics_outlined,
                size: 48,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
