import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../admin/providers/admin_provider.dart';
import '../../auth/domain/user_role.dart';
import '../../auth/presentation/widgets/role_guard.dart';
import '../../medicines/providers/medicine_provider.dart';
import '../../pos/domain/sale.dart';
import '../../pos/presentation/widgets/receipt_dialog.dart';
import '../../pos/providers/pos_provider.dart';

enum _DateRangeFilter { today, week, month, all }

/// Completed and voided sales transaction history (FR-07, FR-08).
class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({
    super.key,
    required this.ownOnly,
  });

  final bool ownOnly;

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  final _searchCtrl = TextEditingController();
  SaleStatus? _statusFilter;
  PaymentMethod? _paymentFilter;
  _DateRangeFilter _dateFilter = _DateRangeFilter.all;
  bool _voiding = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _voidSale(Sale sale) async {
    final reasonCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.cancel_outlined, color: AppColors.danger),
        title: Text('Void ${sale.receiptNumber}?'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Voiding this transaction will automatically restore the sold quantities back into medicine stock.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: reasonCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Void Reason *',
                    hintText: 'e.g. Customer returned before leaving counter',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Please provide a reason'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(ctx).pop(reasonCtrl.text.trim());
              }
            },
            child: const Text('Void Sale'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();

    if (reason == null || reason.isEmpty) return;

    setState(() => _voiding = true);
    try {
      await ref
          .read(salesRepositoryProvider)
          .voidSale(saleId: sale.id, reason: reason);
      invalidateSalesProviders(ref);
      invalidateMedicineProviders(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sale ${sale.receiptNumber} voided and stock restored.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to void sale: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _voiding = false);
    }
  }

  bool _matchesDate(Sale sale) {
    final now = DateTime.now();
    final created = sale.createdAt.toLocal();
    return switch (_dateFilter) {
      _DateRangeFilter.today => created.year == now.year &&
          created.month == now.month &&
          created.day == now.day,
      _DateRangeFilter.week =>
        now.difference(created) <= const Duration(days: 7),
      _DateRangeFilter.month =>
        now.difference(created) <= const Duration(days: 30),
      _DateRangeFilter.all => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final salesAsync = widget.ownOnly
        ? ref.watch(ownSalesProvider)
        : ref.watch(allSalesProvider);
    final settings =
        ref.watch(pharmacySettingsProvider).valueOrNull ?? const PharmacySettings();
    final sym = settings.currencySymbol;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        invalidateSalesProviders(ref);
        await (widget.ownOnly
            ? ref.read(ownSalesProvider.future)
            : ref.read(allSalesProvider.future));
      },
      child: salesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: AppColors.danger,
                ),
                const SizedBox(height: 12),
                Text(
                  'Failed to load transactions',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(err.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => invalidateSalesProviders(ref),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (sales) {
          final query = _searchCtrl.text.trim().toLowerCase();
          final filtered = sales.where((s) {
            if (!_matchesDate(s)) return false;
            if (_statusFilter != null && s.status != _statusFilter) return false;
            if (_paymentFilter != null && s.paymentMethod != _paymentFilter) {
              return false;
            }
            if (query.isEmpty) return true;
            return s.receiptNumber.toLowerCase().contains(query) ||
                s.customerName.toLowerCase().contains(query) ||
                s.cashierName.toLowerCase().contains(query) ||
                s.items.any((i) => i.medicineName.toLowerCase().contains(query));
          }).toList();

          final completedFiltered =
              filtered.where((s) => s.status == SaleStatus.completed).toList();
          final totalRevenue = completedFiltered.fold<double>(
            0.0,
            (sum, s) => sum + s.totalAmount,
          );

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.ownOnly
                                    ? 'My Sales History'
                                    : 'All Transactions',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${completedFiltered.length} completed sale(s) • '
                                'Total ${Formatters.currency(totalRevenue, symbol: sym)}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          IconButton.outlined(
                            tooltip: 'Refresh',
                            onPressed: () => invalidateSalesProviders(ref),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                      if (_voiding) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                      ],
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText:
                              'Search receipt #, customer, cashier, or medicine...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final entry in {
                              _DateRangeFilter.today: 'Today',
                              _DateRangeFilter.week: '7 Days',
                              _DateRangeFilter.month: '30 Days',
                              _DateRangeFilter.all: 'All Time',
                            }.entries)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(entry.value),
                                  selected: _dateFilter == entry.key,
                                  onSelected: (_) =>
                                      setState(() => _dateFilter = entry.key),
                                ),
                              ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Cash'),
                              selected: _paymentFilter == PaymentMethod.cash,
                              onSelected: (sel) => setState(
                                () => _paymentFilter =
                                    sel ? PaymentMethod.cash : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Card'),
                              selected: _paymentFilter == PaymentMethod.card,
                              onSelected: (sel) => setState(
                                () => _paymentFilter =
                                    sel ? PaymentMethod.card : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Voided'),
                              selected: _statusFilter == SaleStatus.voided,
                              onSelected: (sel) => setState(
                                () => _statusFilter =
                                    sel ? SaleStatus.voided : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (filtered.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('No transactions match your filters.'),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final sale = filtered[idx];
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) => ReceiptDialog(
                              sale: sale,
                              settings: settings,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            sale.receiptNumber,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${Formatters.dateTime(sale.createdAt)} • ${sale.customerName}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                          if (!widget.ownOnly &&
                                              sale.cashierName.isNotEmpty)
                                            Text(
                                              'Cashier: ${sale.cashierName}',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      Formatters.currency(
                                        sale.totalAmount,
                                        symbol: sym,
                                      ),
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        color: sale.status == SaleStatus.voided
                                            ? AppColors.danger
                                            : AppColors.primary,
                                        fontWeight: FontWeight.w800,
                                        decoration:
                                            sale.status == SaleStatus.voided
                                                ? TextDecoration.lineThrough
                                                : null,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    StatusBadge(
                                      label: sale.status.label,
                                      tone: sale.status == SaleStatus.completed
                                          ? BadgeTone.success
                                          : BadgeTone.danger,
                                    ),
                                    StatusBadge(
                                      label: sale.paymentMethod.label,
                                      tone: BadgeTone.info,
                                    ),
                                    StatusBadge(
                                      label: '${sale.totalQuantity} item(s)',
                                      tone: BadgeTone.neutral,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 36),
                                      ),
                                      onPressed: () => showDialog<void>(
                                        context: context,
                                        builder: (_) => ReceiptDialog(
                                          sale: sale,
                                          settings: settings,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.receipt_long_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('View Receipt'),
                                    ),
                                    if (sale.status == SaleStatus.completed)
                                      RoleGuard(
                                        requiredPermission: Permission.voidSale,
                                        child: TextButton.icon(
                                          style: TextButton.styleFrom(
                                            foregroundColor: AppColors.danger,
                                          ),
                                          onPressed: _voiding
                                              ? null
                                              : () => _voidSale(sale),
                                          icon: const Icon(
                                            Icons.cancel_outlined,
                                            size: 18,
                                          ),
                                          label: const Text('Void Sale'),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
