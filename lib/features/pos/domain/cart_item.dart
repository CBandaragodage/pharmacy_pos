import '../../medicines/domain/medicine.dart';

/// A single medicine line item inside the active POS billing cart (FR-05).
class CartItem {
  const CartItem({
    required this.medicine,
    required this.quantity,
  });

  final Medicine medicine;
  final int quantity;

  double get unitPrice => medicine.unitPrice;

  double get lineTotal =>
      double.parse((medicine.unitPrice * quantity).toStringAsFixed(2));

  CartItem copyWith({
    Medicine? medicine,
    int? quantity,
  }) {
    return CartItem(
      medicine: medicine ?? this.medicine,
      quantity: quantity ?? this.quantity,
    );
  }
}
