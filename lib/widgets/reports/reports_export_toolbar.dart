import 'package:flutter/material.dart';

/// Unified Filter Card for Stock & Inventory Reports across all viewports.
/// Houses Search Bar, Location Selector, Refresh Button, Date Range Pills,
/// View Toggles (Summary | Detailed), and 3-Tab Movement Control (Inward | Outward | Net Qty).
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Tier 1 (Search, Location & Refresh)
          Row(
            children: [
              Expanded(child: _buildMobileSearchField()),
              const SizedBox(width: 8),
              _buildMobileLocationChip(),
              const SizedBox(width: 6),
              _buildMobileRefreshButton(),
            ],
          ),
          const SizedBox(height: 8),

          // Tier 2 (Date Pills & View Toggle)
          Row(
            children: [
              Expanded(child: _buildMobileDatePills()),
              if (showViewToggle && onViewToggle != null) ...[
                const SizedBox(width: 6),
                _buildMobileSummaryDetailedToggle(),
              ],
            ],
          ),

          // Tier 3 (3-Tab Movement Control for Today's Summary & Loading & Labour)
          if (activeTabId == 'today') ...[
            const SizedBox(height: 8),
            _buildMovementFlowSelector(expandItems: true, height: 32),
          ] else if (activeTabId == 'loading') ...[
            const SizedBox(height: 8),
            _buildLoadingFlowSelector(expandItems: true, height: 32),
          ],
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // MOBILE (< 600px) 2-TIER HEADER COMPONENTS
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildMobileSearchField() {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9), // Light slate fill
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, size: 16, color: Color(0xFF64748B)),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: searchController,
              onChanged: onSearch,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F172A),
              ),
              decoration: const InputDecoration(
                hintText: 'Search items, sizes...',
                hintStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF94A3B8),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (searchController.text.isNotEmpty)
            InkWell(
              onTap: () {
                searchController.clear();
                onSearch('');
              },
              child: const Padding(
                padding: EdgeInsets.all(2.0),
                child: Icon(Icons.close_rounded, size: 15, color: Color(0xFF94A3B8)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMobileLocationChip() {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: locationFilter,
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              size: 15, color: Color(0xFF64748B)),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1E293B),
          ),
          items: const [
            DropdownMenuItem(
              value: 'ALL',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF64748B)),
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
                  Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF64748B)),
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
                  Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF64748B)),
                  SizedBox(width: 4),
                  Text('Factory'),
                ],
              ),
            ),
          ],
          onChanged: onLocationChanged,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  Widget _buildMobileRefreshButton() {
    return Material(
      color: const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onRefresh,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF475569)),
        ),
      ),
    );
  }

  Widget _buildMobileDatePills() {
    final bool isToday = selectedDatePreset == 'Today';
    final bool isYesterday = selectedDatePreset == 'Yesterday';
    final bool isCustom = !isToday && !isYesterday;

    return Container(
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          _buildMobileDatePill(
            label: 'Today',
            isSelected: isToday,
            onTap: () => onPresetSelected?.call('Today'),
          ),
          _buildMobileDatePill(
            label: 'Yesterday',
            isSelected: isYesterday,
            onTap: () => onPresetSelected?.call('Yesterday'),
          ),
          _buildMobileDatePill(
            label: 'Custom',
            isSelected: isCustom,
            onTap: onDateRangeTap,
          ),
        ],
      ),
    );
  }

  Widget _buildMobileDatePill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: isSelected
                ? const [
                    BoxShadow(
                      color: Color(0x0C000000),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    )
                  ]
                : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? const Color(0xFFD32F2F)
                      : const Color(0xFF64748B),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileSummaryDetailedToggle() {
    return Container(
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildMobileToggleOption(
            label: 'Summary',
            isSelected: !isDetailedView,
            onTap: () => onViewToggle?.call(false),
          ),
          _buildMobileToggleOption(
            label: 'Detailed',
            isSelected: isDetailedView,
            onTap: () => onViewToggle?.call(true),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileToggleOption({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isSelected
              ? const [
                  BoxShadow(
                    color: Color(0x0C000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  )
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          color: isSelected
              ? const Color(0xFFD32F2F)
              : const Color(0xFF64748B),
        ),
      ),
    ),
  );
  }

  Widget _buildMovementFlowSelector({
    required bool expandItems,
    required double height,
  }) {
    final normalized = (todayFlowMode ?? 'Net Qty').toLowerCase().trim();
    final String activeFlow = normalized == 'inward'
        ? 'Inward'
        : (normalized == 'outward' ? 'Outward' : 'Net Qty');

    const options = [
      (label: 'Inward', color: Color(0xFF16A34A)),
      (label: 'Outward', color: Color(0xFFDC2626)),
      (label: 'Net Qty', color: Color(0xFF1E293B)),
    ];

    return Container(
      height: height,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: expandItems ? MainAxisSize.max : MainAxisSize.min,
        children: options.map((opt) {
          final bool isSelected = activeFlow == opt.label;
          final child = InkWell(
            onTap: () => onTodayFlowModeChanged?.call(opt.label),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(
                horizontal: expandItems ? 6 : 14,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: isSelected ? opt.color : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                opt.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? Colors.white : const Color(0xFF64748B),
                ),
              ),
            ),
          );
          return expandItems ? Expanded(child: child) : child;
        }).toList(),
      ),
    );
  }

  Widget _buildLoadingFlowSelector({
    required bool expandItems,
    required double height,
  }) {
    final normalized = (loadingFlowMode ?? 'All').toLowerCase().trim();
    final String activeFlow = normalized == 'inward'
        ? 'Inward'
        : (normalized == 'outward' ? 'Outward' : 'All');

    const options = [
      (label: 'All', color: Color(0xFF1E293B)),
      (label: 'Inward', color: Color(0xFF16A34A)),
      (label: 'Outward', color: Color(0xFFDC2626)),
    ];

    return Container(
      height: height,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: expandItems ? MainAxisSize.max : MainAxisSize.min,
        children: options.map((opt) {
          final bool isSelected = activeFlow == opt.label;
          final child = InkWell(
            onTap: () => onLoadingFlowModeChanged?.call(opt.label),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(
                horizontal: expandItems ? 6 : 14,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: isSelected ? opt.color : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                opt.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? Colors.white : const Color(0xFF64748B),
                ),
              ),
            ),
          );
          return expandItems ? Expanded(child: child) : child;
        }).toList(),
      ),
    );
  }
}
