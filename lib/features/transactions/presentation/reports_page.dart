import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../admin/providers/admin_provider.dart';
import '../../medicines/providers/medicine_provider.dart';
import '../../pos/domain/sale.dart';
import '../../pos/providers/pos_provider.dart';

enum _ReportPeriod { today, week, month, all }

/// Revenue, payment method breakdown, top medicines, and inventory valuation report.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  _ReportPeriod _period = _ReportPeriod.month;

  bool _inPeriod(Sale s) {
    final now = DateTime.now();
    final local = s.createdAt.toLocal();
    return switch (_period) {
      _ReportPeriod.today => local.year == now.year &&
          local.month == now.month &&
          local.day == now.day,
      _ReportPeriod.week => now.difference(local) <= const Duration(days: 7),
      _ReportPeriod.month => now.difference(local) <= const Duration(days: 30),
      _ReportPeriod.all => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final salesAsync = ref.watch(allSalesProvider);
    final medicinesAsync = ref.watch(allMedicinesProvider);
    final settings =
        ref.watch(pharmacySettingsProvider).valueOrNull ?? const PharmacySettings();
    final sym = settings.currencySymbol;
    final theme = Theme.of(context);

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
            SegmentedButton<_ReportPeriod>(
              segments: const [
                ButtonSegment(value: _ReportPeriod.today, label: Text('Today')),
                ButtonSegment(value: _ReportPeriod.week, label: Text('7D')),
                ButtonSegment(value: _ReportPeriod.month, label: Text('30D')),
                ButtonSegment(value: _ReportPeriod.all, label: Text('All')),
              ],
              selected: {_period},
              onSelectionChanged: (sel) =>
                  setState(() => _period = sel.first),
            ),
          ],
        ),
        const SizedBox(height: 18),
        salesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Failed to load sales report: $e'),
          data: (sales) {
            final scoped = sales.where(_inPeriod).toList();
            final completed =
                scoped.where((s) => s.status == SaleStatus.completed).toList();
            final voided =
                scoped.where((s) => s.status == SaleStatus.voided).toList();

            double grossRevenue = 0;
            double cashRevenue = 0;
            double cardRevenue = 0;
            double totalDiscount = 0;
            double totalTax = 0;

            final medicineTotals =
                <String, ({String name, int qty, double revenue})>{};

            for (final sale in completed) {
              grossRevenue += sale.totalAmount;
              totalDiscount += sale.discountAmount;
              totalTax += sale.taxAmount;
              if (sale.paymentMethod == PaymentMethod.cash) {
                cashRevenue += sale.totalAmount;
              } else if (sale.paymentMethod == PaymentMethod.card) {
                cardRevenue += sale.totalAmount;
              } else {
                final netCash =
                    (sale.cashReceived - sale.changeAmount).clamp(0, sale.totalAmount);
                cashRevenue += netCash;
                cardRevenue += (sale.totalAmount - netCash).clamp(0, sale.totalAmount);
              }

              for (final item in sale.items) {
                final key = item.medicineId ?? item.medicineName;
                final prev = medicineTotals[key];
                medicineTotals[key] = (
                  name: item.medicineName,
                  qty: (prev?.qty ?? 0) + item.quantity,
                  revenue: (prev?.revenue ?? 0.0) + item.lineTotal,
                );
              }
            }

            final topMedicines = medicineTotals.values.toList()
              ..sort((a, b) => b.revenue.compareTo(a.revenue));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _ReportCard(
                      label: 'Net Sales Revenue',
                      value: Formatters.currency(grossRevenue, symbol: sym),
                      detail:
                          '${completed.length} completed • ${voided.length} voided',
                      color: AppColors.primary,
                    ),
                    _ReportCard(
                      label: 'Cash Collected',
                      value: Formatters.currency(cashRevenue, symbol: sym),
                      detail: 'Counter cash payments',
                      color: AppColors.success,
                    ),
                    _ReportCard(
                      label: 'Card Collected',
                      value: Formatters.currency(cardRevenue, symbol: sym),
                      detail: 'POS card terminals',
                      color: AppColors.info,
                    ),
                    _ReportCard(
                      label: 'Discounts / Tax',
                      value: Formatters.currency(totalDiscount, symbol: sym),
                      detail: 'Tax: ${Formatters.currency(totalTax, symbol: sym)}',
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
                if (topMedicines.isEmpty)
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
                        for (final entry in topMedicines.take(10))
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  AppColors.primary.withValues(alpha: 0.12),
                              child: Text(
                                '${entry.qty}',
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
                            subtitle: Text('${entry.qty} unit(s) dispensed'),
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
            final active = medicines.where((m) => m.isActive).toList();
            final totalUnits =
                active.fold<int>(0, (sum, m) => sum + m.stockQuantity);
            final retailValue = active.fold<double>(
              0.0,
              (sum, m) => sum + (m.unitPrice * m.stockQuantity),
            );
            final costValue = active.fold<double>(
              0.0,
              (sum, m) => sum + (m.costPrice * m.stockQuantity),
            );
            final potentialMargin = retailValue - costValue;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _ValuationItem(
                      label: 'Total Units in Stock',
                      value: '$totalUnits units',
                    ),
                    _ValuationItem(
                      label: 'Total Cost Value',
                      value: Formatters.currency(costValue, symbol: sym),
                    ),
                    _ValuationItem(
                      label: 'Total Retail Value',
                      value: Formatters.currency(retailValue, symbol: sym),
                    ),
                    _ValuationItem(
                      label: 'Estimated Margin',
                      value: Formatters.currency(potentialMargin, symbol: sym),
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
