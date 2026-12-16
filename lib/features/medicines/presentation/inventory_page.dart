import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/providers/admin_provider.dart';
import '../../auth/domain/user_role.dart';
import '../../auth/presentation/widgets/role_guard.dart';
import '../domain/medicine.dart';
import '../providers/medicine_provider.dart';
import 'widgets/low_stock_alert.dart';
import 'widgets/medicine_detail_dialog.dart';
import 'widgets/medicine_form_dialog.dart';

enum _InventoryFilter { all, lowStock, outOfStock, expiringSoon, inactive }

/// Medicine inventory & catalog management screen (FR-03, FR-04, FR-10).
class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  final _searchCtrl = TextEditingController();
  String _selectedCategory = 'All';
  _InventoryFilter _filter = _InventoryFilter.all;
  bool _busy = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _addMedicine(String currencySymbol) async {
    final input = await showDialog<MedicineInput>(
      context: context,
      builder: (_) => MedicineFormDialog(currencySymbol: currencySymbol),
    );
    if (input == null) return;

    await _runMutation(() async {
      await ref.read(medicineRepositoryProvider).createMedicine(input);
      invalidateMedicineProviders(ref);
      _showSnack('Medicine "${input.name}" added.');
    });
  }

  Future<void> _editMedicine(Medicine medicine, String currencySymbol) async {
    final input = await showDialog<MedicineInput>(
      context: context,
      builder: (_) =>
          MedicineFormDialog(initial: medicine, currencySymbol: currencySymbol),
    );
    if (input == null) return;

    await _runMutation(() async {
      await ref
          .read(medicineRepositoryProvider)
          .updateMedicine(medicine.id, input);
      invalidateMedicineProviders(ref);
      _showSnack('Medicine "${input.name}" updated.');
    });
  }

  Future<void> _adjustStock(Medicine medicine) async {
    final result = await showDialog<({int quantity, String reason})>(
      context: context,
      builder: (_) => StockAdjustDialog(medicine: medicine),
    );
    if (result == null) return;

    await _runMutation(() async {
      await ref
          .read(medicineRepositoryProvider)
          .adjustStock(
            medicineId: medicine.id,
            newQuantity: result.quantity,
            reason: result.reason,
          );
      invalidateMedicineProviders(ref);
      _showSnack('Stock for "${medicine.name}" updated to ${result.quantity}.');
    });
  }

  Future<void> _toggleActive(Medicine medicine) async {
    final nextState = !medicine.isActive;
    await _runMutation(() async {
      await ref
          .read(medicineRepositoryProvider)
          .setMedicineActive(medicineId: medicine.id, isActive: nextState);
      invalidateMedicineProviders(ref);
      _showSnack(
        '${medicine.name} ${nextState ? 'activated' : 'deactivated'}.',
      );
    });
  }

  Future<void> _runMutation(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Operation failed: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final medicinesAsync = ref.watch(allMedicinesProvider);
    final settings = ref.watch(pharmacySettingsProvider).valueOrNull;
    final currencySymbol = settings?.currencySymbol ?? 'LKR ';
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        invalidateMedicineProviders(ref);
        await ref.read(allMedicinesProvider.future);
      },
      child: medicinesAsync.when(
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
                  'Failed to load medicines',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  err.toString(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => invalidateMedicineProviders(ref),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (medicines) {
          final categories =
              <String>{'All', ...medicines.map((m) => m.category)}.toList()
                ..sort(
                  (a, b) => a == 'All' ? -1 : (b == 'All' ? 1 : a.compareTo(b)),
                );

          final query = _searchCtrl.text;
          final lowStockMedicines = medicines
              .where((m) => m.isActive && m.isLowStockOnly)
              .toList();
          final filtered = medicines.where((m) {
            if (!m.matchesQuery(query)) return false;
            if (_selectedCategory != 'All' && m.category != _selectedCategory) {
              return false;
            }
            return switch (_filter) {
              _InventoryFilter.all => true,
              _InventoryFilter.lowStock => m.isActive && m.isLowStockOnly,
              _InventoryFilter.outOfStock => m.isActive && m.isOutOfStock,
              _InventoryFilter.expiringSoon =>
                m.isActive && (m.isExpiringSoon || m.isExpired),
              _InventoryFilter.inactive => !m.isActive,
            };
          }).toList();

          final activeCount = medicines.where((m) => m.isActive).length;
          final lowStockCount = medicines
              .where((m) => m.isActive && m.isLowStockOnly)
              .length;
          final outOfStockCount = medicines
              .where((m) => m.isActive && m.isOutOfStock)
              .length;
          final expiringCount = medicines
              .where((m) => m.isActive && (m.isExpiringSoon || m.isExpired))
              .length;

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
                        runSpacing: 12,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Medicine Management',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Add, update, and monitor pharmacy stock & batch expiry',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          RoleGuard(
                            requiredPermission: Permission.adjustStock,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      context.push('/expiry-management'),
                                  icon: const Icon(
                                    Icons.event_busy_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Expiry Management'),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    backgroundColor: AppColors.warningLight,
                                    foregroundColor: AppColors.warning,
                                    side: BorderSide(
                                      color: AppColors.warning.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    textStyle: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _addMedicine(currencySymbol),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('Add Medicine'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_busy) const LinearProgressIndicator(),
                      if (_busy) const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _KpiChip(
                            label: 'Active SKUs',
                            value: '$activeCount',
                            icon: Icons.medication_rounded,
                            color: AppColors.primary,
                          ),
                          _KpiChip(
                            label: 'Low Stock',
                            value: '$lowStockCount',
                            icon: Icons.trending_down_rounded,
                            color: AppColors.warning,
                          ),
                          _KpiChip(
                            label: 'Out of Stock',
                            value: '$outOfStockCount',
                            icon: Icons.inventory_2_outlined,
                            color: AppColors.danger,
                          ),
                          _KpiChip(
                            label: 'Expiring / Expired',
                            value: '$expiringCount',
                            icon: Icons.event_busy_outlined,
                            color: AppColors.info,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      LowStockAlertView(
                        medicines: lowStockMedicines,
                        onTap: (medicine) => showDialog<void>(
                          context: context,
                          builder: (_) => MedicineDetailDialog(
                            medicine: medicine,
                            currencySymbol: currencySymbol,
                          ),
                        ),
                      ),
                      if (lowStockMedicines.isNotEmpty)
                        const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 680;
                          final searchField = TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Search medicine, category, barcode, or batch number...',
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
                          );

                          final categoryDropdown =
                              DropdownButtonFormField<String>(
                                initialValue:
                                    categories.contains(_selectedCategory)
                                    ? _selectedCategory
                                    : 'All',
                                decoration: const InputDecoration(
                                  labelText: 'Category',
                                ),
                                items: categories
                                    .map(
                                      (c) => DropdownMenuItem(
                                        value: c,
                                        child: Text(c),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _selectedCategory = v);
                                  }
                                },
                              );

                          if (wide) {
                            return Row(
                              children: [
                                Expanded(flex: 3, child: searchField),
                                const SizedBox(width: 12),
                                Expanded(flex: 1, child: categoryDropdown),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              searchField,
                              const SizedBox(height: 10),
                              categoryDropdown,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final entry in {
                              _InventoryFilter.all: 'All (${medicines.length})',
                              _InventoryFilter.lowStock:
                                  'Low Stock ($lowStockCount)',
                              _InventoryFilter.outOfStock:
                                  'Out of Stock ($outOfStockCount)',
                              _InventoryFilter.expiringSoon:
                                  'Expiring ($expiringCount)',
                              _InventoryFilter.inactive: 'Inactive',
                            }.entries)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(entry.value),
                                  selected: _filter == entry.key,
                                  onSelected: (_) =>
                                      setState(() => _filter = entry.key),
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
                      child: Text('No medicines match your current filters.'),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final m = filtered[index];
                      return _MedicineInventoryCard(
                        medicine: m,
                        currencySymbol: currencySymbol,
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => MedicineDetailDialog(
                            medicine: m,
                            currencySymbol: currencySymbol,
                          ),
                        ),
                        onEdit: () => _editMedicine(m, currencySymbol),
                        onAdjustStock: () => _adjustStock(m),
                        onToggleActive: () => _toggleActive(m),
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

class _KpiChip extends StatelessWidget {
  const _KpiChip({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 155),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MedicineInventoryCard extends StatelessWidget {
  const _MedicineInventoryCard({
    required this.medicine,
    required this.currencySymbol,
    required this.onTap,
    required this.onEdit,
    required this.onAdjustStock,
    required this.onToggleActive,
  });

  final Medicine medicine;
  final String currencySymbol;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onAdjustStock;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final batchNumber = medicine.batchNumber.trim();
    final stockTone = medicine.isOutOfStock
        ? BadgeTone.danger
        : (medicine.isLowStock ? BadgeTone.warning : BadgeTone.success);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                medicine.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (!medicine.isActive) ...[
                              const SizedBox(width: 8),
                              const StatusBadge(
                                label: 'Inactive',
                                tone: BadgeTone.neutral,
                              ),
                            ],
                          ],
                        ),
                        if (medicine.displaySubtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            medicine.displaySubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Formatters.currency(
                          medicine.unitPrice,
                          symbol: currencySymbol,
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Cost: ${Formatters.currency(medicine.costPrice, symbol: currencySymbol)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge(
                    label: medicine.category,
                    tone: BadgeTone.primary,
                  ),
                  StatusBadge(
                    label: 'Stock: ${medicine.stockQuantity}',
                    tone: stockTone,
                  ),
                  if (medicine.barcode != null)
                    StatusBadge(
                      label: medicine.barcode!,
                      tone: BadgeTone.neutral,
                      icon: Icons.qr_code_2_rounded,
                    ),
                  StatusBadge(
                    label: batchNumber.isNotEmpty
                        ? 'Batch: $batchNumber'
                        : 'Batch: Not set',
                    tone: BadgeTone.neutral,
                  ),
                  if (medicine.expiryDate != null)
                    StatusBadge(
                      label: 'Exp ${Formatters.date(medicine.expiryDate)}',
                      tone: medicine.isExpired
                          ? BadgeTone.danger
                          : (medicine.isExpiringSoon
                                ? BadgeTone.warning
                                : BadgeTone.neutral),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              RoleGuard(
                requiredPermission: Permission.adjustStock,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: onAdjustStock,
                      icon: const Icon(Icons.exposure_plus_1_rounded, size: 18),
                      label: const Text('Adjust Stock'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                    TextButton.icon(
                      onPressed: onToggleActive,
                      icon: Icon(
                        medicine.isActive
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                      label: Text(
                        medicine.isActive ? 'Deactivate' : 'Activate',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
