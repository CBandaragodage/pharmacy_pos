import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/pdf_downloader.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../admin/providers/admin_provider.dart';
import '../../auth/domain/user_role.dart';
import '../../auth/presentation/widgets/role_guard.dart';
import '../../auth/providers/auth_provider.dart';
import '../../medicines/domain/medicine.dart';
import '../../medicines/providers/medicine_provider.dart';
import '../../pos/domain/sale.dart';
import '../../pos/providers/pos_provider.dart';
import '../domain/report_data.dart';
import '../utils/report_pdf_builder.dart';

typedef _PdfExportChoice = ({ReportPeriod period, ReportSection section});

/// Revenue, payment method breakdown, top medicines, and inventory valuation report.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  ReportPeriod _period = ReportPeriod.month;
  bool _isExporting = false;

  Future<void> _exportPdf({
    required ReportPeriod period,
    required ReportSection section,
    required List<Sale> sales,
    required List<Medicine> medicines,
    required PharmacySettings settings,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final now = DateTime.now();
      final user = ref.read(currentUserProvider);
      final salesMetrics =
          SalesReportMetrics.fromSales(sales, period, now: now);
      final inventoryMetrics =
          InventoryValuationMetrics.fromMedicines(medicines);

      final bytes = await ReportPdfBuilder.build(
        period: period,
        salesMetrics: salesMetrics,
        inventoryMetrics: inventoryMetrics,
        settings: settings,
        section: section,
        generatedBy: user?.fullName,
        generatedAt: now,
      );

      final filename = ReportPdfBuilder.buildFilename(
        period: period,
        section: section,
        now: now,
      );
      final handler = ref.read(pdfDownloadHandlerProvider);
      final savedLocation = await handler(bytes, filename);

      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (savedLocation == null) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Text('PDF download is not supported on this platform.'),
          ),
        );
      } else {
        final message = savedLocation == filename
            ? 'Downloaded $filename'
            : 'Saved PDF to $savedLocation';
        messenger?.showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Failed to generate PDF report: $error'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final salesAsync = ref.watch(allSalesProvider);
    final medicinesAsync = ref.watch(allMedicinesProvider);
    final settings =
        ref.watch(pharmacySettingsProvider).valueOrNull ??
            const PharmacySettings();
    final sym = settings.currencySymbol;
    final theme = Theme.of(context);

    final salesData = salesAsync.valueOrNull;
    final medicinesData = medicinesAsync.valueOrNull;
    final canExport = salesData != null && medicinesData != null && !_isExporting;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reports & Analytics',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Sales revenue, payment methods, top sellers, and stock value',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<ReportPeriod>(
                  segments: const [
                    ButtonSegment(
                      value: ReportPeriod.today,
                      label: Text('Today'),
                    ),
                    ButtonSegment(
                      value: ReportPeriod.week,
                      label: Text('7D'),
                    ),
                    ButtonSegment(
                      value: ReportPeriod.month,
                      label: Text('30D'),
                    ),
                    ButtonSegment(
                      value: ReportPeriod.all,
                      label: Text('All'),
                    ),
                  ],
                  selected: {_period},
                  onSelectionChanged: (sel) =>
                      setState(() => _period = sel.first),
                ),
                RoleGuard(
                  allowedRoles: const {UserRole.admin},
                  child: _AdminPdfActions(
                    selectedPeriod: _period,
                    isExporting: _isExporting,
                    enabled: canExport,
                    onDownloadCurrent: canExport
                        ? () => _exportPdf(
                              period: _period,
                              section: ReportSection.full,
                              sales: salesData,
                              medicines: medicinesData,
                              settings: settings,
                            )
                        : null,
                    onSelectSeparate: canExport
                        ? (choice) => _exportPdf(
                              period: choice.period,
                              section: choice.section,
                              sales: salesData,
                              medicines: medicinesData,
                              settings: settings,
                            )
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),
        salesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Failed to load sales report: $e'),
          data: (sales) {
            final metrics = SalesReportMetrics.fromSales(sales, _period);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _ReportCard(
                      label: 'Net Sales Revenue',
                      value:
                          Formatters.currency(metrics.grossRevenue, symbol: sym),
                      detail:
                          '${metrics.completedSales.length} completed • ${metrics.voidedSales.length} voided',
                      color: AppColors.primary,
                    ),
                    _ReportCard(
                      label: 'Cash Collected',
                      value:
                          Formatters.currency(metrics.cashRevenue, symbol: sym),
                      detail: 'Counter cash payments',
                      color: AppColors.success,
                    ),
                    _ReportCard(
                      label: 'Card Collected',
                      value:
                          Formatters.currency(metrics.cardRevenue, symbol: sym),
                      detail: 'POS card terminals',
                      color: AppColors.info,
                    ),
                    _ReportCard(
                      label: 'Discounts / Tax',
                      value: Formatters.currency(
                        metrics.totalDiscount,
                        symbol: sym,
                      ),
                      detail:
                          'Tax: ${Formatters.currency(metrics.totalTax, symbol: sym)}',
                      color: AppColors.warning,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  'Top Selling Medicines',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (metrics.topMedicines.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('No completed sales in selected period.'),
                      ),
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: [
                        for (final entry in metrics.topMedicines.take(10))
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  AppColors.primary.withValues(alpha: 0.12),
                              child: Text(
                                '${entry.quantity}',
                                style: const TextStyle(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              entry.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle:
                                Text('${entry.quantity} unit(s) dispensed'),
                            trailing: Text(
                              Formatters.currency(entry.revenue, symbol: sym),
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        Text(
          'Inventory Valuation',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        medicinesAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('Failed to load inventory valuation: $e'),
          data: (medicines) {
            final inventory = InventoryValuationMetrics.fromMedicines(medicines);

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _ValuationItem(
                      label: 'Total Units in Stock',
                      value: '${inventory.totalUnits} units',
                    ),
                    _ValuationItem(
                      label: 'Total Cost Value',
                      value:
                          Formatters.currency(inventory.costValue, symbol: sym),
                    ),
                    _ValuationItem(
                      label: 'Total Retail Value',
                      value: Formatters.currency(
                        inventory.retailValue,
                        symbol: sym,
                      ),
                    ),
                    _ValuationItem(
                      label: 'Estimated Margin',
                      value: Formatters.currency(
                        inventory.potentialMargin,
                        symbol: sym,
                      ),
                      badge: const StatusBadge(
                        label: 'Active Stock',
                        tone: BadgeTone.success,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _AdminPdfActions extends StatelessWidget {
  const _AdminPdfActions({
    required this.selectedPeriod,
    required this.isExporting,
    required this.enabled,
    required this.onDownloadCurrent,
    required this.onSelectSeparate,
  });

  final ReportPeriod selectedPeriod;
  final bool isExporting;
  final bool enabled;
  final VoidCallback? onDownloadCurrent;
  final ValueChanged<_PdfExportChoice>? onSelectSeparate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: enabled ? onDownloadCurrent : null,
          icon: isExporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.picture_as_pdf_rounded, size: 18),
          label: Text('Download ${selectedPeriod.shortLabel} PDF'),
        ),
        MenuAnchor(
          builder: (context, controller, child) {
            return OutlinedButton.icon(
              onPressed: enabled
                  ? () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    }
                  : null,
              icon: const Icon(Icons.download_for_offline_outlined, size: 18),
              label: const Text('Download Separately'),
            );
          },
          menuChildren: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: Text(
                'Download Period Report',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final period in ReportPeriod.values)
              MenuItemButton(
                leadingIcon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                onPressed: onSelectSeparate == null
                    ? null
                    : () => onSelectSeparate!(
                          (period: period, section: ReportSection.full),
                        ),
                child: Text('${period.label} Report (PDF)'),
              ),
            const Divider(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
              child: Text(
                'Download Separate Sections',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.payments_outlined, size: 18),
              onPressed: onSelectSeparate == null
                  ? null
                  : () => onSelectSeparate!(
                        (
                          period: selectedPeriod,
                          section: ReportSection.salesSummary,
                        ),
                      ),
              child: Text('Sales & Revenue (${selectedPeriod.shortLabel})'),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.medication_outlined, size: 18),
              onPressed: onSelectSeparate == null
                  ? null
                  : () => onSelectSeparate!(
                        (
                          period: selectedPeriod,
                          section: ReportSection.topMedicines,
                        ),
                      ),
              child: Text(
                'Top Selling Medicines (${selectedPeriod.shortLabel})',
              ),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.inventory_2_outlined, size: 18),
              onPressed: onSelectSeparate == null
                  ? null
                  : () => onSelectSeparate!(
                        (
                          period: selectedPeriod,
                          section: ReportSection.inventoryValuation,
                        ),
                      ),
              child: const Text('Inventory Valuation (PDF)'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.label,
    required this.value,
    required this.detail,
    required this.color,
  });

  final String label;
  final String value;
  final String detail;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ValuationItem extends StatelessWidget {
  const _ValuationItem({
    required this.label,
    required this.value,
    this.badge,
  });

  final String label;
  final String value;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              badge!,
            ],
          ],
        ),
      ],
    );
  }
}
