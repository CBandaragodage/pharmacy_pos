/// Immutable pharmacy configuration stored in `public.pharmacy_settings`.
class PharmacySettings {
  const PharmacySettings({
    this.pharmacyName = 'PharmaCare POS',
    this.pharmacyAddress = '123 Galle Road, Colombo 03',
    this.pharmacyPhone = '+94 11 234 5678',
    this.receiptFooter =
        'Thank you for choosing PharmaCare! Wishing you good health.',
    this.currencySymbol = 'LKR ',
    this.taxRate = 0.0,
    this.lowStockThreshold = 10,
  });

  final String pharmacyName;
  final String pharmacyAddress;
  final String pharmacyPhone;
  final String receiptFooter;
  final String currencySymbol;
  final double taxRate;
  final int lowStockThreshold;

  factory PharmacySettings.fromJson(Map<String, dynamic> json) {
    return PharmacySettings(
      pharmacyName: (json['pharmacy_name'] as String?) ?? 'PharmaCare POS',
      pharmacyAddress: (json['pharmacy_address'] as String?) ?? '',
      pharmacyPhone: (json['pharmacy_phone'] as String?) ?? '',
      receiptFooter: (json['receipt_footer'] as String?) ?? '',
      currencySymbol: (json['currency_symbol'] as String?) ?? 'LKR ',
      taxRate: _toDouble(json['tax_rate']),
      lowStockThreshold: _toInt(json['low_stock_threshold'], fallback: 10),
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'pharmacy_name': pharmacyName.trim(),
      'pharmacy_address': pharmacyAddress.trim(),
      'pharmacy_phone': pharmacyPhone.trim(),
      'receipt_footer': receiptFooter.trim(),
      'currency_symbol': currencySymbol,
      'tax_rate': double.parse(taxRate.toStringAsFixed(2)),
      'low_stock_threshold': lowStockThreshold,
    };
  }

  PharmacySettings copyWith({
    String? pharmacyName,
    String? pharmacyAddress,
    String? pharmacyPhone,
    String? receiptFooter,
    String? currencySymbol,
    double? taxRate,
    int? lowStockThreshold,
  }) {
    return PharmacySettings(
      pharmacyName: pharmacyName ?? this.pharmacyName,
      pharmacyAddress: pharmacyAddress ?? this.pharmacyAddress,
      pharmacyPhone: pharmacyPhone ?? this.pharmacyPhone,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      taxRate: taxRate ?? this.taxRate,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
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
