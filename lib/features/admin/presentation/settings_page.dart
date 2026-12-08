import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_button.dart';
import '../domain/pharmacy_settings.dart';
import '../providers/admin_provider.dart';

/// Admin-only pharmacy configuration screen (receipt header, tax rate, currency).
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController();
  final _taxCtrl = TextEditingController();
  final _lowStockCtrl = TextEditingController();

  bool _hydrated = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _footerCtrl.dispose();
    _currencyCtrl.dispose();
    _taxCtrl.dispose();
    _lowStockCtrl.dispose();
    super.dispose();
  }

  void _hydrate(PharmacySettings settings) {
    if (_hydrated) return;
    _hydrated = true;
    _nameCtrl.text = settings.pharmacyName;
    _addressCtrl.text = settings.pharmacyAddress;
    _phoneCtrl.text = settings.pharmacyPhone;
    _footerCtrl.text = settings.receiptFooter;
    _currencyCtrl.text = settings.currencySymbol;
    _taxCtrl.text = settings.taxRate.toStringAsFixed(2);
    _lowStockCtrl.text = settings.lowStockThreshold.toString();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving) return;

    setState(() => _saving = true);
    try {
      final updated = PharmacySettings(
        pharmacyName: _nameCtrl.text.trim(),
        pharmacyAddress: _addressCtrl.text.trim(),
        pharmacyPhone: _phoneCtrl.text.trim(),
        receiptFooter: _footerCtrl.text.trim(),
        currencySymbol: _currencyCtrl.text,
        taxRate: double.parse(_taxCtrl.text.trim()),
        lowStockThreshold: int.parse(_lowStockCtrl.text.trim()),
      );
      await ref.read(adminRepositoryProvider).updateSettings(updated);
      ref.invalidate(pharmacySettingsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pharmacy settings saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save settings: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(pharmacySettingsProvider);
    final theme = Theme.of(context);

    return settingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Failed to load settings: $e')),
      data: (settings) {
        _hydrate(settings);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Pharmacy Settings',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Configure receipt details, currency symbol, and tax rules',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Pharmacy Name *',
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Pharmacy name is required'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _addressCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Address',
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _phoneCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Phone Number',
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _footerCtrl,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'Receipt Footer Message',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _currencyCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Currency Prefix',
                                      hintText: 'LKR ',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _taxCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Default Tax Rate (%)',
                                    ),
                                    validator: (v) {
                                      final p = double.tryParse(v?.trim() ?? '');
                                      if (p == null || p < 0 || p > 100) {
                                        return 'Enter 0 - 100';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _lowStockCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Low Stock Alert',
                                    ),
                                    validator: (v) {
                                      final p = int.tryParse(v?.trim() ?? '');
                                      if (p == null || p < 0) {
                                        return 'Enter >= 0';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    AppButton(
                      label: 'Save Settings',
                      icon: Icons.save_outlined,
                      isLoading: _saving,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
