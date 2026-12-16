import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../admin/providers/admin_provider.dart';
import '../../auth/domain/user_role.dart';
import '../../auth/presentation/widgets/role_guard.dart';
import '../../medicines/presentation/widgets/low_stock_alert.dart';
import '../../medicines/providers/medicine_provider.dart';
import '../../pos/domain/sale.dart';
import '../../pos/presentation/widgets/receipt_dialog.dart';
import '../../pos/providers/pos_provider.dart';

/// Admin & Supervisor pharmacy dashboard displaying live KPIs and stock alerts.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medicinesAsync = ref.watch(allMedicinesProvider);
    final salesAsync = ref.watch(allSalesProvider);
    final settings =
        ref.watch(pharmacySettingsProvider).valueOrNull ??
        const PharmacySettings();
    final sym = settings.currencySymbol;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        invalidateMedicineProviders(ref);
        invalidateSalesProviders(ref);
        await Future.wait([
          ref.read(allMedicinesProvider.future),
          ref.read(allSalesProvider.future),
        ]);
      },
      child: ListView(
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
                    'Pharmacy Dashboard',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Live sales KPIs, low-stock alerts, and expiry monitoring',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  RoleGuard(
                    requiredPermission: Permission.sell,
                    child: FilledButton.icon(
                      onPressed: () => context.go('/dashboard/pos'),
                      icon: const Icon(Icons.point_of_sale_rounded),
                      label: const Text('Open POS'),
                    ),
                  ),
                  RoleGuard(
                    requiredPermission: Permission.viewInventory,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: () => context.go('/inventory'),
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: const Text('Manage Inventory'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          medicinesAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('Failed to load inventory: $e'),
            data: (medicines) {
              final sales = salesAsync.valueOrNull ?? const <Sale>[];
              final now = DateTime.now();
              final todayCompleted = sales.where((s) {
                if (s.status != SaleStatus.completed) return false;
                final local = s.createdAt.toLocal();
                return local.year == now.year &&
                    local.month == now.month &&
                    local.day == now.day;
              }).toList();

              final todayRevenue = todayCompleted.fold<double>(
                0.0,
                (sum, s) => sum + s.totalAmount,
              );
              final activeMeds = medicines.where((m) => m.isActive).toList();
              final lowStock = activeMeds
                  .where((m) => m.isLowStockOnly)
                  .toList();
              final outOfStock = activeMeds
                  .where((m) => m.isOutOfStock)
                  .toList();
              final expiring = activeMeds
                  .where((m) => m.isExpiringSoon || m.isExpired)
                  .toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _KpiCard(
                        title: "Today's Revenue",
                        value: Formatters.currency(todayRevenue, symbol: sym),
                        subtitle: '${todayCompleted.length} completed sale(s)',
                        icon: Icons.payments_rounded,
                        color: AppColors.primary,
                      ),
                      _KpiCard(
                        title: 'Active Medicines',
                        value: '${activeMeds.length}',
                        subtitle:
                            '${medicines.length - activeMeds.length} inactive',
                        icon: Icons.medication_rounded,
                        color: AppColors.info,
                      ),
                      _KpiCard(
                        title: 'Low / Out of Stock',
                        value: '${lowStock.length + outOfStock.length}',
                        subtitle:
                            '${outOfStock.length} out of stock • ${lowStock.length} low',
                        icon: Icons.warning_amber_rounded,
                        color: (lowStock.isEmpty && outOfStock.isEmpty)
                            ? AppColors.success
                            : AppColors.warning,
                      ),
                      _KpiCard(
                        title: 'Expiry Alerts',
                        value: '${expiring.length}',
                        subtitle: 'Expired or expiring within 30d',
                        icon: Icons.event_busy_outlined,
                        color: expiring.isEmpty
                            ? AppColors.success
                            : AppColors.danger,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  LowStockAlertView(
                    medicines: lowStock,
                    onTap: (_) => context.go('/inventory'),
                  ),
                  if (lowStock.isNotEmpty) const SizedBox(height: 20),
                  if (outOfStock.isNotEmpty || expiring.isNotEmpty) ...[
                    Text(
                      'Stock & Expiry Attention Needed',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Card(
                      child: Column(
                        children: [
                          for (final m in {
                            ...outOfStock,
                            ...expiring,
                          }.take(8))
                            ListTile(
                              leading: Icon(
                                m.isOutOfStock || m.isExpired
                                    ? Icons.error_outline_rounded
                                    : Icons.warning_amber_rounded,
                                color: m.isOutOfStock || m.isExpired
                                    ? AppColors.danger
                                    : AppColors.warning,
                              ),
                              title: Text(
                                m.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${m.category} • Stock: ${m.stockQuantity}'
                                '${m.expiryDate != null ? ' • Exp: ${Formatters.date(m.expiryDate)}' : ''}',
                              ),
                              trailing: StatusBadge(
                                label: m.isOutOfStock
                                    ? 'Out of Stock'
                                    : (m.isExpired
                                          ? 'Expired'
                                          : 'Expiring Soon'),
                                tone: m.isOutOfStock || m.isExpired
                                    ? BadgeTone.danger
                                    : BadgeTone.warning,
                              ),
                              onTap: () => context.go('/inventory'),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ],
              );
            },
          ),
          Text(
            'Recent Transactions',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          salesAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (e, _) => Text('Failed to load sales: $e'),
            data: (sales) {
              if (sales.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('No sales transactions recorded yet.'),
                    ),
                  ),
                );
              }

              return Card(
                child: Column(
                  children: [
                    for (final sale in sales.take(6))
                      ListTile(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              ReceiptDialog(sale: sale, settings: settings),
                        ),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.12,
                          ),
                          child: const Icon(
                            Icons.receipt_long_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          '${sale.receiptNumber} • ${sale.customerName}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${Formatters.dateTime(sale.createdAt)} • ${sale.cashierName} • ${sale.paymentMethod.label}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusBadge(
                              label: sale.status.label,
                              tone: sale.status == SaleStatus.completed
                                  ? BadgeTone.success
                                  : BadgeTone.danger,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              Formatters.currency(
                                sale.totalAmount,
                                symbol: sym,
                              ),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Icon(icon, color: color, size: 20),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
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
