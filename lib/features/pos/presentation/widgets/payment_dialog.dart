import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/sale.dart';

/// Result returned by [PaymentDialog] when the cashier confirms payment.
class PaymentConfirmation {
  const PaymentConfirmation({
    required this.paymentMethod,
    required this.cashReceived,
    required this.cardAmount,
    required this.cardReference,
  });

  final PaymentMethod paymentMethod;
  final double cashReceived;
  final double cardAmount;
  final String cardReference;
}

/// Payment recording modal supporting Cash, Card, and Split payments (FR-06).
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({
    super.key,
    required this.totalAmount,
    this.currencySymbol = 'LKR ',
  });

  final double totalAmount;
  final String currencySymbol;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  PaymentMethod _method = PaymentMethod.cash;
  late final TextEditingController _cashCtrl;
  late final TextEditingController _cardCtrl;
  final _cardRefCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cashCtrl = TextEditingController(
      text: widget.totalAmount.toStringAsFixed(2),
    );
    _cardCtrl = TextEditingController(
      text: widget.totalAmount.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    _cardCtrl.dispose();
    _cardRefCtrl.dispose();
    super.dispose();
  }

  double get _cashValue => double.tryParse(_cashCtrl.text.trim()) ?? 0.0;
  double get _cardValue => double.tryParse(_cardCtrl.text.trim()) ?? 0.0;

  double get _changeDue {
    if (_method == PaymentMethod.cash) {
      return (_cashValue - widget.totalAmount).clamp(0.0, double.infinity);
    }
    if (_method == PaymentMethod.split) {
      return ((_cashValue + _cardValue) - widget.totalAmount)
          .clamp(0.0, double.infinity);
    }
    return 0.0;
  }

  void _onMethodChanged(PaymentMethod method) {
    setState(() {
      _method = method;
      if (method == PaymentMethod.cash) {
        _cashCtrl.text = widget.totalAmount.toStringAsFixed(2);
      } else if (method == PaymentMethod.card) {
        _cardCtrl.text = widget.totalAmount.toStringAsFixed(2);
      } else {
        final half = (widget.totalAmount / 2);
        _cashCtrl.text = half.toStringAsFixed(2);
        _cardCtrl.text = (widget.totalAmount - double.parse(half.toStringAsFixed(2)))
            .toStringAsFixed(2);
      }
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final confirmation = switch (_method) {
      PaymentMethod.cash => PaymentConfirmation(
          paymentMethod: PaymentMethod.cash,
          cashReceived: _cashValue,
          cardAmount: 0,
          cardReference: '',
        ),
      PaymentMethod.card => PaymentConfirmation(
          paymentMethod: PaymentMethod.card,
          cashReceived: 0,
          cardAmount: widget.totalAmount,
          cardReference: _cardRefCtrl.text.trim(),
        ),
      PaymentMethod.split => PaymentConfirmation(
          paymentMethod: PaymentMethod.split,
          cashReceived: _cashValue,
          cardAmount: _cardValue,
          cardReference: _cardRefCtrl.text.trim(),
        ),
    };

    Navigator.of(context).pop(confirmation);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quickCashAmounts = <double>{
      widget.totalAmount,
      500,
      1000,
      2000,
      5000,
    }.where((a) => a >= widget.totalAmount).toList()
      ..sort();

    return AlertDialog(
      title: const Text('Record Payment'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Due',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          Formatters.currency(
                            widget.totalAmount,
                            symbol: widget.currencySymbol,
                          ),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<PaymentMethod>(
                    segments: const [
                      ButtonSegment(
                        value: PaymentMethod.cash,
                        icon: Icon(Icons.payments_outlined),
                        label: Text('Cash'),
                      ),
                      ButtonSegment(
                        value: PaymentMethod.card,
                        icon: Icon(Icons.credit_card_rounded),
                        label: Text('Card'),
                      ),
                      ButtonSegment(
                        value: PaymentMethod.split,
                        icon: Icon(Icons.account_balance_wallet_outlined),
                        label: Text('Split'),
                      ),
                    ],
                    selected: {_method},
                    onSelectionChanged: (sel) => _onMethodChanged(sel.first),
                  ),
                  const SizedBox(height: 16),
                  if (_method == PaymentMethod.cash ||
                      _method == PaymentMethod.split) ...[
                    TextFormField(
                      controller: _cashCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _method == PaymentMethod.cash
                            ? 'Cash Received (${widget.currencySymbol.trim()})'
                            : 'Cash Portion (${widget.currencySymbol.trim()})',
                        prefixIcon: const Icon(Icons.payments_outlined),
                      ),
                      validator: (v) {
                        final parsed = double.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed < 0) {
                          return 'Enter a valid cash amount';
                        }
                        if (_method == PaymentMethod.cash &&
                            parsed + 0.001 < widget.totalAmount) {
                          return 'Cash received must cover the total due';
                        }
                        return null;
                      },
                    ),
                    if (_method == PaymentMethod.cash &&
                        quickCashAmounts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: quickCashAmounts
                            .map(
                              (amt) => ActionChip(
                                label: Text(
                                  amt == widget.totalAmount
                                      ? 'Exact'
                                      : Formatters.currency(
                                          amt,
                                          symbol: widget.currencySymbol,
                                        ),
                                ),
                                onPressed: () => setState(() {
                                  _cashCtrl.text = amt.toStringAsFixed(2);
                                }),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                  if (_method == PaymentMethod.card ||
                      _method == PaymentMethod.split) ...[
                    if (_method == PaymentMethod.split) ...[
                      TextFormField(
                        controller: _cardCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText:
                              'Card Portion (${widget.currencySymbol.trim()})',
                          prefixIcon: const Icon(Icons.credit_card_rounded),
                        ),
                        validator: (v) {
                          final parsed = double.tryParse(v?.trim() ?? '');
                          if (parsed == null || parsed < 0) {
                            return 'Enter a valid card amount';
                          }
                          if (_cashValue + parsed + 0.001 < widget.totalAmount) {
                            return 'Cash + Card must cover total due';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _cardRefCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Card Ref / Last 4 Digits (Optional)',
                        hintText: 'e.g. **** 4821 / Auth #9201',
                        prefixIcon: Icon(Icons.receipt_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_method != PaymentMethod.card)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Change Due',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            Formatters.currency(
                              _changeDue,
                              symbol: widget.currencySymbol,
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.check_circle_outline_rounded),
          label: const Text('Complete Sale'),
        ),
      ],
    );
  }
}
