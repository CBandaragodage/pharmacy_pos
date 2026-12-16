import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/expiry_helper.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/expiry_status_badge.dart';
import '../../../core/widgets/status_badge.dart';
import '../domain/medicine.dart';
import '../providers/medicine_provider.dart';

enum _ExpiryFilter { all, nearExpiry, expired }

/// Screen for monitoring medicine expiry dates and stock.
class ExpiryManagementPage extends ConsumerStatefulWidget {
  const ExpiryManagementPage({super.key});

  @override
  ConsumerState<ExpiryManagementPage> createState() =>
      _ExpiryManagementPageState();
}

class _ExpiryManagementPageState extends ConsumerState<ExpiryManagementPage> {
  final _batchSearchCtrl = TextEditingController();
  _ExpiryFilter _filter = _ExpiryFilter.all;

  @override
  void dispose() {
    _batchSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final medicinesAsync = ref.watch(allMedicinesProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        invalidateMedicineProviders(ref);
        await ref.read(allMedicinesProvider.future);
      },
      child: medicinesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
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
                  error.toString(),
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
          final nearExpiryCount = medicines.where((medicine) {
            return getExpiryStatus(medicine.expiryDate) ==
                ExpiryStatus.nearExpiry;
          }).length;
          final expiredCount = medicines.where((medicine) {
            return getExpiryStatus(medicine.expiryDate) == ExpiryStatus.expired;
          }).length;

          final batchQuery = _batchSearchCtrl.text.trim().toLowerCase();
          final filtered =
              medicines.where((medicine) {
                if (!medicine.batchNumber.toLowerCase().contains(batchQuery)) {
                  return false;
                }
                final status = getExpiryStatus(medicine.expiryDate);
                return switch (_filter) {
                  _ExpiryFilter.all => true,
                  _ExpiryFilter.nearExpiry => status == ExpiryStatus.nearExpiry,
                  _ExpiryFilter.expired => status == ExpiryStatus.expired,
                };
              }).toList()..sort((a, b) {
                final aStatus = getExpiryStatus(a.expiryDate);
                final bStatus = getExpiryStatus(b.expiryDate);
                final rank = {
                  ExpiryStatus.expired: 0,
                  ExpiryStatus.nearExpiry: 1,
                  ExpiryStatus.valid: 2,
                  ExpiryStatus.unknown: 3,
                };
                final rankComparison = rank[aStatus]!.compareTo(rank[bStatus]!);
                if (rankComparison != 0) {
                  return rankComparison;
                }
                if (a.expiryDate == null && b.expiryDate == null) {
                  return a.name.compareTo(b.name);
                }
                if (a.expiryDate == null) return 1;
                if (b.expiryDate == null) return -1;
                return a.expiryDate!.compareTo(b.expiryDate!);
              });

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              'Expiry Date Management',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Monitor medicine batches, expiry dates, and stock',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _batchSearchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Batch number',
                          hintText: 'Search by batch number',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _batchSearchCtrl.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear batch search',
                                  onPressed: () {
                                    _batchSearchCtrl.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text('All (${medicines.length})'),
                            selected: _filter == _ExpiryFilter.all,
                            onSelected: (_) {
                              setState(() => _filter = _ExpiryFilter.all);
                            },
                          ),
                          ChoiceChip(
                            label: Text('Near Expiry ($nearExpiryCount)'),
                            selected: _filter == _ExpiryFilter.nearExpiry,
                            onSelected: (_) {
                              setState(
                                () => _filter = _ExpiryFilter.nearExpiry,
                              );
                            },
                          ),
                          ChoiceChip(
                            label: Text('Expired ($expiredCount)'),
                            selected: _filter == _ExpiryFilter.expired,
                            onSelected: (_) {
                              setState(() => _filter = _ExpiryFilter.expired);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.event_available_outlined, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            _batchSearchCtrl.text.trim().isNotEmpty
                                ? 'No batches match your search.'
                                : _emptyMessage,
                            style: theme.textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      return _ExpiryMedicineCard(medicine: filtered[index]);
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  String get _emptyMessage {
    return switch (_filter) {
      _ExpiryFilter.all => 'No medicines found.',
      _ExpiryFilter.nearExpiry => 'No medicines are near expiry.',
      _ExpiryFilter.expired => 'No expired medicines.',
    };
  }
}

class _ExpiryMedicineCard extends StatelessWidget {
  const _ExpiryMedicineCard({required this.medicine});

  final Medicine medicine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = getExpiryStatus(medicine.expiryDate);
    final days = daysUntilExpiry(medicine.expiryDate);
    final batchNumber = medicine.batchNumber.trim();
    final stockTone = medicine.isOutOfStock
        ? BadgeTone.danger
        : (medicine.isLowStock ? BadgeTone.warning : BadgeTone.success);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    medicine.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ExpiryStatusBadge(expiryDate: medicine.expiryDate),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatusBadge(
                  label: 'Stock: ${medicine.stockQuantity}',
                  tone: stockTone,
                ),
                StatusBadge(
                  label: batchNumber.isNotEmpty
                      ? 'Batch: $batchNumber'
                      : 'Batch: Not set',
                  tone: BadgeTone.neutral,
                ),
                StatusBadge(
                  label: 'Expiry: ${Formatters.date(medicine.expiryDate)}',
                  tone: BadgeTone.neutral,
                  icon: Icons.calendar_today_outlined,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _dayStatusText(status, days),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: _dayStatusColor(context, status),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dayStatusText(ExpiryStatus status, int? days) {
    if (status == ExpiryStatus.unknown || days == null) {
      return 'Expiry date not set';
    }
    if (status == ExpiryStatus.expired) {
      final overdue = daysOverdue(medicine.expiryDate) ?? 0;
      if (overdue == 0) return 'Expired';
      return overdue == 1 ? 'Overdue by 1 day' : 'Overdue by $overdue days';
    }
    if (days == 0) {
      return 'Expires today';
    }
    if (days == 1) {
      return '1 day remaining';
    }
    return '$days days remaining';
  }

  Color _dayStatusColor(BuildContext context, ExpiryStatus status) {
    return switch (status) {
      ExpiryStatus.expired => AppColors.danger,
      ExpiryStatus.nearExpiry => AppColors.warning,
      ExpiryStatus.valid => AppColors.success,
      ExpiryStatus.unknown => Theme.of(context).colorScheme.onSurfaceVariant,
    };
  }
}
