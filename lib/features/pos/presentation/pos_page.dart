import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../admin/providers/admin_provider.dart';
import '../../medicines/domain/medicine.dart';
import '../../medicines/presentation/widgets/medicine_detail_dialog.dart';
import '../../medicines/providers/medicine_provider.dart';
import '../domain/cart_item.dart';
import '../domain/sale.dart';
import '../providers/pos_provider.dart';
import 'widgets/payment_dialog.dart';
import 'widgets/receipt_dialog.dart';

/// Main Point-of-Sale screen covering FR-03, FR-04, FR-05, FR-06, FR-07, FR-09.
class PosPage extends ConsumerStatefulWidget {
  const PosPage({super.key});

  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _searchCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();

  String _selectedCategory = 'All';
  bool _checkingOut = false;
  int _mobileTabIndex = 0; // 0 = Catalog, 1 = Cart

  @override
  void dispose() {
    _searchCtrl.dispose();
    _discountCtrl.dispose();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    super.dispose();
  }

  void _addMedicineToCart(Medicine medicine) {
    final result = ref.read(cartProvider.notifier).addMedicine(medicine);
    switch (result) {
      case CartAddResult.added:
        _showSnack('Added ${medicine.name} to cart.');
      case CartAddResult.incremented:
        break;
      case CartAddResult.outOfStock:
        _showSnack('${medicine.name} is out of stock.', isError: true);
      case CartAddResult.exceedsStock:
        _showSnack(
          'Only ${medicine.stockQuantity} units available for ${medicine.name}.',
          isError: true,
        );
      case CartAddResult.expired:
        _showSnack(
          '${medicine.name} is expired and cannot be dispensed.',
          isError: true,
        );
    }
  }

  Future<void> _handleBarcodeSubmit(
    String rawQuery,
    List<Medicine> medicines,
  ) async {
    final code = rawQuery.trim();
    if (code.isEmpty) return;

    Medicine? match;
    for (final m in medicines) {
      if ((m.barcode ?? '').trim().toLowerCase() == code.toLowerCase()) {
        match = m;
        break;
      }
    }

    match ??= await ref.read(medicineRepositoryProvider).findByBarcode(code);

    if (!mounted) return;
    if (match != null) {
      _addMedicineToCart(match);
      _searchCtrl.clear();
      setState(() {});
    } else {
      _showSnack('No active medicine found with barcode "$code".', isError: true);
    }
  }

  Future<void> _openBarcodePrompt(List<Medicine> medicines) async {
    final ctrl = TextEditingController();
    final barcode = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Barcode Lookup'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Scan or enter barcode',
            hintText: 'e.g. 8901234560011',
            prefixIcon: Icon(Icons.qr_code_scanner_rounded),
          ),
          onSubmitted: (val) => Navigator.of(ctx).pop(val),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Find & Add'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (barcode != null && barcode.trim().isNotEmpty) {
      await _handleBarcodeSubmit(barcode, medicines);
    }
  }

  Future<void> _checkout(PharmacySettings settings) async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty || _checkingOut) return;

    final confirmation = await showDialog<PaymentConfirmation>(
      context: context,
      builder: (_) => PaymentDialog(
        totalAmount: cart.totalAmount,
        currencySymbol: settings.currencySymbol,
      ),
    );
    if (confirmation == null) return;

    setState(() => _checkingOut = true);
    try {
      final request = CompleteSaleRequest(
        items: cart.items
            .map((i) => (medicineId: i.medicine.id, quantity: i.quantity))
            .toList(),
        paymentMethod: confirmation.paymentMethod,
        cashReceived: confirmation.cashReceived,
        cardAmount: confirmation.cardAmount,
        cardReference: confirmation.cardReference,
        discountAmount: cart.effectiveDiscount,
        taxRate: cart.taxRate,
        customerName: _customerNameCtrl.text.trim().isEmpty
            ? 'Walk-in Customer'
            : _customerNameCtrl.text.trim(),
        customerPhone: _customerPhoneCtrl.text.trim(),
        notes: cart.notes,
      );

      final sale = await ref.read(salesRepositoryProvider).completeSale(request);

      ref.read(cartProvider.notifier).clear();
      _discountCtrl.clear();
      _customerNameCtrl.clear();
      _customerPhoneCtrl.clear();

      // Immediately refresh medicine stock & sales history (FR-09 & FR-08).
      invalidateMedicineProviders(ref);
      invalidateSalesProviders(ref);

      if (!mounted) return;
      setState(() => _mobileTabIndex = 0);

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ReceiptDialog(sale: sale, settings: settings),
      );
    } catch (error) {
      _showSnack('Checkout failed: $error', isError: true);
    } finally {
      if (mounted) setState(() => _checkingOut = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.danger : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final medicinesAsync = ref.watch(activeMedicinesProvider);
    final cart = ref.watch(cartProvider);
    final settings =
        ref.watch(pharmacySettingsProvider).valueOrNull ?? const PharmacySettings();
    final theme = Theme.of(context);

    return medicinesAsync.when(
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
                'Unable to load medicines catalog',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(err.toString(), textAlign: TextAlign.center),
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
        final categories = <String>{
          'All',
          ...medicines.map((m) => m.category),
        }.toList()
          ..sort((a, b) => a == 'All' ? -1 : (b == 'All' ? 1 : a.compareTo(b)));

        final filtered = medicines.where((m) {
          if (_selectedCategory != 'All' && m.category != _selectedCategory) {
            return false;
          }
          return m.matchesQuery(_searchCtrl.text);
        }).toList();

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 960;

            final catalogPane = _CatalogPane(
              searchCtrl: _searchCtrl,
              categories: categories,
              selectedCategory: categories.contains(_selectedCategory)
                  ? _selectedCategory
                  : 'All',
              medicines: filtered,
              cart: cart,
              currencySymbol: settings.currencySymbol,
              onSearchChanged: (_) => setState(() {}),
              onSearchSubmitted: (q) => _handleBarcodeSubmit(q, medicines),
              onClearSearch: () {
                _searchCtrl.clear();
                setState(() {});
              },
              onBarcodeScanTap: () => _openBarcodePrompt(medicines),
              onCategorySelected: (c) => setState(() => _selectedCategory = c),
              onSelectMedicine: (m) => showDialog<void>(
                context: context,
                builder: (_) => MedicineDetailDialog(
                  medicine: m,
                  currencySymbol: settings.currencySymbol,
                  inCartQuantity: cart.quantityFor(m.id),
                  onAddToCart: () => _addMedicineToCart(m),
                ),
              ),
              onAddMedicine: _addMedicineToCart,
              onRefresh: () async {
                invalidateMedicineProviders(ref);
                await ref.read(activeMedicinesProvider.future);
              },
            );

            final cartPane = _CartPane(
              cart: cart,
              settings: settings,
              checkingOut: _checkingOut,
              discountCtrl: _discountCtrl,
              customerNameCtrl: _customerNameCtrl,
              customerPhoneCtrl: _customerPhoneCtrl,
              onSetQuantity: (id, qty) {
                final res = ref.read(cartProvider.notifier).setQuantity(id, qty);
                if (res == CartAddResult.exceedsStock) {
                  _showSnack('Reached maximum available stock.', isError: true);
                }
              },
              onRemoveItem: (id) =>
                  ref.read(cartProvider.notifier).removeItem(id),
              onDiscountChanged: (val) {
                final parsed = double.tryParse(val.trim()) ?? 0.0;
                ref.read(cartProvider.notifier).setDiscount(parsed);
              },
              onClearCart: () {
                ref.read(cartProvider.notifier).clear();
                _discountCtrl.clear();
                _customerNameCtrl.clear();
                _customerPhoneCtrl.clear();
              },
              onCheckout: () => _checkout(settings),
            );

            if (isWide) {
              return Row(
                children: [
                  Expanded(flex: 7, child: catalogPane),
                  const VerticalDivider(width: 1),
                  SizedBox(width: 410, child: cartPane),
                ],
              );
            }

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: SegmentedButton<int>(
                    segments: [
                      const ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.medication_outlined),
                        label: Text('Medicines'),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: const Icon(Icons.shopping_cart_outlined),
                        label: Text('Cart (${cart.totalItemCount})'),
                      ),
                    ],
                    selected: {_mobileTabIndex},
                    onSelectionChanged: (sel) =>
                        setState(() => _mobileTabIndex = sel.first),
                  ),
                ),
                Expanded(
                  child: _mobileTabIndex == 0 ? catalogPane : cartPane,
                ),
                if (_mobileTabIndex == 0 && !cart.isEmpty)
                  Material(
                    elevation: 4,
                    color: theme.colorScheme.surface,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: theme.colorScheme.outline),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${cart.totalItemCount} item(s) in cart',
                                  style: theme.textTheme.bodySmall,
                                ),
                                Text(
                                  Formatters.currency(
                                    cart.totalAmount,
                                    symbol: settings.currencySymbol,
                                  ),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: () =>
                                setState(() => _mobileTabIndex = 1),
                            icon: const Icon(Icons.shopping_cart_checkout_rounded),
                            label: const Text('View Cart'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _CatalogPane extends StatelessWidget {
  const _CatalogPane({
    required this.searchCtrl,
    required this.categories,
    required this.selectedCategory,
    required this.medicines,
    required this.cart,
    required this.currencySymbol,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
    required this.onClearSearch,
    required this.onBarcodeScanTap,
    required this.onCategorySelected,
    required this.onSelectMedicine,
    required this.onAddMedicine,
    required this.onRefresh,
  });

  final TextEditingController searchCtrl;
  final List<String> categories;
  final String selectedCategory;
  final List<Medicine> medicines;
  final CartState cart;
  final String currencySymbol;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
  final VoidCallback onClearSearch;
  final VoidCallback onBarcodeScanTap;
  final ValueChanged<String> onCategorySelected;
  final ValueChanged<Medicine> onSelectMedicine;
  final ValueChanged<Medicine> onAddMedicine;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: searchCtrl,
                      onChanged: onSearchChanged,
                      onSubmitted: onSearchSubmitted,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText:
                            'Search name, generic, category, or scan barcode...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: searchCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                onPressed: onClearSearch,
                                icon: const Icon(Icons.clear_rounded),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: onBarcodeScanTap,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Barcode'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: categories
                      .map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(cat),
                            selected: selectedCategory == cat,
                            onSelected: (_) => onCategorySelected(cat),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: medicines.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 80),
                      Center(
                        child: Text('No matching medicines found.'),
                      ),
                    ],
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final crossAxisCount = constraints.maxWidth >= 780
                          ? 3
                          : (constraints.maxWidth >= 480 ? 2 : 1);
                      if (crossAxisCount == 1) {
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                          itemCount: medicines.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) => _MedicinePosCard(
                            medicine: medicines[idx],
                            inCartQty: cart.quantityFor(medicines[idx].id),
                            currencySymbol: currencySymbol,
                            onTap: () => onSelectMedicine(medicines[idx]),
                            onAdd: () => onAddMedicine(medicines[idx]),
                          ),
                        );
                      }

                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: 196,
                        ),
                        itemCount: medicines.length,
                        itemBuilder: (_, idx) => _MedicinePosCard(
                          medicine: medicines[idx],
                          inCartQty: cart.quantityFor(medicines[idx].id),
                          currencySymbol: currencySymbol,
                          onTap: () => onSelectMedicine(medicines[idx]),
                          onAdd: () => onAddMedicine(medicines[idx]),
                        ),
                      );
                    },
                  ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          child: Text(
            'Tip: Tap a medicine card to inspect full details, batch, and expiry.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _MedicinePosCard extends StatelessWidget {
  const _MedicinePosCard({
    required this.medicine,
    required this.inCartQty,
    required this.currencySymbol,
    required this.onTap,
    required this.onAdd,
  });

  final Medicine medicine;
  final int inCartQty;
  final String currencySymbol;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSell =
        medicine.isActive && !medicine.isOutOfStock && !medicine.isExpired;
    final stockTone = medicine.isOutOfStock
        ? BadgeTone.danger
        : (medicine.isLowStock ? BadgeTone.warning : BadgeTone.success);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                        Text(
                          medicine.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          medicine.displaySubtitle.isEmpty
                              ? medicine.category
                              : medicine.displaySubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (inCartQty > 0) ...[
                    const SizedBox(width: 6),
                    StatusBadge(
                      label: 'x$inCartQty',
                      tone: BadgeTone.primary,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusBadge(
                    label: medicine.category,
                    tone: BadgeTone.neutral,
                  ),
                  StatusBadge(
                    label: medicine.isOutOfStock
                        ? 'Out of Stock'
                        : '${medicine.stockQuantity} left',
                    tone: stockTone,
                  ),
                  if (medicine.requiresPrescription)
                    const StatusBadge(label: 'Rx', tone: BadgeTone.info),
                  if (medicine.isExpired)
                    const StatusBadge(label: 'Expired', tone: BadgeTone.danger),
                ],
              ),
              const Spacer(),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    Formatters.currency(
                      medicine.unitPrice,
                      symbol: currencySymbol,
                    ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: canSell ? onAdd : null,
                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 17),
                    label: const Text('Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartPane extends StatelessWidget {
  const _CartPane({
    required this.cart,
    required this.settings,
    required this.checkingOut,
    required this.discountCtrl,
    required this.customerNameCtrl,
    required this.customerPhoneCtrl,
    required this.onSetQuantity,
    required this.onRemoveItem,
    required this.onDiscountChanged,
    required this.onClearCart,
    required this.onCheckout,
  });

  final CartState cart;
  final PharmacySettings settings;
  final bool checkingOut;
  final TextEditingController discountCtrl;
  final TextEditingController customerNameCtrl;
  final TextEditingController customerPhoneCtrl;
  final void Function(String medicineId, int qty) onSetQuantity;
  final ValueChanged<String> onRemoveItem;
  final ValueChanged<String> onDiscountChanged;
  final VoidCallback onClearCart;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sym = settings.currencySymbol;

    return Container(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_cart_rounded,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Billing Cart (${cart.totalItemCount})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!cart.isEmpty)
                  TextButton.icon(
                    onPressed: checkingOut ? null : onClearCart,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Clear'),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: cart.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.remove_shopping_cart_outlined,
                            size: 48,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Cart is empty',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Select medicines or scan a barcode to start billing.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: cart.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final item = cart.items[idx];
                      return _CartItemTile(
                        item: item,
                        currencySymbol: sym,
                        onDecrement: () =>
                            onSetQuantity(item.medicine.id, item.quantity - 1),
                        onIncrement: () =>
                            onSetQuantity(item.medicine.id, item.quantity + 1),
                        onRemove: () => onRemoveItem(item.medicine.id),
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: customerNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Customer (Optional)',
                          hintText: 'Walk-in Customer',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: discountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: onDiscountChanged,
                        decoration: InputDecoration(
                          labelText: 'Discount',
                          prefixText: sym,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Subtotal',
                  value: Formatters.currency(cart.subtotal, symbol: sym),
                ),
                if (cart.effectiveDiscount > 0)
                  _SummaryRow(
                    label: 'Discount',
                    value:
                        '-${Formatters.currency(cart.effectiveDiscount, symbol: sym)}',
                  ),
                if (cart.taxRate > 0)
                  _SummaryRow(
                    label: 'Tax (${cart.taxRate.toStringAsFixed(1)}%)',
                    value: Formatters.currency(cart.taxAmount, symbol: sym),
                  ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Amount',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      Formatters.currency(cart.totalAmount, symbol: sym),
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed:
                      cart.isEmpty || checkingOut ? null : onCheckout,
                  icon: checkingOut
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.payments_rounded),
                  label: Text(
                    checkingOut ? 'Processing...' : 'Proceed to Payment',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.item,
    required this.currencySymbol,
    required this.onDecrement,
    required this.onIncrement,
    required this.onRemove,
  });

  final CartItem item;
  final String currencySymbol;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.medicine.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove item',
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${Formatters.currency(item.unitPrice, symbol: currencySymbol)} each',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.outlined(
                    visualDensity: VisualDensity.compact,
                    onPressed: onDecrement,
                    icon: const Icon(Icons.remove_rounded, size: 16),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '${item.quantity}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    visualDensity: VisualDensity.compact,
                    onPressed: item.quantity < item.medicine.stockQuantity
                        ? onIncrement
                        : null,
                    icon: const Icon(Icons.add_rounded, size: 16),
                  ),
                ],
              ),
              Text(
                Formatters.currency(item.lineTotal, symbol: currencySymbol),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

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
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
