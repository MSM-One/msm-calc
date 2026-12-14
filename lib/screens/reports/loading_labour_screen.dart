import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../constants/loading_rates.dart';
import '../../services/loading_labour_calculator.dart';
import '../../widgets/m_loader.dart';

/// Top 3-pill KPI strip for the Loading & Labour tab.
/// Matches StockReportsKpiBanner height & pill styling.
class LoadingLabourKpiStrip extends StatelessWidget {
  final LoadingLabourResult result;

  const LoadingLabourKpiStrip({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final c = result.combined;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _buildPill(
            label: 'Total Labour',
            value: LoadingRates.formatRupees(c.totalCharge),
            valueColor: const Color(0xFF0F172A),
            badgeBg: const Color(0xFFF1F5F9),
            badgeBorder: const Color(0xFFCBD5E1),
            icon: Icons.payments_outlined,
            iconColor: const Color(0xFF475569),
          ),
          _buildPill(
            label: LoadingRates.rateLabel('Hand'),
            value:
                '${c.handMt.toStringAsFixed(3)} MT • ${LoadingRates.formatRupees(c.handCharge)}',
            valueColor: const Color(0xFFB45309),
            badgeBg: const Color(0xFFFEF3C7),
            badgeBorder: const Color(0xFFFDE68A),
            icon: Icons.pan_tool_alt_outlined,
            iconColor: const Color(0xFFD97706),
          ),
          _buildPill(
            label: LoadingRates.rateLabel('Crane'),
            value:
                '${c.craneMt.toStringAsFixed(3)} MT • ${LoadingRates.formatRupees(c.craneCharge)}',
            valueColor: const Color(0xFF16A34A),
            badgeBg: const Color(0xFFECFDF5),
            badgeBorder: const Color(0xFFA7F3D0),
            icon: Icons.precision_manufacturing_outlined,
            iconColor: const Color(0xFF16A34A),
          ),
        ],
      ),
    );
  }

  Widget _buildPill({
    required String label,
    required String value,
    required Color valueColor,
    required Color badgeBg,
    required Color badgeBorder,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: badgeBorder, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF475569),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: valueColor,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading & Labour Sub-Report Tab.
/// Uses the same mobile-first card layout as Today's Summary.
class LoadingLabourTab extends StatelessWidget {
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final LoadingLabourResult result;
  final bool isDetailed;
  final String movementFilter; // 'All' | 'Inward' | 'Outward'
  final VoidCallback? onExportPdf;
  final bool isPdfLoading;

  const LoadingLabourTab({
    super.key,
    required this.isLoading,
    this.errorMessage,
    this.onRetry,
    required this.result,
    required this.isDetailed,
    required this.movementFilter,
    this.onExportPdf,
    this.isPdfLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: MLoader());

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  size: 40, color: Color(0xFFDC2626)),
              const SizedBox(height: 12),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF475569),
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD32F2F),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (result.lines.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text(
            'No loading entries for this period.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: isDetailed ? _buildDetailedList() : _buildSummaryList(),
        ),
        _buildStickyBottomBar(),
      ],
    );
  }

  Widget _buildSummaryList() {
    final normMove = movementFilter.trim().toLowerCase();
    final bool showInward = normMove == 'all' || normMove == 'inward';
    final bool showOutward = normMove == 'all' || normMove == 'outward';
    final bool showCombined = normMove == 'all';

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      children: [
        if (showInward)
          _buildMovementSummaryCard(
            title: 'Material Inward (Unloading)',
            breakdown: result.inward,
            accentColor: const Color(0xFF16A34A),
            badgeBg: const Color(0xFFDCFCE7),
          ),
        if (showOutward)
          _buildMovementSummaryCard(
            title: 'Material Outward (Loading)',
            breakdown: result.outward,
            accentColor: const Color(0xFFDC2626),
            badgeBg: const Color(0xFFFEE2E2),
          ),
        if (showCombined)
          _buildMovementSummaryCard(
            title: 'Combined',
            breakdown: result.combined,
            accentColor: const Color(0xFF1E293B),
            badgeBg: const Color(0xFFF1F5F9),
          ),
        if (result.notSpecifiedCount > 0) _buildNotSpecifiedCard(),
        if (result.byMaterial.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 8),
            child: Text(
              'By Material',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1E293B),
              ),
            ),
          ),
          for (final mat in result.byMaterial) _buildMaterialSummaryCard(mat),
        ],
      ],
    );
  }

  Widget _buildMovementSummaryCard({
    required String title,
    required LoadingMethodBreakdown breakdown,
    required Color accentColor,
    required Color badgeBg,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    LoadingRates.formatRupees(breakdown.totalCharge),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
          _buildMethodMetricRow(
            label: LoadingRates.rateLabel('Hand'),
            mt: breakdown.handMt,
            charge: breakdown.handCharge,
            color: const Color(0xFFB45309),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
          _buildMethodMetricRow(
            label: LoadingRates.rateLabel('Crane'),
            mt: breakdown.craneMt,
            charge: breakdown.craneCharge,
            color: const Color(0xFF16A34A),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
          _buildMethodMetricRow(
            label: 'Total Labour',
            mt: breakdown.totalMt,
            charge: breakdown.totalCharge,
            color: const Color(0xFF0F172A),
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _buildMethodMetricRow({
    required String label,
    required double mt,
    required double charge,
    required Color color,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
                color: const Color(0xFF334155),
              ),
            ),
          ),
          Text(
            '${mt.toStringAsFixed(3)} MT',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: const Color(0xFF64748B),
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 84,
            child: Text(
              LoadingRates.formatRupees(charge),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotSpecifiedCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Not specified',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
              Text(
                '${result.notSpecifiedMt.toStringAsFixed(3)} MT',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${result.notSpecifiedCount} entries have no loading method and are not charged.',
            style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialSummaryCard(MaterialLabourSummary mat) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mat.materialName.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  LoadingRates.formatRupees(mat.totalCharge),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Hand: ${mat.handMt.toStringAsFixed(3)} MT (${LoadingRates.formatRupees(mat.handCharge)})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Crane: ${mat.craneMt.toStringAsFixed(3)} MT (${LoadingRates.formatRupees(mat.craneCharge)})',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF16A34A),
                  ),
                ),
              ),
            ],
          ),
          if (mat.notSpecifiedMt > 0.0001) ...[
            const SizedBox(height: 4),
            Text(
              'Not specified: ${mat.notSpecifiedMt.toStringAsFixed(3)} MT',
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailedList() {
    final df = DateFormat('dd MMM, hh:mm a');
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      itemCount: result.lines.length,
      itemBuilder: (context, index) {
        final line = result.lines[index];
        final bool isIn = line.direction == 'IN';
        final Color dirBg =
            isIn ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2);
        final Color dirText =
            isIn ? const Color(0xFF16A34A) : const Color(0xFFDC2626);

        final Color methodBg;
        final Color methodText;
        if (line.isNotSpecified) {
          methodBg = const Color(0xFFF1F5F9);
          methodText = const Color(0xFF64748B);
        } else if (line.methodLabel == 'HAND') {
          methodBg = const Color(0xFFFEF3C7);
          methodText = const Color(0xFFB45309);
        } else if (line.methodLabel == 'CRANE') {
          methodBg = const Color(0xFFDCFCE7);
          methodText = const Color(0xFF16A34A);
        } else {
          methodBg = const Color(0xFFE2E8F0);
          methodText = const Color(0xFF1E293B);
        }

        final double displayMt = line.isNotSpecified
            ? line.qtyMt
            : (line.handMt + line.craneMt);

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${line.materialName.toUpperCase()} • ${line.size}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${df.format(line.dateTime.toLocal())} • ${line.location}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        line.isNotSpecified
                            ? '—'
                            : LoadingRates.formatRupees(line.totalCharge),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: line.isNotSpecified
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${displayMt.toStringAsFixed(3)} MT',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF475569),
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _buildBadge(line.direction, dirBg, dirText),
                  _buildBadge(line.methodLabel, methodBg, methodText),
                  if (line.handMt > 0.0001 && line.craneMt > 0.0001)
                    _buildBadge(
                      'H: ${line.handMt.toStringAsFixed(3)} | C: ${line.craneMt.toStringAsFixed(3)} MT',
                      const Color(0xFFF8FAFC),
                      const Color(0xFF475569),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBadge(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildStickyBottomBar() {
    final c = result.combined;
    final String summaryLine =
        'Hand: ${LoadingRates.formatRupees(c.handCharge)} | '
        'Crane: ${LoadingRates.formatRupees(c.craneCharge)} | '
        'Total: ${LoadingRates.formatRupees(c.totalCharge)}';

    return Container(
      key: const Key('loading_labour_bottom_bar'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            offset: const Offset(0, -3),
            blurRadius: 10,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                summaryLine,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD32F2F),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                icon: isPdfLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: Text(
                  isPdfLoading ? 'Exporting...' : 'Export PDF',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                onPressed: isPdfLoading ? null : onExportPdf,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
