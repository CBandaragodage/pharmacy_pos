import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../admin/providers/admin_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../pos/domain/sale.dart';
import '../../pos/presentation/widgets/receipt_dialog.dart';
import '../../pos/providers/pos_provider.dart';

/// Cashier daily shift summary screen displaying cash/card drawer totals.
class ShiftSummaryPage extends ConsumerWidget {
  const ShiftSummaryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final salesAsync = ref.watch(ownSalesProvider);
    final settings =
        ref.watch(pharmacySettingsProvider).valueOrNull ?? const PharmacySettings();
    final sym = settings.currencySymbol;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        invalidateSalesProviders(ref);
        await ref.read(ownSalesProvider.future);
      },
      child: salesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (sales) {
          final now = DateTime.now();
          final todaysSales = sales.where((s) {
            final local = s.createdAt.toLocal();
            return local.year == now.year &&
                local.month == now.month &&
                local.day == now.day;
          }).toList();

          final completed = todaysSales
              .where((s) => s.status == SaleStatus.completed)
              .toList();
          final voidedCount =
              todaysSales.where((s) => s.status == SaleStatus.voided).length;

          double totalRevenue = 0;
          double cashDrawerTotal = 0;
          double cardTotal = 0;
          for (final s in completed) {
            totalRevenue += s.totalAmount;
            if (s.paymentMethod == PaymentMethod.cash) {
              cashDrawerTotal += s.totalAmount;
            } else if (s.paymentMethod == PaymentMethod.card) {
              cardTotal += s.totalAmount;
            } else {
              final netCash = (s.cashReceived - s.changeAmount).clamp(0, s.totalAmount);
              cashDrawerTotal += netCash;
              cardTotal += (s.totalAmount - netCash).clamp(0, s.totalAmount);
            }
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Shift Summary • ${Formatters.date(now)}',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Cashier: ${user?.displayName ?? '-'}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _SummaryMetricCard(
                    title: "Today's Revenue",
                    value: Formatters.currency(totalRevenue, symbol: sym),
                    icon: Icons.attach_money_rounded,
                    color: AppColors.primary,
                  ),
                  _SummaryMetricCard(
                    title: 'Cash in Drawer',
                    value: Formatters.currency(cashDrawerTotal, symbol: sym),
                    icon: Icons.payments_outlined,
                    color: AppColors.success,
                  ),
                  _SummaryMetricCard(
                    title: 'Card Payments',
                    value: Formatters.currency(cardTotal, symbol: sym),
                    icon: Icons.credit_card_rounded,
                    color: AppColors.info,
                  ),
                  _SummaryMetricCard(
                    title: 'Completed / Voided',
                    value: '${completed.length} / $voidedCount',
                    icon: Icons.receipt_long_rounded,
                    color: AppColors.warning,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                "Today's Receipts",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (todaysSales.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('No transactions recorded today yet.'),
                    ),
                  ),
                )
              else
                for (final sale in todaysSales)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => ReceiptDialog(
                            sale: sale,
                            settings: settings,
                          ),
                        ),
                        title: Text(
                          sale.receiptNumber,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${Formatters.dateTime(sale.createdAt)} • ${sale.paymentMethod.label}',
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
                              Formatters.currency(sale.totalAmount, symbol: sym),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 220,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 10),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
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
