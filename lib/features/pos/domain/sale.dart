enum PaymentMethod {
  cash('cash', 'Cash'),
  card('card', 'Card'),
  split('split', 'Split (Cash + Card)');

  const PaymentMethod(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static PaymentMethod fromString(String? value) {
    return switch (value?.toLowerCase().trim()) {
      'card' => PaymentMethod.card,
      'split' => PaymentMethod.split,
      _ => PaymentMethod.cash,
    };
  }
}

enum SaleStatus {
  completed('completed', 'Completed'),
  voided('voided', 'Voided');

  const SaleStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static SaleStatus fromString(String? value) {
    return switch (value?.toLowerCase().trim()) {
      'voided' => SaleStatus.voided,
      _ => SaleStatus.completed,
    };
  }
}

/// Line item snapshot persisted in `public.sale_items` (FR-07, FR-08).
class SaleItem {
  const SaleItem({
    required this.id,
    required this.saleId,
    this.medicineId,
    required this.medicineName,
    required this.genericName,
    required this.barcode,
    required this.batchNumber,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String id;
  final String saleId;
  final String? medicineId;
  final String medicineName;
  final String genericName;
  final String barcode;
  final String batchNumber;
  final int quantity;
  final double unitPrice;
  final double lineTotal;

  factory SaleItem.fromJson(Map<String, dynamic> json) {
    return SaleItem(
      id: (json['id'] as String?) ?? '',
      saleId: (json['sale_id'] as String?) ?? '',
      medicineId: json['medicine_id'] as String?,
      medicineName: (json['medicine_name'] as String?) ?? '',
      genericName: (json['generic_name'] as String?) ?? '',
      barcode: (json['barcode'] as String?) ?? '',
      batchNumber: (json['batch_number'] as String?) ?? '',
      quantity: _toInt(json['quantity'], fallback: 1),
      unitPrice: _toDouble(json['unit_price']),
      lineTotal: _toDouble(json['line_total']),
    );
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }
}

/// Completed or voided sales transaction persisted in `public.sales`.
class Sale {
  const Sale({
    required this.id,
    required this.receiptNumber,
    required this.cashierId,
    required this.cashierName,
    required this.customerName,
    required this.customerPhone,
    required this.subtotal,
    required this.discountAmount,
    required this.taxAmount,
    required this.totalAmount,
    required this.paymentMethod,
    required this.cashReceived,
    required this.cardAmount,
    required this.changeAmount,
    required this.cardReference,
    required this.status,
    this.voidReason,
    this.voidedBy,
    this.voidedByName,
    this.voidedAt,
    required this.notes,
    required this.createdAt,
    this.items = const [],
  });

  final String id;
  final String receiptNumber;
  final String cashierId;
  final String cashierName;
  final String customerName;
  final String customerPhone;
  final double subtotal;
  final double discountAmount;
  final double taxAmount;
  final double totalAmount;
  final PaymentMethod paymentMethod;
  final double cashReceived;
  final double cardAmount;
  final double changeAmount;
  final String cardReference;
  final SaleStatus status;
  final String? voidReason;
  final String? voidedBy;
  final String? voidedByName;
  final DateTime? voidedAt;
  final String notes;
  final DateTime createdAt;
  final List<SaleItem> items;

  int get totalQuantity => items.fold(0, (sum, item) => sum + item.quantity);

  factory Sale.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] ?? json['sale_items']) as List<dynamic>?;
    final rawVoidedByUser = json['voided_by_user'];
    return Sale(
      id: json['id'] as String,
      receiptNumber: (json['receipt_number'] as String?) ?? '',
      cashierId: (json['cashier_id'] as String?) ?? '',
      cashierName: (json['cashier_name'] as String?) ?? '',
      customerName: (json['customer_name'] as String?) ?? 'Walk-in Customer',
      customerPhone: (json['customer_phone'] as String?) ?? '',
      subtotal: _toDouble(json['subtotal']),
      discountAmount: _toDouble(json['discount_amount']),
      taxAmount: _toDouble(json['tax_amount']),
      totalAmount: _toDouble(json['total_amount']),
      paymentMethod: PaymentMethod.fromString(json['payment_method'] as String?),
      cashReceived: _toDouble(json['cash_received']),
      cardAmount: _toDouble(json['card_amount']),
      changeAmount: _toDouble(json['change_amount']),
      cardReference: (json['card_reference'] as String?) ?? '',
      status: SaleStatus.fromString(json['status'] as String?),
      voidReason: json['void_reason'] as String?,
      voidedBy: json['voided_by'] as String?,
      voidedByName: rawVoidedByUser is Map
          ? rawVoidedByUser['full_name'] as String?
          : null,
      voidedAt: json['voided_at'] != null
          ? DateTime.tryParse(json['voided_at'].toString())
          : null,
      notes: (json['notes'] as String?) ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now().toUtc(),
      items: rawItems == null
          ? const []
          : rawItems
              .map((e) => SaleItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList(),
    );
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}

/// Request payload sent to `complete_sale` RPC.
class CompleteSaleRequest {
  const CompleteSaleRequest({
    required this.items,
    required this.paymentMethod,
    this.cashReceived = 0,
    this.cardAmount = 0,
    this.cardReference = '',
    this.discountAmount = 0,
    this.taxRate = 0,
    this.customerName = 'Walk-in Customer',
    this.customerPhone = '',
    this.notes = '',
  });

  final List<({String medicineId, int quantity})> items;
  final PaymentMethod paymentMethod;
  final double cashReceived;
  final double cardAmount;
  final String cardReference;
  final double discountAmount;
  final double taxRate;
  final String customerName;
  final String customerPhone;
  final String notes;
}
