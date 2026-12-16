import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'report_styles.dart';

/// Compact Enterprise Filter Toolbar for Stock & Inventory Reports.
/// - Mobile (< 900px): 1 compact row (Search + Filters button w/ badge) opening an M3 bottom sheet.
/// - Desktop (>= 900px): Inline filter row (Search, Location, Date Presets, Summary/Detailed).
/// - Visible active date-range chip (e.g., `16 Dec – 16 Dec 2026`) below filters.
/// - Material 3 `SegmentedButton` for Inward | Outward | Net Qty (and All | Inward | Outward).
class ReportsExportToolbar extends StatelessWidget {
  final DateTime startDate;
  final DateTime endDate;
  final String selectedDatePreset;
  final String locationFilter;
  final TextEditingController searchController;
  final ValueChanged<String> onSearch;
  final VoidCallback onDateRangeTap;
  final ValueChanged<String>? onPresetSelected;
  final ValueChanged<String?> onLocationChanged;
  final VoidCallback onRefresh;
  final VoidCallback onExportPdf;
  final VoidCallback? onExportCsv;
  final bool isPdfLoading;
  final bool isCsvLoading;
  final bool showViewToggle;
  final bool isDetailedView;
  final ValueChanged<bool>? onViewToggle;
  final bool activeOnly;
  final String? todayTabMode;
  final ValueChanged<String>? onTodayTabModeChanged;
  final String? todayFlowMode;
  final ValueChanged<String>? onTodayFlowModeChanged;
  final String? loadingFlowMode;
  final ValueChanged<String>? onLoadingFlowModeChanged;
  final String activeTabId;
  final String? summaryMetricLabel;
  final double? summaryMetricValue;
  final Color? summaryMetricColor;
  final Color? summaryMetricBgColor;
  final String? pdfTooltip;
  final bool hideZeroRows;
  final ValueChanged<bool>? onHideZeroRowsChanged;
  final void Function({
    required String location,
    required String datePreset,
    DateTimeRange? customRange,
    bool? isDetailed,
    bool? hideZeroRows,
  })? onApplyFilters;

  const ReportsExportToolbar({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.selectedDatePreset,
    required this.locationFilter,
    required this.searchController,
    required this.onSearch,
    required this.onDateRangeTap,
    this.onPresetSelected,
    required this.onLocationChanged,
    required this.onRefresh,
    required this.onExportPdf,
    this.onExportCsv,
    this.isPdfLoading = false,
    this.isCsvLoading = false,
    this.showViewToggle = false,
    this.isDetailedView = false,
    this.onViewToggle,
    this.activeOnly = true,
    this.todayTabMode,
    this.onTodayTabModeChanged,
    this.todayFlowMode,
    this.onTodayFlowModeChanged,
    this.loadingFlowMode,
    this.onLoadingFlowModeChanged,
    required this.activeTabId,
    this.summaryMetricLabel,
    this.summaryMetricValue,
    this.summaryMetricColor,
    this.summaryMetricBgColor,
    this.pdfTooltip,
    this.hideZeroRows = true,
    this.onHideZeroRowsChanged,
    this.onApplyFilters,
  });

  int get _activeFilterCount {
    int count = 0;
    if (locationFilter.toUpperCase() != 'ALL') count++;
    if (selectedDatePreset != 'Today') count++;
    if (showViewToggle && isDetailedView) count++;
    if (activeTabId == 'today' && !hideZeroRows) count++;
    return count;
  }

  bool get _isSingleDayRange =>
      startDate.year == endDate.year &&
      startDate.month == endDate.month &&
      startDate.day == endDate.day;

  String get _formattedDateRangeLabel {
    if (_isSingleDayRange) {
      final dateStr = DateFormat('d MMM yyyy').format(startDate);
      if (selectedDatePreset == 'Today') return 'Today, $dateStr';
      if (selectedDatePreset == 'Yesterday') return 'Yesterday, $dateStr';
      return dateStr;
    }
    final startFmt = DateFormat('d MMM').format(startDate);
    final endFmt = DateFormat('d MMM yyyy').format(endDate);
    if (startDate.year != endDate.year) {
      return '${DateFormat('d MMM yyyy').format(startDate)} – $endFmt';
    }
    return '$startFmt – $endFmt';
  }

  String get _locationDisplayLabel {
    switch (locationFilter.toUpperCase()) {
      case 'YARD':
        return 'Yard';
      case 'FACTORY':
        return 'Factory';
      default:
        return 'All Locations';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasViewToggle =
        showViewToggle && (onViewToggle != null || onApplyFilters != null);
    final bool hasFlowSelector =
        activeTabId == 'today' || activeTabId == 'loading';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportStyles.card(
          padding: const EdgeInsets.all(8),
          margin: EdgeInsets.zero,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bool isDesktopWide = constraints.maxWidth >= 900;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDesktopWide)
                    Row(
                      children: [
                        Expanded(flex: 3, child: _buildSearchField()),
                        const SizedBox(width: 8),
                        _buildLocationChip(),
                        const SizedBox(width: 8),
                        SizedBox(
                            width: 248, child: _buildDateSegmentedControl()),
                        if (hasViewToggle) ...[
                          const SizedBox(width: 8),
                          _buildSummaryDetailedToggle(),
                        ],
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(child: _buildSearchField()),
                        const SizedBox(width: 8),
                        _buildFiltersButton(context, hasViewToggle),
                      ],
                    ),

                  const SizedBox(height: 8),

                  // Merged chip wrap row: date + location + view mode
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildActiveDateRangeChip(
                        onTap: isDesktopWide
                            ? onDateRangeTap
                            : () => _openFiltersSheet(context, hasViewToggle),
                      ),
                      if (!isDesktopWide) ...[
                        _buildMetaBadge(
                          icon: Icons.location_on_outlined,
                          label: _locationDisplayLabel,
                          isHighlighted: locationFilter.toUpperCase() != 'ALL',
                          onTap: () =>
                              _openFiltersSheet(context, hasViewToggle),
                        ),
                        if (hasViewToggle)
                          _buildMetaBadge(
                            icon: Icons.view_agenda_outlined,
                            label: isDetailedView ? 'Detailed' : 'Summary',
                            isHighlighted: isDetailedView,
                            onTap: () =>
                                _openFiltersSheet(context, hasViewToggle),
                          ),
                      ],
                    ],
                  ),

                  if (hasFlowSelector) ...[
                    const SizedBox(height: 8),
                    activeTabId == 'today'
                        ? _buildMovementSegmentedButton()
                        : _buildLoadingSegmentedButton(),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: ReportStyles.minTouchTarget,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: ReportStyles.neutralChipBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded,
              size: 18, color: ReportStyles.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: searchController,
              onChanged: onSearch,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: ReportStyles.textPrimary,
              ),
              decoration: const InputDecoration(
                hintText: 'Search items, sizes...',
                hintStyle: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  color: ReportStyles.textSecondary,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (searchController.text.isNotEmpty)
            Semantics(
              button: true,
              label: 'Clear search',
              child: InkWell(
                onTap: () {
                  searchController.clear();
                  onSearch('');
                },
                borderRadius: BorderRadius.circular(8),
                child: const SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(Icons.close_rounded,
                      size: 16, color: ReportStyles.textSecondary),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFiltersButton(BuildContext context, bool hasViewToggle) {
    final int count = _activeFilterCount;
    final bool hasActive = count > 0;

    return Semantics(
      button: true,
      label: hasActive ? 'Filters $count active' : 'Filters',
      child: OutlinedButton(
        onPressed: () => _openFiltersSheet(context, hasViewToggle),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, ReportStyles.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor:
              hasActive ? ReportStyles.trackBg : ReportStyles.surface,
          foregroundColor: ReportStyles.activeControl,
          side: BorderSide(
            color: hasActive
                ? ReportStyles.activeControl.withValues(alpha: 0.45)
                : ReportStyles.border,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.tune_rounded,
              size: 17,
              color: ReportStyles.activeControl,
            ),
            const SizedBox(width: 6),
            Text(
              hasActive ? 'Filters •$count' : 'Filters',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openFiltersSheet(
      BuildContext context, bool hasViewToggle) async {
    String sheetLocation = locationFilter;
    String sheetPreset = selectedDatePreset;
    DateTimeRange? sheetCustomRange = selectedDatePreset == 'Custom'
        ? DateTimeRange(start: startDate, end: endDate)
        : null;
    bool sheetDetailed = isDetailedView;
    bool sheetHideZeroRows = hideZeroRows;
    final bool showZeroToggle = activeTabId == 'today' &&
        ((todayFlowMode ?? 'Net Qty').toLowerCase().trim() == 'net qty');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ReportStyles.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Report Filters',
                          style: ReportStyles.cardTitleStyle,
                        ),
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: ReportStyles.minTouchTarget,
                            minHeight: ReportStyles.minTouchTarget,
                          ),
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          icon: const Icon(Icons.close_rounded),
                          tooltip: 'Close',
                        ),
                      ],
                    ),
                    const Divider(height: 1, color: ReportStyles.border),
                    const SizedBox(height: 12),
                    const Text('Location', style: ReportStyles.captionStyle),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final loc in const [
                          (val: 'ALL', label: 'All Locations'),
                          (val: 'YARD', label: 'Yard'),
                          (val: 'FACTORY', label: 'Factory'),
                        ])
                          _buildSheetOptionChip(
                            label: loc.label,
                            selected: sheetLocation.toUpperCase() == loc.val,
                            onTap: () =>
                                setSheetState(() => sheetLocation = loc.val),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Date Range', style: ReportStyles.captionStyle),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in const [
                          'Today',
                          'Yesterday',
                          'Custom'
                        ])
                          _buildSheetOptionChip(
                            label: preset,
                            selected: preset == 'Custom'
                                ? (sheetPreset != 'Today' &&
                                    sheetPreset != 'Yesterday')
                                : sheetPreset == preset,
                            onTap: () async {
                              if (preset == 'Custom') {
                                final now = DateTime.now();
                                final todayEnd = DateTime(
                                    now.year, now.month, now.day, 23, 59, 59);
                                final picked = await showDateRangePicker(
                                  context: sheetCtx,
                                  initialDateRange: sheetCustomRange ??
                                      DateTimeRange(
                                        start: now
                                            .subtract(const Duration(days: 7)),
                                        end: now,
                                      ),
                                  firstDate: DateTime(2020),
                                  lastDate: todayEnd,
                                  builder: (ctx, child) => Theme(
                                    data: Theme.of(ctx).copyWith(
                                      colorScheme: const ColorScheme.light(
                                        primary: ReportStyles.activeControl,
                                        onPrimary: Colors.white,
                                        onSurface: ReportStyles.textPrimary,
                                      ),
                                    ),
                                    child: child!,
                                  ),
                                );
                                if (picked != null && sheetCtx.mounted) {
                                  setSheetState(() {
                                    sheetPreset = 'Custom';
                                    sheetCustomRange = picked;
                                  });
                                }
                              } else {
                                setSheetState(() {
                                  sheetPreset = preset;
                                  sheetCustomRange = null;
                                });
                              }
                            },
                          ),
                      ],
                    ),
                    if (hasViewToggle) ...[
                      const SizedBox(height: 16),
                      const Text('View Mode', style: ReportStyles.captionStyle),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildSheetOptionChip(
                            label: 'Summary',
                            selected: !sheetDetailed,
                            onTap: () =>
                                setSheetState(() => sheetDetailed = false),
                          ),
                          _buildSheetOptionChip(
                            label: 'Detailed',
                            selected: sheetDetailed,
                            onTap: () =>
                                setSheetState(() => sheetDetailed = true),
                          ),
                        ],
                      ),
                    ],
                    if (showZeroToggle) ...[
                      const SizedBox(height: 12),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Hide zero-quantity rows',
                          style: ReportStyles.bodyStyle,
                        ),
                        value: sheetHideZeroRows,
                        activeThumbColor: Colors.white,
                        activeTrackColor: ReportStyles.activeControl,
                        onChanged: (val) =>
                            setSheetState(() => sheetHideZeroRows = val),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        SizedBox(
                          height: ReportStyles.minTouchTarget,
                          child: TextButton(
                            onPressed: () {
                              setSheetState(() {
                                sheetLocation = 'ALL';
                                sheetPreset = 'Today';
                                sheetCustomRange = null;
                                sheetDetailed = false;
                                sheetHideZeroRows = true;
                              });
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: ReportStyles.textSecondary,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              minimumSize:
                                  const Size(0, ReportStyles.minTouchTarget),
                            ),
                            child: const Text(
                              'Reset',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SizedBox(
                            height: ReportStyles.minTouchTarget,
                            child: FilledButton(
                              onPressed: () {
                                Navigator.of(sheetCtx).pop();
                                if (onApplyFilters != null) {
                                  onApplyFilters!(
                                    location: sheetLocation,
                                    datePreset: sheetPreset,
                                    customRange: sheetCustomRange,
                                    isDetailed:
                                        hasViewToggle ? sheetDetailed : null,
                                    hideZeroRows: showZeroToggle
                                        ? sheetHideZeroRows
                                        : null,
                                  );
                                } else {
                                  if (sheetLocation != locationFilter) {
                                    onLocationChanged(sheetLocation);
                                  }
                                  if (sheetPreset != selectedDatePreset) {
                                    onPresetSelected?.call(sheetPreset);
                                  }
                                  if (hasViewToggle &&
                                      sheetDetailed != isDetailedView) {
                                    onViewToggle?.call(sheetDetailed);
                                  }
                                  if (showZeroToggle &&
                                      sheetHideZeroRows != hideZeroRows) {
                                    onHideZeroRowsChanged
                                        ?.call(sheetHideZeroRows);
                                  }
                                }
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: ReportStyles.activeControl,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                      ReportStyles.controlRadius),
                                ),
                              ),
                              child: const Text(
                                'Apply',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSheetOptionChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? ReportStyles.activeControl : ReportStyles.surface,
      borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: ReportStyles.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: selected
              ? null
              : BoxDecoration(
                  borderRadius:
                      BorderRadius.circular(ReportStyles.controlRadius),
                  border: Border.all(color: ReportStyles.border),
                ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? Colors.white : ReportStyles.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveDateRangeChip({required VoidCallback onTap}) {
    final bool isCustom =
        selectedDatePreset != 'Today' && selectedDatePreset != 'Yesterday';
    return Semantics(
      button: true,
      label: 'Selected date range $_formattedDateRangeLabel',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isCustom ? ReportStyles.trackBg : ReportStyles.neutralChipBg,
            borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            border: Border.all(
              color: isCustom
                  ? ReportStyles.activeControl.withValues(alpha: 0.4)
                  : ReportStyles.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.date_range_rounded,
                size: 14,
                color: isCustom
                    ? ReportStyles.activeControl
                    : ReportStyles.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                _formattedDateRangeLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isCustom
                      ? ReportStyles.activeControl
                      : ReportStyles.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetaBadge({
    required IconData icon,
    required String label,
    required bool isHighlighted,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color:
              isHighlighted ? ReportStyles.trackBg : ReportStyles.neutralChipBg,
          borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
          border: Border.all(
            color: isHighlighted
                ? ReportStyles.activeControl.withValues(alpha: 0.4)
                : ReportStyles.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isHighlighted
                  ? ReportStyles.activeControl
                  : ReportStyles.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isHighlighted
                    ? ReportStyles.activeControl
                    : ReportStyles.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationChip() {
    return Container(
      height: ReportStyles.minTouchTarget,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: ReportStyles.neutralChipBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: locationFilter,
          isDense: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              size: 18, color: ReportStyles.textSecondary),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: ReportStyles.textPrimary,
          ),
          items: const [
            DropdownMenuItem(
              value: 'ALL',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 15, color: ReportStyles.textSecondary),
                  SizedBox(width: 4),
                  Text('All Locations'),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'YARD',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 15, color: ReportStyles.textSecondary),
                  SizedBox(width: 4),
                  Text('Yard'),
                ],
              ),
            ),
            DropdownMenuItem(
              value: 'FACTORY',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 15, color: ReportStyles.textSecondary),
                  SizedBox(width: 4),
                  Text('Factory'),
                ],
              ),
            ),
          ],
          onChanged: onLocationChanged,
          dropdownColor: ReportStyles.surface,
          borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        ),
      ),
    );
  }

  Widget _buildDateSegmentedControl() {
    final bool isToday = selectedDatePreset == 'Today';
    final bool isYesterday = selectedDatePreset == 'Yesterday';
    final bool isCustom = !isToday && !isYesterday;

    return Container(
      height: ReportStyles.minTouchTarget,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ReportStyles.trackBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: Row(
        children: [
          _buildSegmentItem(
            label: 'Today',
            isSelected: isToday,
            onTap: () => onPresetSelected?.call('Today'),
            expand: true,
          ),
          _buildSegmentItem(
            label: 'Yesterday',
            isSelected: isYesterday,
            onTap: () => onPresetSelected?.call('Yesterday'),
            expand: true,
          ),
          _buildSegmentItem(
            label: 'Custom',
            isSelected: isCustom,
            onTap: onDateRangeTap,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryDetailedToggle({bool expandItems = false}) {
    return Container(
      height: ReportStyles.minTouchTarget,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ReportStyles.trackBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: Row(
        mainAxisSize: expandItems ? MainAxisSize.max : MainAxisSize.min,
        children: [
          _buildSegmentItem(
            label: 'Summary',
            isSelected: !isDetailedView,
            onTap: () => onViewToggle?.call(false),
            expand: expandItems,
          ),
          _buildSegmentItem(
            label: 'Detailed',
            isSelected: isDetailedView,
            onTap: () => onViewToggle?.call(true),
            expand: expandItems,
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentItem({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool expand = false,
  }) {
    final Widget item = Material(
      color: isSelected ? ReportStyles.activeControl : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: isSelected
            ? Colors.transparent
            : ReportStyles.textPrimary.withValues(alpha: 0.04),
        child: Container(
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: expand ? 8 : 12),
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? Colors.white : ReportStyles.textPrimary,
            ),
          ),
        ),
      ),
    );
    return expand ? Expanded(child: item) : item;
  }

  Widget _buildMovementSegmentedButton() {
    final normalized = (todayFlowMode ?? 'Net Qty').toLowerCase().trim();
    final String activeFlow = normalized == 'inward'
        ? 'Inward'
        : (normalized == 'outward' ? 'Outward' : 'Net Qty');

    return SegmentedButton<String>(
      showSelectedIcon: false,
      style: _segmentedButtonStyle(),
      segments: const [
        ButtonSegment<String>(
          value: 'Inward',
          label: Text('Inward', maxLines: 1, softWrap: false),
        ),
        ButtonSegment<String>(
          value: 'Outward',
          label: Text('Outward', maxLines: 1, softWrap: false),
        ),
        ButtonSegment<String>(
          value: 'Net Qty',
          label: Text('Net Qty', maxLines: 1, softWrap: false),
        ),
      ],
      selected: <String>{activeFlow},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          onTodayFlowModeChanged?.call(selection.first);
        }
      },
    );
  }

  Widget _buildLoadingSegmentedButton() {
    final normalized = (loadingFlowMode ?? 'All').toLowerCase().trim();
    final String activeFlow = normalized == 'inward'
        ? 'Inward'
        : (normalized == 'outward' ? 'Outward' : 'All');

    return SegmentedButton<String>(
      showSelectedIcon: false,
      style: _segmentedButtonStyle(),
      segments: const [
        ButtonSegment<String>(
          value: 'All',
          label: Text('All', maxLines: 1, softWrap: false),
        ),
        ButtonSegment<String>(
          value: 'Inward',
          label: Text('Inward', maxLines: 1, softWrap: false),
        ),
        ButtonSegment<String>(
          value: 'Outward',
          label: Text('Outward', maxLines: 1, softWrap: false),
        ),
      ],
      selected: <String>{activeFlow},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          onLoadingFlowModeChanged?.call(selection.first);
        }
      },
    );
  }

  ButtonStyle _segmentedButtonStyle() {
    return ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size(0, ReportStyles.minTouchTarget),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10),
      ),
      side: const WidgetStatePropertyAll(
        BorderSide(color: ReportStyles.border, width: 1),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        ),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return ReportStyles.activeControl;
        }
        return ReportStyles.surface;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.white;
        }
        return ReportStyles.textPrimary;
      }),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}
