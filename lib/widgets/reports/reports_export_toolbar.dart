import 'package:flutter/material.dart';
import 'report_styles.dart';

/// Unified 3-row Filter Card for Stock & Inventory Reports across all viewports.
/// Row 1: Search (expanded), location dropdown, refresh icon button.
/// Row 2: Date segmented control (Today / Yesterday / Custom) + Summary / Detailed toggle.
/// Row 3: Movement segmented control (Inward / Outward / Net Qty or All / Inward / Outward).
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
  });

  @override
  Widget build(BuildContext context) {
    final bool hasViewToggle = showViewToggle && onViewToggle != null;

    return ReportStyles.card(
      padding: const EdgeInsets.all(10),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Row 1: Search (expanded), location dropdown, refresh icon button
          Row(
            children: [
              Expanded(child: _buildSearchField()),
              const SizedBox(width: 6),
              _buildLocationChip(),
              const SizedBox(width: 6),
              _buildRefreshButton(),
            ],
          ),
          const SizedBox(height: 8),

          // Row 2: Date segmented control + Summary/Detailed toggle on the same row
          // Scrolls horizontally on narrow screens rather than wrapping.
          LayoutBuilder(
            builder: (context, constraints) {
              if (!hasViewToggle) {
                return _buildDateSegmentedControl();
              }
              if (constraints.maxWidth >= 420) {
                return Row(
                  children: [
                    Expanded(child: _buildDateSegmentedControl()),
                    const SizedBox(width: 8),
                    _buildSummaryDetailedToggle(),
                  ],
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    SizedBox(
                      width: 224,
                      child: _buildDateSegmentedControl(),
                    ),
                    const SizedBox(width: 8),
                    _buildSummaryDetailedToggle(),
                  ],
                ),
              );
            },
          ),

          // Row 3: Movement segmented control (32–36px high)
          if (activeTabId == 'today') ...[
            const SizedBox(height: 8),
            _buildMovementFlowSelector(),
          ] else if (activeTabId == 'loading') ...[
            const SizedBox(height: 8),
            _buildLoadingFlowSelector(),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return SizedBox(
      height: 40,
      child: Center(
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: ReportStyles.neutralChipBg,
            borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            border: Border.all(color: ReportStyles.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded,
                  size: 16, color: ReportStyles.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: searchController,
                  onChanged: onSearch,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: ReportStyles.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Search items, sizes...',
                    hintStyle: TextStyle(
                      fontSize: 12.5,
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
                    borderRadius: BorderRadius.circular(6),
                    child: const SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(Icons.close_rounded,
                          size: 15, color: ReportStyles.textSecondary),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationChip() {
    return SizedBox(
      height: 40,
      child: Center(
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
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
                  size: 16, color: ReportStyles.textSecondary),
              style: const TextStyle(
                fontSize: 12.5,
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
                          size: 14, color: ReportStyles.textSecondary),
                      SizedBox(width: 4),
                      Text('All'),
                    ],
                  ),
                ),
                DropdownMenuItem(
                  value: 'YARD',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.location_on_outlined,
                          size: 14, color: ReportStyles.textSecondary),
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
                          size: 14, color: ReportStyles.textSecondary),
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
        ),
      ),
    );
  }

  Widget _buildRefreshButton() {
    return Semantics(
      button: true,
      label: 'Refresh report data',
      child: Tooltip(
        message: 'Refresh',
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Material(
              color: ReportStyles.neutralChipBg,
              borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
              child: InkWell(
                onTap: onRefresh,
                borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
                hoverColor: ReportStyles.textPrimary.withValues(alpha: 0.05),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(ReportStyles.controlRadius),
                    border: Border.all(color: ReportStyles.border),
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    size: 17,
                    color: ReportStyles.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDateSegmentedControl() {
    final bool isToday = selectedDatePreset == 'Today';
    final bool isYesterday = selectedDatePreset == 'Yesterday';
    final bool isCustom = !isToday && !isYesterday;

    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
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
            activeColor: ReportStyles.brandRed,
            onTap: () => onPresetSelected?.call('Today'),
            expand: true,
          ),
          _buildSegmentItem(
            label: 'Yesterday',
            isSelected: isYesterday,
            activeColor: ReportStyles.brandRed,
            onTap: () => onPresetSelected?.call('Yesterday'),
            expand: true,
          ),
          _buildSegmentItem(
            label: 'Custom',
            isSelected: isCustom,
            activeColor: ReportStyles.brandRed,
            onTap: onDateRangeTap,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryDetailedToggle() {
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: ReportStyles.trackBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegmentItem(
            label: 'Summary',
            isSelected: !isDetailedView,
            activeColor: ReportStyles.brandRed,
            onTap: () => onViewToggle?.call(false),
          ),
          _buildSegmentItem(
            label: 'Detailed',
            isSelected: isDetailedView,
            activeColor: ReportStyles.brandRed,
            onTap: () => onViewToggle?.call(true),
          ),
        ],
      ),
    );
  }

  Widget _buildMovementFlowSelector() {
    final normalized = (todayFlowMode ?? 'Net Qty').toLowerCase().trim();
    final String activeFlow = normalized == 'inward'
        ? 'Inward'
        : (normalized == 'outward' ? 'Outward' : 'Net Qty');

    const options = [
      (label: 'Inward', color: ReportStyles.inwardGreen),
      (label: 'Outward', color: ReportStyles.outwardRed),
      (label: 'Net Qty', color: ReportStyles.textPrimary),
    ];

    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: ReportStyles.trackBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: Row(
        children: options.map((opt) {
          return _buildSegmentItem(
            label: opt.label,
            isSelected: activeFlow == opt.label,
            activeColor: opt.color,
            onTap: () => onTodayFlowModeChanged?.call(opt.label),
            expand: true,
          );
        }).toList(),
      ),
    );
  }

  Widget _buildLoadingFlowSelector() {
    final normalized = (loadingFlowMode ?? 'All').toLowerCase().trim();
    final String activeFlow = normalized == 'inward'
        ? 'Inward'
        : (normalized == 'outward' ? 'Outward' : 'All');

    const options = [
      (label: 'All', color: ReportStyles.textPrimary),
      (label: 'Inward', color: ReportStyles.inwardGreen),
      (label: 'Outward', color: ReportStyles.outwardRed),
    ];

    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: ReportStyles.trackBg,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        border: Border.all(color: ReportStyles.border),
      ),
      child: Row(
        children: options.map((opt) {
          return _buildSegmentItem(
            label: opt.label,
            isSelected: activeFlow == opt.label,
            activeColor: opt.color,
            onTap: () => onLoadingFlowModeChanged?.call(opt.label),
            expand: true,
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSegmentItem({
    required String label,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onTap,
    bool expand = false,
  }) {
    final Widget item = Material(
      color: isSelected ? ReportStyles.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        hoverColor: isSelected
            ? Colors.transparent
            : ReportStyles.textPrimary.withValues(alpha: 0.04),
        child: Container(
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: expand ? 8 : 10),
          decoration: isSelected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: ReportStyles.cardShadow,
                )
              : null,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? activeColor : ReportStyles.textSecondary,
            ),
          ),
        ),
      ),
    );
    return expand ? Expanded(child: item) : item;
  }
}
