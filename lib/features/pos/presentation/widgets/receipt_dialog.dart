import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/receipt_printer.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../admin/domain/pharmacy_settings.dart';
import '../../domain/sale.dart';

/// Displays an itemized sales receipt with copy & print actions (FR-07).
class ReceiptDialog extends StatelessWidget {
  const ReceiptDialog({
    super.key,
    required this.sale,
    this.settings = const PharmacySettings(),
  });

  final Sale sale;
  final PharmacySettings settings;

  String buildPlainTextReceipt() {
    final sym = settings.currencySymbol;
    final lines = <String>[
      settings.pharmacyName,
      if (settings.pharmacyAddress.isNotEmpty) settings.pharmacyAddress,
      if (settings.pharmacyPhone.isNotEmpty) 'Tel: ${settings.pharmacyPhone}',
      '----------------------------------------',
      'Receipt #: ${sale.receiptNumber}',
      'Date     : ${Formatters.dateTime(sale.createdAt)}',
      'Cashier  : ${sale.cashierName}',
      'Customer : ${sale.customerName}',
      if (sale.status == SaleStatus.voided) 'STATUS   : *** VOIDED ***',
      '----------------------------------------',
      for (final item in sale.items) ...[
        item.medicineName,
        '  Batch: ${item.batchNumber.isEmpty ? 'Not recorded' : item.batchNumber}',
        '  ${item.quantity} x ${Formatters.currency(item.unitPrice, symbol: sym)}'
            ' | Subtotal: ${Formatters.currency(item.lineTotal, symbol: sym)}',
      ],
      '----------------------------------------',
      'Subtotal : ${Formatters.currency(sale.subtotal, symbol: sym)}',
      if (sale.discountAmount > 0)
        'Discount : -${Formatters.currency(sale.discountAmount, symbol: sym)}',
      if (sale.taxAmount > 0)
        'Tax      : ${Formatters.currency(sale.taxAmount, symbol: sym)}',
      'TOTAL    : ${Formatters.currency(sale.totalAmount, symbol: sym)}',
      'Payment  : ${sale.paymentMethod.label}',
      if (sale.cashReceived > 0)
        'Cash Paid: ${Formatters.currency(sale.cashReceived, symbol: sym)}',
      if (sale.cardAmount > 0)
        'Card Paid: ${Formatters.currency(sale.cardAmount, symbol: sym)}',
      if (sale.changeAmount > 0)
        'Change   : ${Formatters.currency(sale.changeAmount, symbol: sym)}',
      if (sale.cardReference.isNotEmpty) 'Card Ref : ${sale.cardReference}',
      if (sale.status == SaleStatus.voided) ...[
        'Voided by: ${sale.voidedByName ?? sale.voidedBy ?? 'Unknown'}',
        'Voided at: ${Formatters.dateTime(sale.voidedAt)}',
        'Void reason: ${sale.voidReason?.trim().isNotEmpty == true ? sale.voidReason : 'Not recorded'}',
      ],
      '----------------------------------------',
      if (settings.receiptFooter.isNotEmpty) settings.receiptFooter,
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sym = settings.currencySymbol;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
      title: Row(
        children: [
          const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Sales Receipt',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          StatusBadge(
            label: sale.status == SaleStatus.voided ? 'Voided' : 'Paid',
            tone: sale.status == SaleStatus.voided
                ? BadgeTone.danger
                : BadgeTone.success,
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    settings.pharmacyName,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (settings.pharmacyAddress.isNotEmpty)
                    Text(
                      settings.pharmacyAddress,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  if (settings.pharmacyPhone.isNotEmpty)
                    Text(
                      settings.pharmacyPhone,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  const Divider(height: 24),
                  _InfoLine(label: 'Receipt #', value: sale.receiptNumber),
                  _InfoLine(
                    label: 'Date',
                    value: Formatters.dateTime(sale.createdAt),
                  ),
                  _InfoLine(label: 'Cashier', value: sale.cashierName),
                  _InfoLine(label: 'Customer', value: sale.customerName),
                  if (sale.customerPhone.isNotEmpty)
                    _InfoLine(label: 'Phone', value: sale.customerPhone),
                  const Divider(height: 24),
                  for (final item in sale.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.medicineName,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${item.quantity} x ${Formatters.currency(item.unitPrice, symbol: sym)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  'Batch: ${item.batchNumber.isEmpty ? 'Not recorded' : item.batchNumber}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Subtotal',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                Formatters.currency(
                                  item.lineTotal,
                                  symbol: sym,
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 24),
                  _InfoLine(
                    label: 'Subtotal',
                    value: Formatters.currency(sale.subtotal, symbol: sym),
                  ),
                  if (sale.discountAmount > 0)
                    _InfoLine(
                      label: 'Discount',
                      value:
                          '-${Formatters.currency(sale.discountAmount, symbol: sym)}',
                    ),
                  if (sale.taxAmount > 0)
                    _InfoLine(
                      label: 'Tax',
                      value: Formatters.currency(sale.taxAmount, symbol: sym),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'TOTAL',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        Formatters.currency(sale.totalAmount, symbol: sym),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  _InfoLine(
                    label: 'Payment Method',
                    value: sale.paymentMethod.label,
                  ),
                  if (sale.cashReceived > 0)
                    _InfoLine(
                      label: 'Cash Received',
                      value:
                          Formatters.currency(sale.cashReceived, symbol: sym),
                    ),
                  if (sale.cardAmount > 0)
                    _InfoLine(
                      label: 'Card Amount',
                      value: Formatters.currency(sale.cardAmount, symbol: sym),
                    ),
                  if (sale.changeAmount > 0)
                    _InfoLine(
                      label: 'Change',
                      value:
                          Formatters.currency(sale.changeAmount, symbol: sym),
                    ),
                  if (sale.cardReference.isNotEmpty)
                    _InfoLine(label: 'Card Ref', value: sale.cardReference),
                  if (sale.status == SaleStatus.voided) ...[
                    const SizedBox(height: 8),
                    _InfoLine(
                      label: 'Voided by',
                      value: sale.voidedByName ?? sale.voidedBy ?? 'Unknown',
                    ),
                    _InfoLine(
                      label: 'Voided at',
                      value: Formatters.dateTime(sale.voidedAt),
                    ),
                    Text(
                      'Void Reason: ${sale.voidReason?.trim().isNotEmpty == true ? sale.voidReason : 'Not recorded'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (settings.receiptFooter.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      settings.receiptFooter,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(text: buildPlainTextReceipt()),
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Receipt copied to clipboard.')),
              );
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copy'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
          onPressed: () async {
            final printed = await printReceiptText(
              sale.receiptNumber,
              buildPlainTextReceipt(),
            );
            if (!printed && context.mounted) {
              await Clipboard.setData(
                ClipboardData(text: buildPlainTextReceipt()),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Direct browser print is available on Web; receipt copied to clipboard.',
                    ),
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('Print'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
