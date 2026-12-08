import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../admin/providers/admin_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../medicines/domain/medicine.dart';
import '../data/sales_repository.dart';
import '../domain/cart_item.dart';
import '../domain/sale.dart';

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  return SupabaseSalesRepository(Supabase.instance.client);
});

/// Immutable billing cart state (FR-05).
class CartState {
  const CartState({
    this.items = const [],
    this.discountAmount = 0.0,
    this.taxRate = 0.0,
    this.customerName = '',
    this.customerPhone = '',
    this.notes = '',
  });

  final List<CartItem> items;
  final double discountAmount;
  final double taxRate;
  final String customerName;
  final String customerPhone;
  final String notes;

  bool get isEmpty => items.isEmpty;

  int get totalItemCount => items.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal => double.parse(
        items.fold(0.0, (sum, item) => sum + item.lineTotal).toStringAsFixed(2),
      );

  double get effectiveDiscount =>
      double.parse(math.min(math.max(discountAmount, 0.0), subtotal).toStringAsFixed(2));

  double get taxableAmount =>
      double.parse((subtotal - effectiveDiscount).toStringAsFixed(2));

  double get taxAmount => double.parse(
        (taxableAmount * math.max(taxRate, 0.0) / 100.0).toStringAsFixed(2),
      );

  double get totalAmount =>
      double.parse((taxableAmount + taxAmount).toStringAsFixed(2));

  int quantityFor(String medicineId) {
    for (final item in items) {
      if (item.medicine.id == medicineId) return item.quantity;
    }
    return 0;
  }

  CartState copyWith({
    List<CartItem>? items,
    double? discountAmount,
    double? taxRate,
    String? customerName,
    String? customerPhone,
    String? notes,
  }) {
    return CartState(
      items: items ?? this.items,
      discountAmount: discountAmount ?? this.discountAmount,
      taxRate: taxRate ?? this.taxRate,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      notes: notes ?? this.notes,
    );
  }
}

/// Result returned when attempting to add or increment a medicine in the cart.
enum CartAddResult { added, incremented, outOfStock, exceedsStock, expired }

/// Manages the active POS billing cart (FR-05).
class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() {
    ref.listen<AsyncValue<dynamic>>(pharmacySettingsProvider, (_, next) {
      final settings = next.valueOrNull;
      if (settings != null) {
        state = state.copyWith(taxRate: settings.taxRate as double);
      }
    });
    final settings = ref.read(pharmacySettingsProvider).valueOrNull;
    return CartState(taxRate: settings?.taxRate ?? 0.0);
  }

  CartAddResult addMedicine(Medicine medicine) {
    if (!medicine.isActive || medicine.isOutOfStock) {
      return CartAddResult.outOfStock;
    }
    if (medicine.isExpired) {
      return CartAddResult.expired;
    }

    final existingIdx = state.items.indexWhere(
      (item) => item.medicine.id == medicine.id,
    );

    if (existingIdx == -1) {
      state = state.copyWith(
        items: [...state.items, CartItem(medicine: medicine, quantity: 1)],
      );
      return CartAddResult.added;
    }

    final existing = state.items[existingIdx];
    if (existing.quantity >= medicine.stockQuantity) {
      return CartAddResult.exceedsStock;
    }

    final updated = [...state.items];
    updated[existingIdx] = existing.copyWith(
      medicine: medicine,
      quantity: existing.quantity + 1,
    );
    state = state.copyWith(items: updated);
    return CartAddResult.incremented;
  }

  CartAddResult setQuantity(String medicineId, int newQuantity) {
    final idx = state.items.indexWhere((i) => i.medicine.id == medicineId);
    if (idx == -1) return CartAddResult.outOfStock;

    if (newQuantity <= 0) {
      removeItem(medicineId);
      return CartAddResult.incremented;
    }

    final item = state.items[idx];
    if (newQuantity > item.medicine.stockQuantity) {
      return CartAddResult.exceedsStock;
    }

    final updated = [...state.items];
    updated[idx] = item.copyWith(quantity: newQuantity);
    state = state.copyWith(items: updated);
    return CartAddResult.incremented;
  }

  void removeItem(String medicineId) {
    state = state.copyWith(
      items: state.items.where((i) => i.medicine.id != medicineId).toList(),
    );
  }

  void setDiscount(double amount) {
    state = state.copyWith(discountAmount: amount < 0 ? 0.0 : amount);
  }

  void setCustomer({String? name, String? phone}) {
    state = state.copyWith(
      customerName: name ?? state.customerName,
      customerPhone: phone ?? state.customerPhone,
    );
  }

  void setNotes(String notes) {
    state = state.copyWith(notes: notes);
  }

  void clear() {
    state = CartState(taxRate: state.taxRate);
  }
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(
  CartNotifier.new,
);

/// Fetches transactions for the current cashier (`/history`, `/summary`).
final ownSalesProvider = FutureProvider<List<Sale>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(salesRepositoryProvider).fetchSales(cashierId: user.id);
});

/// Fetches all transactions across the pharmacy (`/transactions`, `/dashboard`, `/reports`).
final allSalesProvider = FutureProvider<List<Sale>>((ref) async {
  return ref.watch(salesRepositoryProvider).fetchSales();
});

void invalidateSalesProviders(WidgetRef ref) {
  ref.invalidate(ownSalesProvider);
  ref.invalidate(allSalesProvider);
}
