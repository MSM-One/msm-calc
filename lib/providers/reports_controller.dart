import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/app_permissions.dart';
import '../models/report_models.dart';
import '../models/stock_models.dart';
import '../services/access_guard.dart';
import '../services/csv_report_service.dart';
import '../services/data_repository.dart';
import '../services/loading_labour_calculator.dart';
import '../services/pdf_report_service.dart';
import '../services/report_calculators.dart';
import '../services/stock_notifier.dart';
import '../services/supabase_realtime_service.dart';
import '../utils/file_download_helper.dart' as download_helper;
import '../utils/item_order_util.dart';
import '../utils/report_filename.dart';
import '../utils/sorting_utils.dart';
import '../widgets/motion_toast.dart';
import '../widgets/reports/report_styles.dart';
import '../widgets/reports/reports_sub_tab_bar.dart';

/// Shared state controller for Stock & Inventory Reports.
///
/// Created once above `LayoutBuilder` via `ChangeNotifierProvider` so layout
/// transitions (< 960px mobile vs >= 960px desktop/web) preserve filters,
/// expanded categories, and scroll positions without refetching or resubscribing.
class ReportsController extends ChangeNotifier {
  ReportsController({
    String? initialTabId,
    bool autoLoad = true,
  }) {
    _activeTabId = initialTabId ?? 'today';
    if (_activeTabId == 'ledger') {
      final now = DateTime.now();
      _selectedDatePreset = 'This Month';
      _startDate = DateTime(now.year, now.month, 1);
      _endDate = DateTime(now.year, now.month, now.day);
    }

    _initTabs();
    stockRefreshNotifier.addListener(_onStockDataChanged);
    _syncSubscription = SupabaseRealtimeService.instance.syncStream.listen((_) {
      _scheduleCoalescedRefresh();
    });

    if (autoLoad) {
      loadReports();
    }
  }

  // Lifecycle & Coalescing Guards
  bool _isDisposed = false;
  Timer? _refreshCoalesceTimer;
  Timer? _searchDebounce;
  StreamSubscription<RealtimeSyncEvent>? _syncSubscription;
  int _loadRequestId = 0;

  /// Test-only counter incremented when loading labour PDF generation finishes.
  @visibleForTesting
  static int debugLoadingPdfExportCount = 0;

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
  final TextEditingController searchController = TextEditingController();

  // View Modes
  bool _isDetailedView = false;
  String _todaySummaryTabMode = 'Detailed';
  String _todaySummaryFlowMode = 'Net Qty';
  String _loadingFlowMode = 'All';
  bool _loadingDetailedView = false;
  bool _hideZeroRows = true;
  String? _loadError;
  int _ledgerRefreshTrigger = 0;
  bool _loadedMovementRpcForFilter = false;
  bool _loadedTxForFilter = false;
  final bool showActiveOnly = true;

  // Persistent Expansion Sets
  final Set<String> expandedMovementCategories = {};
  final Set<String> expandedDesktopMovementSummaryCategories = {};
  final Set<String> collapsedDesktopMovementDetailedCategories = {};
  final Set<String> expandedLowStockCategories = {};
  final Set<String> expandedSummaryCategories = {};
  final Set<String> collapsedDetailedSummaryCategories = {};

  // Embedded Stock Ledger Totals (reported by StockLedgerScreen)
  double _ledgerClosingTotal = 0.0;
  int _ledgerSkuCount = 0;
  int _ledgerCategoryCount = 0;
  bool _ledgerHasData = false;

  // Data Loading & Exports
  bool _isLoading = false;
  bool _isPdfExporting = false;
  bool _isCsvExporting = false;
  final Map<String, bool> categoryDownloading = {};

  // Raw & Filtered Datasets
  List<StockTransaction> _rawTransactions = [];
  List<StockMovementEntry> _stockReport = [];
  Map<String, Map<String, List<StockMovementEntry>>> _groupedReport = {};
  List<DeadStockEntry> _deadStockReport = [];
  List<DailyMovementEntry> _dailyMovementReport = [];

  List<StockMovementEntry> _filteredStockReport = [];
  Map<String, Map<String, List<StockMovementEntry>>> _filteredGroupedReport =
      {};
  List<ItemVariant> _filteredLowStock = [];
  List<DeadStockEntry> _filteredDeadStock = [];
  List<DailyMovementEntry> _filteredDailyMovement = [];

  // Getters
  String get activeTabId => _activeTabId;
  List<ReportSubTabItem> get availableTabs => _availableTabs;
  DateTime get startDate => _startDate;
  DateTime get endDate => _endDate;
  String get selectedDatePreset => _selectedDatePreset;
  String get locationFilter => _locationFilter;
  String get searchQuery => _searchQuery;

  bool get isDetailedView => _isDetailedView;
  String get todaySummaryTabMode => _todaySummaryTabMode;
  String get todaySummaryFlowMode => _todaySummaryFlowMode;
  String get loadingFlowMode => _loadingFlowMode;
  bool get loadingDetailedView => _loadingDetailedView;
  bool get hideZeroRows => _hideZeroRows;
  String? get loadError => _loadError;
  int get ledgerRefreshTrigger => _ledgerRefreshTrigger;
  double get ledgerClosingTotal => _ledgerClosingTotal;
  int get ledgerSkuCount => _ledgerSkuCount;
  int get ledgerCategoryCount => _ledgerCategoryCount;
  bool get ledgerHasData => _ledgerHasData;

  bool get isLoading => _isLoading;
  bool get isPdfExporting => _isPdfExporting;
  bool get isCsvExporting => _isCsvExporting;

  List<StockTransaction> get rawTransactions => _rawTransactions;
  List<StockMovementEntry> get filteredStockReport => _filteredStockReport;
  Map<String, Map<String, List<StockMovementEntry>>>
      get filteredGroupedReport => _filteredGroupedReport;
  List<ItemVariant> get filteredLowStock => _filteredLowStock;
  List<DeadStockEntry> get filteredDeadStock => _filteredDeadStock;
  List<DailyMovementEntry> get filteredDailyMovement => _filteredDailyMovement;

  double get totalNonMovingQty =>
      _filteredDeadStock.fold(0.0, (sum, item) => sum + item.currentQty);

  bool get showViewToggleForActiveTab =>
      _activeTabId == 'movement' ||
      _activeTabId == 'low' ||
      _activeTabId == 'today' ||
      _activeTabId == 'loading';

  bool get activeTabDetailedMode => _activeTabId == 'today'
      ? _todaySummaryTabMode == 'Detailed'
      : (_activeTabId == 'loading' ? _loadingDetailedView : _isDetailedView);

  bool get showHideZeroOptionForActiveTab =>
      _activeTabId == 'today' &&
      _todaySummaryFlowMode.toLowerCase().trim() == 'net qty';

  bool get showDateFilterForActiveTab => _activeTabId != 'low';

  bool get supportsCsvForActiveTab => _activeTabId != 'loading';

  int get activeFilterCount {
    int count = 0;
    if (_locationFilter.toUpperCase() != 'ALL') count++;
    final String defaultPreset =
        _activeTabId == 'ledger' ? 'This Month' : 'Today';
    if (showDateFilterForActiveTab && _selectedDatePreset != defaultPreset) {
      count++;
    }
    if (showViewToggleForActiveTab && activeTabDetailedMode) count++;
    if (showHideZeroOptionForActiveTab && !_hideZeroRows) count++;
    return count;
  }

  String get locationDisplayLabel {
    switch (_locationFilter.toUpperCase()) {
      case 'YARD':
        return 'Yard';
      case 'FACTORY':
        return 'Factory';
      default:
        return 'All Locations';
    }
  }

  String get formattedDateLabel => formatReportDateLabel(
        startDate: _startDate,
        endDate: _endDate,
        selectedPreset: _selectedDatePreset,
      );

  static String formatReportDateLabel({
    required DateTime startDate,
    required DateTime endDate,
    required String selectedPreset,
  }) {
    final bool sameDay = startDate.year == endDate.year &&
        startDate.month == endDate.month &&
        startDate.day == endDate.day;
    if (sameDay) {
      final dateStr = DateFormat('d MMM yyyy').format(startDate);
      if (selectedPreset == 'Today') return 'Today, $dateStr';
      if (selectedPreset == 'Yesterday') return 'Yesterday, $dateStr';
      return dateStr;
    }
    final startFmt = DateFormat('d MMM').format(startDate);
    final endFmt = DateFormat('d MMM yyyy').format(endDate);
    if (startDate.year != endDate.year) {
      return '${DateFormat('d MMM yyyy').format(startDate)} – $endFmt';
    }
    return '$startFmt – $endFmt';
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  void _onStockDataChanged() {
    _scheduleCoalescedRefresh();
  }

  /// Coalesces rapid bursts from `stockRefreshNotifier` and `syncStream`
  /// so a single stock change triggers one backend refresh.
  void _scheduleCoalescedRefresh() {
    if (_isDisposed) return;
    _refreshCoalesceTimer?.cancel();
    _refreshCoalesceTimer = Timer(const Duration(milliseconds: 250), () {
      if (_isDisposed) return;
      loadReports(forceRefresh: true);
    });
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

  void selectTab(String tabId) {
    if (_activeTabId == tabId) return;
    bool triggeredPresetReload = false;
    _activeTabId = tabId;

    if (tabId == 'today' &&
        (_selectedDatePreset == 'This Week' ||
            _selectedDatePreset == 'This Month' ||
            _selectedDatePreset == 'Last Month')) {
      triggeredPresetReload = true;
      selectDatePreset('Today');
    } else if (tabId == 'ledger' &&
        (_selectedDatePreset == 'Today' ||
            _selectedDatePreset == 'Yesterday' ||
            _selectedDatePreset == 'This Week')) {
      triggeredPresetReload = true;
      selectDatePreset('This Month');
    } else {
      _safeNotify();
    }

    if (!triggeredPresetReload &&
        (((tabId == 'today' || tabId == 'movement') &&
                !_loadedMovementRpcForFilter) ||
            ((tabId == 'today' ||
                    tabId == 'movement' ||
                    tabId == 'nonmoving' ||
                    tabId == 'loading') &&
                !_loadedTxForFilter))) {
      loadReports();
    }
  }

  void onSearchChanged(String query) {
    if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (_isDisposed) return;
      _searchQuery = query;
      _applySearchFilters();
      _safeNotify();
    });
  }

  void clearSearch() {
    searchController.clear();
    _searchDebounce?.cancel();
    if (_searchQuery.isNotEmpty) {
      _searchQuery = '';
      _applySearchFilters();
      _safeNotify();
    }
  }

  void selectLocation(String? val) {
    if (val == null || val == _locationFilter) return;
    _locationFilter = val;
    _loadedMovementRpcForFilter = false;
    _loadedTxForFilter = false;
    _safeNotify();
    if (_activeTabId != 'ledger') {
      loadReports();
    }
  }

  void selectDatePreset(String preset, {BuildContext? customPickerContext}) {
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
      if (customPickerContext != null) {
        selectCustomDateRange(customPickerContext);
      }
      return;
    }

    _selectedDatePreset = preset;
    _startDate = start;
    _endDate = end;
    _loadedMovementRpcForFilter = false;
    _loadedTxForFilter = false;
    _safeNotify();

    if (_activeTabId != 'ledger') {
      loadReports();
    }
  }

  Future<void> selectCustomDateRange(BuildContext context) async {
    final DateTimeRange? picked = await pickCustomDateRange(context);
    if (picked != null && !_isDisposed) {
      setCustomDateRange(picked);
    }
  }

  Future<DateTimeRange?> pickCustomDateRange(
    BuildContext context, {
    DateTimeRange? initialRange,
  }) async {
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final DateTimeRange fallbackRange =
        (_endDate.isBefore(todayEnd) || _endDate.isAtSameMomentAs(todayEnd))
            ? DateTimeRange(start: _startDate, end: _endDate)
            : DateTimeRange(
                start: now.subtract(const Duration(days: 7)),
                end: now,
              );

    return showDateRangePicker(
      context: context,
      initialDateRange: initialRange ?? fallbackRange,
      firstDate: DateTime(2020),
      lastDate: todayEnd,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: ReportStyles.activeControl,
              onPrimary: Colors.white,
              onSurface: ReportStyles.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
  }

  void setCustomDateRange(DateTimeRange picked) {
    _selectedDatePreset = 'Custom';
    _startDate = picked.start;
    _endDate = DateTime(
      picked.end.year,
      picked.end.month,
      picked.end.day,
      23,
      59,
      59,
    );
    _loadedMovementRpcForFilter = false;
    _loadedTxForFilter = false;
    _safeNotify();
    if (_activeTabId != 'ledger') {
      loadReports();
    }
  }

  void setViewDetailed(bool detailed) {
    _isDetailedView = detailed;
    if (_activeTabId == 'today') {
      _todaySummaryTabMode = detailed ? 'Detailed' : 'Summary';
    } else if (_activeTabId == 'loading') {
      _loadingDetailedView = detailed;
    } else if (_activeTabId == 'low') {
      if (detailed) {
        final cats = _filteredLowStock
            .map((e) => DataRepository.canonicalizeCategory(
                e.category.isNotEmpty ? e.category : e.itemName))
            .toSet();
        expandedLowStockCategories.addAll(cats);
      } else {
        expandedLowStockCategories.clear();
      }
    }
    _safeNotify();
  }

  void setTodayTabMode(String mode) {
    _todaySummaryTabMode = mode;
    _isDetailedView = mode == 'Detailed';
    _safeNotify();
  }

  void setTodayFlowMode(String flow) {
    if (_todaySummaryFlowMode == flow) return;
    _todaySummaryFlowMode = flow;
    _safeNotify();
  }

  void setLoadingFlowMode(String flow) {
    if (_loadingFlowMode == flow) return;
    _loadingFlowMode = flow;
    _safeNotify();
  }

  void setHideZeroRows(bool hideZero) {
    if (_hideZeroRows == hideZero) return;
    _hideZeroRows = hideZero;
    _safeNotify();
  }

  void applyFilters({
    required String location,
    required String datePreset,
    DateTimeRange? customRange,
    bool? isDetailed,
    bool? hideZeroRows,
  }) {
    final bool locChanged = location != _locationFilter;
    final bool dateChanged =
        datePreset != _selectedDatePreset || customRange != null;

    _locationFilter = location;
    if (isDetailed != null) {
      _isDetailedView = isDetailed;
      if (_activeTabId == 'today') {
        _todaySummaryTabMode = isDetailed ? 'Detailed' : 'Summary';
      } else if (_activeTabId == 'loading') {
        _loadingDetailedView = isDetailed;
      } else if (_activeTabId == 'low') {
        if (isDetailed) {
          final cats = _filteredLowStock
              .map((e) => DataRepository.canonicalizeCategory(
                  e.category.isNotEmpty ? e.category : e.itemName))
              .toSet();
          expandedLowStockCategories.addAll(cats);
        } else {
          expandedLowStockCategories.clear();
        }
      }
    }
    if (hideZeroRows != null) {
      _hideZeroRows = hideZeroRows;
    }

    if (customRange != null) {
      _selectedDatePreset = 'Custom';
      _startDate = customRange.start;
      _endDate = DateTime(
        customRange.end.year,
        customRange.end.month,
        customRange.end.day,
        23,
        59,
        59,
      );
      _loadedMovementRpcForFilter = false;
      _loadedTxForFilter = false;
    } else if (datePreset != _selectedDatePreset) {
      selectDatePreset(datePreset);
      return;
    } else if (locChanged) {
      _loadedMovementRpcForFilter = false;
      _loadedTxForFilter = false;
    }

    _safeNotify();
    if ((locChanged || dateChanged) && _activeTabId != 'ledger') {
      loadReports();
    }
  }

  void resetFilters() {
    applyFilters(
      location: 'ALL',
      datePreset: _activeTabId == 'ledger' ? 'This Month' : 'Today',
      isDetailed: showViewToggleForActiveTab ? false : null,
      hideZeroRows: showHideZeroOptionForActiveTab ? true : null,
    );
  }

  void toggleMovementCategory(String cat) {
    if (expandedMovementCategories.contains(cat)) {
      expandedMovementCategories.remove(cat);
    } else {
      expandedMovementCategories.add(cat);
    }
    _safeNotify();
  }

  bool isDesktopMovementCategoryExpanded(String cat) {
    if (_isDetailedView) {
      return !collapsedDesktopMovementDetailedCategories.contains(cat);
    }
    return expandedDesktopMovementSummaryCategories.contains(cat);
  }

  void toggleDesktopMovementCategory(String cat) {
    if (_isDetailedView) {
      if (collapsedDesktopMovementDetailedCategories.contains(cat)) {
        collapsedDesktopMovementDetailedCategories.remove(cat);
      } else {
        collapsedDesktopMovementDetailedCategories.add(cat);
      }
    } else {
      if (expandedDesktopMovementSummaryCategories.contains(cat)) {
        expandedDesktopMovementSummaryCategories.remove(cat);
      } else {
        expandedDesktopMovementSummaryCategories.add(cat);
      }
    }
    _safeNotify();
  }

  @visibleForTesting
  void setLoadErrorForTest(String? error) {
    _loadError = error;
    _isLoading = false;
    _safeNotify();
  }

  void toggleLowStockCategory(String cat) {
    if (expandedLowStockCategories.contains(cat)) {
      expandedLowStockCategories.remove(cat);
    } else {
      expandedLowStockCategories.add(cat);
    }
    _safeNotify();
  }

  void toggleSummaryCategory(String cat) {
    if (expandedSummaryCategories.contains(cat)) {
      expandedSummaryCategories.remove(cat);
    } else {
      expandedSummaryCategories.add(cat);
    }
    _safeNotify();
  }

  void toggleDetailedSummaryCategory(String cat) {
    if (collapsedDetailedSummaryCategories.contains(cat)) {
      collapsedDetailedSummaryCategories.remove(cat);
    } else {
      collapsedDetailedSummaryCategories.add(cat);
    }
    _safeNotify();
  }

  void updateLedgerTotals({
    required double closingTotal,
    required int skuCount,
    required int categoryCount,
  }) {
    if (_isDisposed) return;
    if (_ledgerHasData &&
        (_ledgerClosingTotal - closingTotal).abs() < 0.0001 &&
        _ledgerSkuCount == skuCount &&
        _ledgerCategoryCount == categoryCount) {
      return;
    }
    _ledgerHasData = true;
    _ledgerClosingTotal = closingTotal;
    _ledgerSkuCount = skuCount;
    _ledgerCategoryCount = categoryCount;
    _safeNotify();
  }

  Future<void> loadReports({bool forceRefresh = false}) async {
    if (_isDisposed) return;
    if (_activeTabId == 'ledger') {
      _loadError = null;
      _isLoading = false;
      if (forceRefresh) {
        _ledgerRefreshTrigger++;
      }
      _safeNotify();
      return;
    }
    final int requestId = ++_loadRequestId;
    _isLoading = true;
    _loadError = null;
    _safeNotify();

    try {
      await DataRepository.ensureMasterLookupData();
      if (_isDisposed || requestId != _loadRequestId) return;

      final erpData = await DataRepository.getERPStockAsync(
        null,
        forceRefresh: forceRefresh,
      );
      if (_isDisposed || requestId != _loadRequestId) return;
      final locations = erpData['locations'] as List<dynamic>? ?? [];

      List<StockMovementEntry>? rpcStockEntries;
      if (_activeTabId != 'ledger' &&
          _activeTabId != 'low' &&
          _activeTabId != 'loading') {
        try {
          rpcStockEntries = await DataRepository.fetchStockMovementEntries(
            startDate: _startDate,
            endDate: _endDate,
            location: _locationFilter,
          );
        } catch (e) {
          debugPrint('[ReportsController] rpc movement fetch error: $e');
        }
      }
      if (_isDisposed || requestId != _loadRequestId) return;

      List<StockTransaction> txList = _rawTransactions;
      if (_activeTabId != 'ledger' && _activeTabId != 'low') {
        try {
          txList = await DataRepository.fetchStockMovement(
            startDate: _startDate,
            endDate: _endDate,
            location: _locationFilter,
          );
        } catch (e) {
          debugPrint('[ReportsController] stock movement fetch error: $e');
        }
      }

      if (_isDisposed || requestId != _loadRequestId) return;

      if (_activeTabId != 'ledger' &&
          _activeTabId != 'low' &&
          _activeTabId != 'loading') {
        _loadedMovementRpcForFilter = true;
      }
      if (_activeTabId != 'ledger' && _activeTabId != 'low') {
        _loadedTxForFilter = true;
      }
      if (forceRefresh && _activeTabId == 'ledger') {
        _ledgerRefreshTrigger++;
      }

      _processData(txList, locations, rpcStockEntries);
    } catch (e, st) {
      debugPrint('[ReportsController] load error: $e');
      debugPrint('[ReportsController] stackTrace: $st');
      if (!_isDisposed && requestId == _loadRequestId) {
        _loadError = 'Could not load report data. Please try again.';
      }
    } finally {
      if (!_isDisposed && requestId == _loadRequestId) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  void _processData(
    List<StockTransaction> txs,
    List<dynamic> locations, [
    List<StockMovementEntry>? rpcStockEntries,
  ]) {
    if (_isDisposed) return;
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
      debugPrint('[ReportsController] process data error: $e');
    }
  }

  void _recomputeKpis() {
    expandedMovementCategories.clear();
    expandedMovementCategories.addAll(_groupedReport.keys);
  }

  void _applySearchFilters() {
    final query = _searchQuery.toLowerCase().trim();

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

    _filteredLowStock = ReportCalculators.calculateLowStock(
      inventory: DataRepository.inventoryListNotifier.value,
      locationFilter: _locationFilter,
      searchQuery: query,
    );

    if (query.isNotEmpty) {
      for (final item in _filteredLowStock) {
        final cat = DataRepository.canonicalizeCategory(
            item.category.isNotEmpty ? item.category : item.itemName);
        expandedLowStockCategories.add(cat);
      }
    }

    _filteredDeadStock = _deadStockReport.where((e) {
      if (query.isEmpty) return true;
      return e.itemName.toLowerCase().contains(query) ||
          e.category.toLowerCase().contains(query) ||
          e.size.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) {
        final int catComp = ItemOrderUtil.compare(a.category, b.category);
        if (catComp != 0) return catComp;
        return a.itemName.compareTo(b.itemName);
      });

    _filteredDailyMovement = _dailyMovementReport.where((e) {
      if (query.isEmpty) return true;
      return e.itemName.toLowerCase().contains(query) ||
          e.category.toLowerCase().contains(query) ||
          e.size.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) {
        final int catComp = ItemOrderUtil.compare(a.category, b.category);
        if (catComp != 0) return catComp;
        return SortingUtils.compareSizes(a.size, b.size);
      });
  }

  LoadingLabourResult computeLoadingResult() {
    return LoadingLabourCalculator.calculate(
      _rawTransactions,
      startDate: _startDate,
      endDate: _endDate,
      locationFilter: _locationFilter,
      movementFilter: _loadingFlowMode,
      searchQuery: _searchQuery,
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // EXPORT HANDLERS (PDF & CSV)
  // ───────────────────────────────────────────────────────────────────────────

  String buildPdfFilenameForActiveTab({DateTime? now}) {
    final bool isSnapshotTab = _activeTabId == 'low';
    final DateTime snapshotDate = now ?? DateTime.now();
    final DateTime start = isSnapshotTab ? snapshotDate : _startDate;
    final DateTime end = isSnapshotTab ? snapshotDate : _endDate;
    final String movement = _activeTabId == 'today'
        ? _todaySummaryFlowMode
        : (_activeTabId == 'loading' ? _loadingFlowMode : 'All');
    return ReportFilename.build(
      tabId: _activeTabId,
      startDate: start,
      endDate: end,
      isDetailed: showViewToggleForActiveTab && activeTabDetailedMode,
      location: _locationFilter,
      movement: movement,
      searchQuery: _searchQuery,
    );
  }

  Future<void> handleExportPdf(BuildContext context) async {
    if (_isPdfExporting) return;
    _isPdfExporting = true;
    _safeNotify();

    try {
      if (_activeTabId == 'movement') {
        if (_filteredStockReport.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No stock movement data to export',
                isError: true);
          }
          return;
        }
        final bytes = await PdfReportService.generateMovementReport(
          startDate: _startDate,
          endDate: _endDate,
          location: _locationFilter,
          entries: _filteredStockReport,
          isDetailed: _isDetailedView,
        );
        final filename = buildPdfFilenameForActiveTab();
        await _saveAndSharePdf(bytes, filename, 'MSM Stock Movement Report');
      } else if (_activeTabId == 'today') {
        if (_filteredDailyMovement.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, "No today's summary data to export",
                isError: true);
          }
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
        final filename = buildPdfFilenameForActiveTab();
        await _saveAndSharePdf(
          bytes,
          filename,
          isDetailed
              ? 'MSM Detailed Stock Movement Report'
              : 'MSM Daily Summary Report',
        );
      } else if (_activeTabId == 'low') {
        if (_filteredLowStock.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No low stock data to export',
                isError: true);
          }
          return;
        }
        final bytes = await PdfReportService.generateCombinedLowStockPdf(
          entries: _filteredLowStock,
          location: _locationFilter,
          isDetailed: _isDetailedView,
          startDate: _startDate,
          endDate: _endDate,
        );
        final filename = buildPdfFilenameForActiveTab();
        await _saveAndSharePdf(bytes, filename, 'MSM Low Stock Report');
      } else if (_activeTabId == 'nonmoving') {
        if (_filteredDeadStock.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No non-moving stock data to export',
                isError: true);
          }
          return;
        }
        final bytes = await PdfReportService.generateCombinedDeadStockPdf(
          entries: _filteredDeadStock,
          location: _locationFilter,
          isDetailed: _isDetailedView,
          startDate: _startDate,
          endDate: _endDate,
        );
        final filename = buildPdfFilenameForActiveTab();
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

          return (txDate.isAtSameMomentAs(filterStart) ||
                  txDate.isAfter(filterStart)) &&
              (txDate.isAtSameMomentAs(filterEnd) ||
                  txDate.isBefore(filterEnd));
        }).toList();

        if (filteredTxs.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No transactions to export',
                isError: true);
          }
          return;
        }

        await PdfReportService.generateStockLedgerReport(
          transactions: filteredTxs,
          currentDate: DateTime.now(),
          startDate: _startDate,
          endDate: _endDate,
          filename: buildPdfFilenameForActiveTab(),
        );
        return;
      } else if (_activeTabId == 'loading') {
        final loadingResult = computeLoadingResult();
        if (loadingResult.lines.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No loading & labour data to export',
                isError: true);
          }
          return;
        }
        final bytes = await PdfReportService.generateLoadingReportPdf(
          result: loadingResult,
          startDate: _startDate,
          endDate: _endDate,
          location: _locationFilter,
          movementFilter: _loadingFlowMode,
          isDetailed: _loadingDetailedView,
          searchQuery: _searchQuery,
        );
        debugLoadingPdfExportCount++;
        final filename = buildPdfFilenameForActiveTab();
        await _saveAndSharePdf(bytes, filename, 'MSM Loading & Labour Report');
      }
    } catch (e, st) {
      debugPrint('[ReportsController] PDF Export error: $e');
      debugPrint('[ReportsController] stackTrace: $st');
      if (!_isDisposed && context.mounted) {
        MotionToast.show(context, 'Failed to export PDF: $e', isError: true);
      }
    } finally {
      if (!_isDisposed) {
        _isPdfExporting = false;
        _safeNotify();
      }
    }
  }

  Future<void> handleExportCsv(BuildContext context) async {
    if (_isCsvExporting) return;
    _isCsvExporting = true;
    _safeNotify();

    try {
      if (_activeTabId == 'movement') {
        if (_filteredStockReport.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No data to export to CSV',
                isError: true);
          }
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
          if (context.mounted) {
            MotionToast.show(context, 'No data to export to CSV',
                isError: true);
          }
          return;
        }
        await CsvReportService.exportTodaySummaryCsv(
          flowMode: _todaySummaryFlowMode,
          entries: _filteredDailyMovement,
          location: _locationFilter,
        );
      } else if (_activeTabId == 'low') {
        if (_filteredLowStock.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No data to export to CSV',
                isError: true);
          }
          return;
        }
        await CsvReportService.exportLowStockCsv(
          items: _filteredLowStock,
          location: _locationFilter,
        );
      } else if (_activeTabId == 'nonmoving') {
        if (_filteredDeadStock.isEmpty) {
          if (context.mounted) {
            MotionToast.show(context, 'No data to export to CSV',
                isError: true);
          }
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
      if (!_isDisposed && context.mounted) {
        MotionToast.show(context, 'CSV Exported successfully!');
      }
    } catch (e, st) {
      debugPrint('[ReportsController] CSV Export error: $e');
      debugPrint('[ReportsController] stackTrace: $st');
      if (!_isDisposed && context.mounted) {
        MotionToast.show(context, 'Failed to export CSV: $e', isError: true);
      }
    } finally {
      if (!_isDisposed) {
        _isCsvExporting = false;
        _safeNotify();
      }
    }
  }

  Future<void> exportCategoryPdf(
    BuildContext context,
    String category,
    Map<String, List<StockMovementEntry>> items,
  ) async {
    if (categoryDownloading[category] == true) return;
    categoryDownloading[category] = true;
    _safeNotify();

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

      final filename = ReportFilename.build(
        tabId: 'movement',
        category: category,
        startDate: _startDate,
        endDate: _endDate,
        isDetailed: _isDetailedView,
        location: _locationFilter,
        searchQuery: _searchQuery,
      );

      await _saveAndSharePdf(bytes, filename, 'MSM $category Report');
    } catch (e, st) {
      debugPrint('[ReportsController] category PDF error: $e');
      debugPrint('[ReportsController] stackTrace: $st');
      if (!_isDisposed && context.mounted) {
        MotionToast.show(context, 'Failed to export $category report',
            isError: true);
      }
    } finally {
      if (!_isDisposed) {
        categoryDownloading[category] = false;
        _safeNotify();
      }
    }
  }

  Future<void> exportCategoryDailySummaryPdf(
      BuildContext context, String category) async {
    if (categoryDownloading[category] == true) return;
    categoryDownloading[category] = true;
    _safeNotify();

    try {
      final catEntries = _filteredDailyMovement.where((e) {
        final rawCat = e.itemName.isNotEmpty
            ? e.itemName
            : (e.category.isNotEmpty ? e.category : 'Other');
        return DataRepository.canonicalizeCategory(rawCat).toLowerCase() ==
            category.toLowerCase();
      }).toList();

      if (catEntries.isEmpty) {
        if (context.mounted) {
          MotionToast.show(context, 'No data to export for $category',
              isError: true);
        }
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

      final filename = ReportFilename.build(
        tabId: 'today',
        category: category,
        startDate: _startDate,
        endDate: _endDate,
        isDetailed: true,
        location: _locationFilter,
        movement: _todaySummaryFlowMode,
        searchQuery: _searchQuery,
      );
      await _saveAndSharePdf(
          bytes, filename, 'MSM $category Daily Summary Report');
    } catch (e, st) {
      debugPrint('[ReportsController] category daily PDF error: $e');
      debugPrint('[ReportsController] stackTrace: $st');
      if (!_isDisposed && context.mounted) {
        MotionToast.show(context, 'Failed to export $category report',
            isError: true);
      }
    } finally {
      if (!_isDisposed) {
        categoryDownloading[category] = false;
        _safeNotify();
      }
    }
  }

  Future<void> exportCategoryLowStockPdf(
    BuildContext context,
    String category,
    List<ItemVariant> items,
  ) async {
    if (categoryDownloading[category] == true) return;
    categoryDownloading[category] = true;
    _safeNotify();

    try {
      final bytes = await PdfReportService.generateCombinedLowStockPdf(
        entries: items,
        location: _locationFilter,
        isDetailed: true,
        startDate: _startDate,
        endDate: _endDate,
      );

      final filename = ReportFilename.build(
        tabId: 'low',
        category: category,
        startDate: DateTime.now(),
        isDetailed: true,
        location: _locationFilter,
        searchQuery: _searchQuery,
      );

      await _saveAndSharePdf(bytes, filename, 'MSM $category Low Stock Report');
    } catch (e, st) {
      debugPrint('[ReportsController] category low stock PDF error: $e');
      debugPrint('[ReportsController] stackTrace: $st');
      if (!_isDisposed && context.mounted) {
        MotionToast.show(context, 'Failed to export $category report',
            isError: true);
      }
    } finally {
      if (!_isDisposed) {
        categoryDownloading[category] = false;
        _safeNotify();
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

  @override
  void dispose() {
    _isDisposed = true;
    _loadRequestId++;
    _refreshCoalesceTimer?.cancel();
    _searchDebounce?.cancel();
    _syncSubscription?.cancel();
    stockRefreshNotifier.removeListener(_onStockDataChanged);
    searchController.dispose();
    super.dispose();
  }
}
