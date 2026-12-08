import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/medicine.dart';

/// Modal dialog for adding or editing a medicine record (FR-10).
class MedicineFormDialog extends StatefulWidget {
  const MedicineFormDialog({
    super.key,
    this.initial,
    this.currencySymbol = 'LKR ',
  });

  final Medicine? initial;
  final String currencySymbol;

  @override
  State<MedicineFormDialog> createState() => _MedicineFormDialogState();
}

class _MedicineFormDialogState extends State<MedicineFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _genericCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _strengthCtrl;
  late final TextEditingController _manufacturerCtrl;
  late final TextEditingController _batchCtrl;
  late final TextEditingController _unitPriceCtrl;
  late final TextEditingController _costPriceCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _reorderCtrl;
  late final TextEditingController _descriptionCtrl;

  late String _category;
  late String _dosageForm;
  DateTime? _expiryDate;
  late bool _requiresPrescription;
  late bool _isActive;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final m = widget.initial;
    _nameCtrl = TextEditingController(text: m?.name ?? '');
    _genericCtrl = TextEditingController(text: m?.genericName ?? '');
    _barcodeCtrl = TextEditingController(text: m?.barcode ?? '');
    _strengthCtrl = TextEditingController(text: m?.strength ?? '');
    _manufacturerCtrl = TextEditingController(text: m?.manufacturer ?? '');
    _batchCtrl = TextEditingController(text: m?.batchNumber ?? '');
    _unitPriceCtrl = TextEditingController(
      text: m != null ? m.unitPrice.toStringAsFixed(2) : '',
    );
    _costPriceCtrl = TextEditingController(
      text: m != null ? m.costPrice.toStringAsFixed(2) : '0.00',
    );
    _stockCtrl = TextEditingController(
      text: m != null ? m.stockQuantity.toString() : '0',
    );
    _reorderCtrl = TextEditingController(
      text: m != null ? m.reorderLevel.toString() : '10',
    );
    _descriptionCtrl = TextEditingController(text: m?.description ?? '');

    _category = (m != null && kMedicineCategories.contains(m.category))
        ? m.category
        : kMedicineCategories.first;
    _dosageForm = (m != null && kDosageForms.contains(m.dosageForm))
        ? m.dosageForm
        : kDosageForms.first;
    _expiryDate = m?.expiryDate;
    _requiresPrescription = m?.requiresPrescription ?? false;
    _isActive = m?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _genericCtrl.dispose();
    _barcodeCtrl.dispose();
    _strengthCtrl.dispose();
    _manufacturerCtrl.dispose();
    _batchCtrl.dispose();
    _unitPriceCtrl.dispose();
    _costPriceCtrl.dispose();
    _stockCtrl.dispose();
    _reorderCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final initial = _expiryDate ?? now.add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 15),
    );
    if (picked != null) {
      setState(() => _expiryDate = picked);
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final input = MedicineInput(
      name: _nameCtrl.text.trim(),
      genericName: _genericCtrl.text.trim(),
      category: _category,
      barcode: _barcodeCtrl.text.trim().isEmpty ? null : _barcodeCtrl.text.trim(),
      dosageForm: _dosageForm,
      strength: _strengthCtrl.text.trim(),
      manufacturer: _manufacturerCtrl.text.trim(),
      batchNumber: _batchCtrl.text.trim(),
      expiryDate: _expiryDate,
      unitPrice: double.parse(_unitPriceCtrl.text.trim()),
      costPrice: double.tryParse(_costPriceCtrl.text.trim()) ?? 0.0,
      stockQuantity: int.parse(_stockCtrl.text.trim()),
      reorderLevel: int.tryParse(_reorderCtrl.text.trim()) ?? 10,
      requiresPrescription: _requiresPrescription,
      isActive: _isActive,
      description: _descriptionCtrl.text.trim(),
    );

    Navigator.of(context).pop(input);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Medicine' : 'Add New Medicine'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Medicine Name *',
                            hintText: 'e.g. Panadol 500mg',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Medicine name is required'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _genericCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Generic Name',
                            hintText: 'e.g. Paracetamol',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _category,
                          decoration: const InputDecoration(labelText: 'Category'),
                          items: kMedicineCategories
                              .map(
                                (c) => DropdownMenuItem(value: c, child: Text(c)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _category = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _dosageForm,
                          decoration: const InputDecoration(
                            labelText: 'Dosage Form',
                          ),
                          items: kDosageForms
                              .map(
                                (f) => DropdownMenuItem(value: f, child: Text(f)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _dosageForm = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _strengthCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Strength',
                            hintText: 'e.g. 500mg',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _barcodeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Barcode (Optional)',
                            hintText: 'e.g. 8901234560011',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _manufacturerCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Manufacturer',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _batchCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Batch Number',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _unitPriceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Unit Selling Price (${widget.currencySymbol.trim()}) *',
                          ),
                          validator: (v) {
                            final parsed = double.tryParse(v?.trim() ?? '');
                            if (parsed == null || parsed < 0) {
                              return 'Enter valid price';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _costPriceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Cost Price (${widget.currencySymbol.trim()})',
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return null;
                            final parsed = double.tryParse(v.trim());
                            if (parsed == null || parsed < 0) {
                              return 'Enter valid cost';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _stockCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Stock Quantity *',
                          ),
                          validator: (v) {
                            final parsed = int.tryParse(v?.trim() ?? '');
                            if (parsed == null || parsed < 0) {
                              return 'Enter >= 0';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _reorderCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Reorder Level',
                          ),
                          validator: (v) {
                            final parsed = int.tryParse(v?.trim() ?? '');
                            if (parsed == null || parsed < 0) {
                              return 'Enter >= 0';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickExpiryDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Expiry Date',
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_expiryDate != null)
                              IconButton(
                                tooltip: 'Clear date',
                                onPressed: () =>
                                    setState(() => _expiryDate = null),
                                icon: const Icon(Icons.clear_rounded, size: 18),
                              ),
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Icon(Icons.calendar_today_outlined, size: 18),
                            ),
                          ],
                        ),
                      ),
                      child: Text(
                        _expiryDate != null
                            ? Formatters.date(_expiryDate)
                            : 'Select expiry date',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descriptionCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description / Storage Notes',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Prescription Required (Rx)'),
                    value: _requiresPrescription,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) =>
                        setState(() => _requiresPrescription = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active (Available in POS)'),
                    value: _isActive,
                    activeThumbColor: AppColors.primary,
                    onChanged: (v) => setState(() => _isActive = v),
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
          icon: const Icon(Icons.save_outlined),
          label: Text(_isEditing ? 'Save Changes' : 'Add Medicine'),
        ),
      ],
    );
  }
}

/// Modal dialog for quick stock quantity adjustment with audit reason (FR-10).
class StockAdjustDialog extends StatefulWidget {
  const StockAdjustDialog({super.key, required this.medicine});

  final Medicine medicine;

  @override
  State<StockAdjustDialog> createState() => _StockAdjustDialogState();
}

class _StockAdjustDialogState extends State<StockAdjustDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qtyCtrl;
  final _reasonCtrl = TextEditingController(text: 'Stock restock');

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(
      text: widget.medicine.stockQuantity.toString(),
    );
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _delta(int change) {
    final current = int.tryParse(_qtyCtrl.text.trim()) ?? widget.medicine.stockQuantity;
    final next = (current + change).clamp(0, 999999);
    _qtyCtrl.text = next.toString();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Adjust Stock • ${widget.medicine.name}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current stock: ${widget.medicine.stockQuantity} units',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: const Text('+10'),
                    onPressed: () => _delta(10),
                  ),
                  ActionChip(
                    label: const Text('+50'),
                    onPressed: () => _delta(50),
                  ),
                  ActionChip(
                    label: const Text('+100'),
                    onPressed: () => _delta(100),
                  ),
                  ActionChip(
                    label: const Text('-1'),
                    onPressed: () => _delta(-1),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'New Stock Quantity *',
                ),
                validator: (v) {
                  final parsed = int.tryParse(v?.trim() ?? '');
                  if (parsed == null || parsed < 0) {
                    return 'Enter a valid quantity (>= 0)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Adjustment Reason *',
                  hintText: 'e.g. Supplier delivery, damaged items, recount',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Reason is required'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop((
              quantity: int.parse(_qtyCtrl.text.trim()),
              reason: _reasonCtrl.text.trim(),
            ));
          },
          child: const Text('Update Stock'),
        ),
      ],
    );
  }
}
