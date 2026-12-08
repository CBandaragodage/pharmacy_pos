import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../domain/medicine.dart';

/// Displays complete medicine metadata, pricing, batch/expiry, and stock (FR-04).
class MedicineDetailDialog extends StatelessWidget {
  const MedicineDetailDialog({
    super.key,
    required this.medicine,
    this.currencySymbol = 'LKR ',
    this.onAddToCart,
    this.inCartQuantity = 0,
  });

  final Medicine medicine;
  final String currencySymbol;
  final VoidCallback? onAddToCart;
  final int inCartQuantity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSell =
        medicine.isActive && !medicine.isOutOfStock && !medicine.isExpired;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.medication_rounded,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  medicine.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (medicine.displaySubtitle.isNotEmpty)
                  Text(
                    medicine.displaySubtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusBadge(
                    label: medicine.category,
                    tone: BadgeTone.primary,
                  ),
                  _stockBadge(medicine),
                  if (medicine.requiresPrescription)
                    const StatusBadge(
                      label: 'Rx Required',
                      tone: BadgeTone.info,
                      icon: Icons.medical_information_outlined,
                    ),
                  if (medicine.isExpired)
                    const StatusBadge(
                      label: 'Expired',
                      tone: BadgeTone.danger,
                      icon: Icons.warning_amber_rounded,
                    )
                  else if (medicine.isExpiringSoon)
                    const StatusBadge(
                      label: 'Expiring Soon',
                      tone: BadgeTone.warning,
                      icon: Icons.schedule_rounded,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unit Price',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          Formatters.currency(
                            medicine.unitPrice,
                            symbol: currencySymbol,
                          ),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Available Stock',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${medicine.stockQuantity} units',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _DetailRow(
                label: 'Generic Name',
                value: medicine.genericName.isEmpty ? '-' : medicine.genericName,
              ),
              _DetailRow(
                label: 'Barcode',
                value: medicine.barcode ?? '-',
              ),
              _DetailRow(
                label: 'Dosage & Strength',
                value: [medicine.strength, medicine.dosageForm]
                    .where((s) => s.trim().isNotEmpty)
                    .join(' • '),
              ),
              _DetailRow(
                label: 'Manufacturer',
                value:
                    medicine.manufacturer.isEmpty ? '-' : medicine.manufacturer,
              ),
              _DetailRow(
                label: 'Batch Number',
                value:
                    medicine.batchNumber.isEmpty ? '-' : medicine.batchNumber,
              ),
              _DetailRow(
                label: 'Expiry Date',
                value: Formatters.date(medicine.expiryDate),
              ),
              if (medicine.description.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Notes / Description',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(medicine.description, style: theme.textTheme.bodyMedium),
              ],
              if (inCartQuantity > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'Currently in cart: $inCartQuantity',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (onAddToCart != null)
          FilledButton.icon(
            onPressed: canSell
                ? () {
                    Navigator.of(context).pop();
                    onAddToCart!();
                  }
                : null,
            icon: const Icon(Icons.add_shopping_cart_rounded),
            label: Text(
              medicine.isOutOfStock
                  ? 'Out of Stock'
                  : (medicine.isExpired ? 'Expired' : 'Add to Cart'),
            ),
          ),
      ],
    );
  }

  StatusBadge _stockBadge(Medicine medicine) {
    if (medicine.isOutOfStock) {
      return const StatusBadge(
        label: 'Out of Stock',
        tone: BadgeTone.danger,
      );
    }
    if (medicine.isLowStock) {
      return StatusBadge(
        label: 'Low Stock (${medicine.stockQuantity})',
        tone: BadgeTone.warning,
      );
    }
    return StatusBadge(
      label: 'In Stock (${medicine.stockQuantity})',
      tone: BadgeTone.success,
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
