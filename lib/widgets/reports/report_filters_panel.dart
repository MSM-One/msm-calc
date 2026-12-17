import 'package:flutter/material.dart';
import 'report_styles.dart';

/// Reusable filter controls shared across Mobile (staged bottom sheet) and
/// Desktop/Web (live inline 320px sidebar).
class ReportFiltersPanel extends StatefulWidget {
  final String locationFilter;
  final String selectedDatePreset;
  final DateTime startDate;
  final DateTime endDate;
  final bool showDateFilter;
  final bool showViewToggle;
  final bool isDetailedView;
  final bool showHideZeroRows;
  final bool hideZeroRows;
  final bool isStaged;
  final double minTouchTarget;
  final Future<DateTimeRange?> Function(
      BuildContext context, DateTimeRange? current) onPickCustomDateRange;
  final ValueChanged<String>? onLocationChanged;
  final ValueChanged<String>? onDatePresetChanged;
  final ValueChanged<DateTimeRange>? onCustomDateRangeChanged;
  final ValueChanged<bool>? onViewToggleChanged;
  final ValueChanged<bool>? onHideZeroRowsChanged;
  final VoidCallback? onReset;
  final void Function({
    required String location,
    required String datePreset,
    DateTimeRange? customRange,
    bool? isDetailed,
    bool? hideZeroRows,
  })? onApply;

  const ReportFiltersPanel({
    super.key,
    required this.locationFilter,
    required this.selectedDatePreset,
    required this.startDate,
    required this.endDate,
    this.showDateFilter = true,
    this.showViewToggle = true,
    this.isDetailedView = false,
    this.showHideZeroRows = false,
    this.hideZeroRows = true,
    this.isStaged = false,
    this.minTouchTarget = ReportStyles.minTouchTarget,
    required this.onPickCustomDateRange,
    this.onLocationChanged,
    this.onDatePresetChanged,
    this.onCustomDateRangeChanged,
    this.onViewToggleChanged,
    this.onHideZeroRowsChanged,
    this.onReset,
    this.onApply,
  });

  @override
  State<ReportFiltersPanel> createState() => _ReportFiltersPanelState();
}

class _ReportFiltersPanelState extends State<ReportFiltersPanel> {
  late String _location;
  late String _datePreset;
  DateTimeRange? _customRange;
  late bool _detailed;
  late bool _hideZero;

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(covariant ReportFiltersPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isStaged) {
      _syncFromWidget();
    }
  }

  void _syncFromWidget() {
    _location = widget.locationFilter;
    _datePreset = widget.selectedDatePreset;
    _customRange = widget.selectedDatePreset == 'Custom'
        ? DateTimeRange(start: widget.startDate, end: widget.endDate)
        : null;
    _detailed = widget.isDetailedView;
    _hideZero = widget.hideZeroRows;
  }

  @override
  Widget build(BuildContext context) {
    final String activeLocation =
        widget.isStaged ? _location : widget.locationFilter;
    final String activePreset =
        widget.isStaged ? _datePreset : widget.selectedDatePreset;
    final bool activeDetailed =
        widget.isStaged ? _detailed : widget.isDetailedView;
    final bool activeHideZero =
        widget.isStaged ? _hideZero : widget.hideZeroRows;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              _buildChip(
                label: loc.label,
                selected: activeLocation.toUpperCase() == loc.val,
                onTap: () {
                  if (widget.isStaged) {
                    setState(() => _location = loc.val);
                  } else {
                    widget.onLocationChanged?.call(loc.val);
                  }
                },
              ),
          ],
        ),
        if (widget.showDateFilter) ...[
          const SizedBox(height: 16),
          const Text('Date Range', style: ReportStyles.captionStyle),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in const ['Today', 'Yesterday', 'Custom'])
                _buildChip(
                  label: preset,
                  selected: preset == 'Custom'
                      ? (activePreset != 'Today' && activePreset != 'Yesterday')
                      : activePreset == preset,
                  onTap: () async {
                    if (preset == 'Custom') {
                      final picked = await widget.onPickCustomDateRange(
                        context,
                        widget.isStaged
                            ? _customRange
                            : DateTimeRange(
                                start: widget.startDate,
                                end: widget.endDate,
                              ),
                      );
                      if (!mounted || picked == null) return;
                      if (widget.isStaged) {
                        setState(() {
                          _datePreset = 'Custom';
                          _customRange = picked;
                        });
                      } else {
                        widget.onCustomDateRangeChanged?.call(picked);
                      }
                    } else {
                      if (widget.isStaged) {
                        setState(() {
                          _datePreset = preset;
                          _customRange = null;
                        });
                      } else {
                        widget.onDatePresetChanged?.call(preset);
                      }
                    }
                  },
                ),
            ],
          ),
        ],
        if (widget.showViewToggle) ...[
          const SizedBox(height: 16),
          const Text('View Mode', style: ReportStyles.captionStyle),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildChip(
                label: 'Summary',
                selected: !activeDetailed,
                onTap: () {
                  if (widget.isStaged) {
                    setState(() => _detailed = false);
                  } else {
                    widget.onViewToggleChanged?.call(false);
                  }
                },
              ),
              _buildChip(
                label: 'Detailed',
                selected: activeDetailed,
                onTap: () {
                  if (widget.isStaged) {
                    setState(() => _detailed = true);
                  } else {
                    widget.onViewToggleChanged?.call(true);
                  }
                },
              ),
            ],
          ),
        ],
        if (widget.showHideZeroRows) ...[
          const SizedBox(height: 12),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Hide zero-quantity rows',
                style: ReportStyles.bodyStyle,
              ),
              value: activeHideZero,
              activeThumbColor: Colors.white,
              activeTrackColor: ReportStyles.activeControl,
              onChanged: (val) {
                if (widget.isStaged) {
                  setState(() => _hideZero = val);
                } else {
                  widget.onHideZeroRowsChanged?.call(val);
                }
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (widget.isStaged)
          Row(
            children: [
              SizedBox(
                height: widget.minTouchTarget,
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _location = 'ALL';
                      _datePreset = 'Today';
                      _customRange = null;
                      _detailed = false;
                      _hideZero = true;
                    });
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: ReportStyles.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: Size(0, widget.minTouchTarget),
                  ),
                  child: const Text(
                    'Reset',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: widget.minTouchTarget,
                  child: FilledButton(
                    onPressed: () {
                      widget.onApply?.call(
                        location: _location,
                        datePreset: _datePreset,
                        customRange: _customRange,
                        isDetailed: widget.showViewToggle ? _detailed : null,
                        hideZeroRows:
                            widget.showHideZeroRows ? _hideZero : null,
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: ReportStyles.activeControl,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(ReportStyles.controlRadius),
                      ),
                    ),
                    child: const Text(
                      'Apply',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          SizedBox(
            height: widget.minTouchTarget,
            child: OutlinedButton.icon(
              onPressed: widget.onReset,
              style: OutlinedButton.styleFrom(
                foregroundColor: ReportStyles.textSecondary,
                side: const BorderSide(color: ReportStyles.border),
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(ReportStyles.controlRadius),
                ),
              ),
              icon: const Icon(Icons.restart_alt_rounded, size: 17),
              label: const Text(
                'Reset filters',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ReportFilterChip(
      label: label,
      selected: selected,
      onTap: onTap,
      minHeight: widget.minTouchTarget,
    );
  }
}

/// Reusable pill chip matching [ReportFiltersPanel] selection and border tokens.
class ReportFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double minHeight;

  const ReportFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.minHeight = ReportStyles.minTouchTarget,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? ReportStyles.activeControl : ReportStyles.surface,
      borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
        child: Container(
          constraints: BoxConstraints(minHeight: minHeight),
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
}
