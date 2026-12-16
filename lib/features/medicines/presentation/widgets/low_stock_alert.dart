import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../domain/medicine.dart';

class LowStockAlertView extends StatelessWidget {
  const LowStockAlertView({super.key, required this.medicines, this.onTap});

  final List<Medicine> medicines;
  final void Function(Medicine medicine)? onTap;

  @override
  Widget build(BuildContext context) {
    if (medicines.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Low Stock Alerts',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StatusBadge(
                  label: '${medicines.length}',
                  tone: BadgeTone.warning,
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final medicine in medicines.take(8)) ...[
              InkWell(
                onTap: onTap != null ? () => onTap!(medicine) : null,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medicine.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _identifierText(medicine),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const StatusBadge(
                            label: 'Low Stock',
                            tone: BadgeTone.warning,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Stock: ${medicine.stockQuantity} / '
                            'Min: ${medicine.minimumStockThreshold}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (medicine != medicines.take(8).last) const Divider(height: 1),
            ],
          ],
        ),
      ),
    );
  }

  String _identifierText(Medicine medicine) {
    final identifiers = <String>[
      if (medicine.batchNumber.isNotEmpty) 'Batch ${medicine.batchNumber}',
      if (medicine.barcode != null && medicine.barcode!.isNotEmpty)
        'SKU ${medicine.barcode}',
    ];
    return identifiers.isEmpty ? 'No batch or SKU' : identifiers.join(' • ');
  }
}
