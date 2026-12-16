import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/reports_controller.dart';
import '../../widgets/reports/desktop_reports_layout.dart';
import '../../widgets/reports/mobile_reports_layout.dart';
import '../../widgets/reports/report_styles.dart';

/// Enterprise Stock Reports Dashboard Screen.
/// Provides a single [ReportsController] above [LayoutBuilder] so viewport
/// resizes across the 960px breakpoint preserve filters, expansion state,
/// and active tab without refetching or resubscribing.
class ReportsDashboardScreen extends StatelessWidget {
  final String? initialTabId;

  const ReportsDashboardScreen({super.key, this.initialTabId});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ReportsController>(
      create: (_) => ReportsController(initialTabId: initialTabId),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= ReportStyles.kDesktopBreakpoint) {
            return const DesktopReportsLayout();
          }
          return const MobileReportsLayout();
        },
      ),
    );
  }
}
