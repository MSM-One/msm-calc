import 'package:flutter/material.dart';
import 'report_styles.dart';

/// Item descriptor for sub-reports in the analytics dashboard.
class ReportSubTabItem {
  final String id;
  final String label;
  final IconData icon;
  final int? badgeCount;
  final String? permission;

  const ReportSubTabItem({
    required this.id,
    required this.label,
    required this.icon,
    this.badgeCount,
    this.permission,
  });
}

/// Wraps horizontal scrollable chip strips with a right-edge fade hint on mobile (< 960px),
/// while rendering cleanly without fading on wide desktop/web viewports (>= 960px).
class EdgeFadeChips extends StatelessWidget {
  final Widget child;
  final bool enabled;
  final double fadeStop;

  const EdgeFadeChips({
    super.key,
    required this.child,
    this.enabled = true,
    this.fadeStop = 0.90,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return ShaderMask(
      shaderCallback: (Rect rect) {
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          stops: <double>[0.0, fadeStop, 1.0],
          colors: const <Color>[
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
        ).createShader(rect);
      },
      blendMode: BlendMode.dstIn,
      child: child,
    );
  }
}

/// Clean horizontal tab strip for switching between sub-reports.
class ReportsSubTabBar extends StatefulWidget {
  final String activeTabId;
  final ValueChanged<String> onTabSelected;
  final List<ReportSubTabItem> tabs;

  static const List<ReportSubTabItem> defaultTabs = [
    ReportSubTabItem(
      id: 'today',
      label: "Today's Summary",
      icon: Icons.today_rounded,
    ),
    ReportSubTabItem(
      id: 'movement',
      label: 'Stock Movement',
      icon: Icons.swap_vert_rounded,
    ),
    ReportSubTabItem(
      id: 'ledger',
      label: 'Stock Ledger',
      icon: Icons.receipt_long_rounded,
    ),
    ReportSubTabItem(
      id: 'low',
      label: 'Low Stock',
      icon: Icons.warning_amber_rounded,
    ),
    ReportSubTabItem(
      id: 'nonmoving',
      label: 'Non-Moving',
      icon: Icons.hourglass_empty_rounded,
    ),
    ReportSubTabItem(
      id: 'loading',
      label: 'Loading & Labour',
      icon: Icons.engineering_rounded,
    ),
  ];

  const ReportsSubTabBar({
    super.key,
    required this.activeTabId,
    required this.onTabSelected,
    this.tabs = defaultTabs,
  });

  @override
  State<ReportsSubTabBar> createState() => _ReportsSubTabBarState();
}

class _ReportsSubTabBarState extends State<ReportsSubTabBar> {
  final Map<String, GlobalKey> _tabKeys = {};

  GlobalKey _keyFor(String id) =>
      _tabKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'sub_tab_$id'));

  @override
  void initState() {
    super.initState();
    _scrollTabIntoView(widget.activeTabId);
  }

  @override
  void didUpdateWidget(covariant ReportsSubTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTabId != widget.activeTabId) {
      _scrollTabIntoView(widget.activeTabId);
    }
  }

  void _scrollTabIntoView(String tabId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _tabKeys[tabId]?.currentContext;
      if (ctx != null && Scrollable.maybeOf(ctx) != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: 0.5,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> tabButtons = [
      for (int i = 0; i < widget.tabs.length; i++)
        _TabButton(
          key: _keyFor(widget.tabs[i].id),
          item: widget.tabs[i],
          isSelected: widget.activeTabId == widget.tabs[i].id,
          onTap: () {
            widget.onTabSelected(widget.tabs[i].id);
            _scrollTabIntoView(widget.tabs[i].id);
          },
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobileNarrow =
            constraints.maxWidth < ReportStyles.desktopBreakpoint;
        return Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: ReportStyles.border, width: 1),
            ),
          ),
          padding: const EdgeInsets.only(bottom: 8),
          child: EdgeFadeChips(
            enabled: isMobileNarrow,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(right: isMobileNarrow ? 24 : 0),
              child: Row(
                children: [
                  for (int i = 0; i < tabButtons.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    tabButtons[i],
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabButton extends StatefulWidget {
  final ReportSubTabItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabButton({
    super.key,
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final bool isSelected = widget.isSelected;
    final Color fg = isSelected ? Colors.white : ReportStyles.textPrimary;

    return Semantics(
      button: true,
      selected: isSelected,
      label: widget.item.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        cursor: SystemMouseCursors.click,
        child: Material(
          color: isSelected
              ? ReportStyles.activeControl
              : (_isHovered ? ReportStyles.trackBg : ReportStyles.surface),
          borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(ReportStyles.controlRadius),
            hoverColor: isSelected
                ? Colors.transparent
                : ReportStyles.textPrimary.withValues(alpha: 0.04),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: ReportStyles.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: isSelected
                  ? null
                  : BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(ReportStyles.controlRadius),
                      border: Border.all(color: ReportStyles.border),
                    ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.item.icon,
                    size: 16,
                    color: fg,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.item.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                  if (widget.item.badgeCount != null &&
                      widget.item.badgeCount! > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.25)
                            : ReportStyles.activeControl,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${widget.item.badgeCount}',
                        style: ReportStyles.figure(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
