/// Immutable domain model representing a row in `public.medicines`.
class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.genericName,
    required this.category,
    this.barcode,
    required this.dosageForm,
    required this.strength,
    required this.manufacturer,
    required this.batchNumber,
    this.expiryDate,
    required this.unitPrice,
    required this.costPrice,
    required this.stockQuantity,
    required this.reorderLevel,
    required this.requiresPrescription,
    required this.isActive,
    required this.description,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String genericName;
  final String category;
  final String? barcode;
  final String dosageForm;
  final String strength;
  final String manufacturer;
  final String batchNumber;
  final DateTime? expiryDate;
  final double unitPrice;
  final double costPrice;
  final int stockQuantity;
  final int reorderLevel;
  final bool requiresPrescription;
  final bool isActive;
  final String description;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOutOfStock => stockQuantity <= 0;

  static const int defaultMinimumStockThreshold = 10;

  int get minimumStockThreshold =>
      reorderLevel > 0 ? reorderLevel : defaultMinimumStockThreshold;

  bool get isLowStock => stockQuantity <= minimumStockThreshold;

  bool get isLowStockOnly => stockQuantity > 0 && isLowStock;

  bool get isExpired {
    final exp = expiryDate;
    if (exp == null) return false;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final expDate = DateTime(exp.year, exp.month, exp.day);
    return expDate.isBefore(todayDate);
  }

  bool get isExpiringSoon {
    final exp = expiryDate;
    if (exp == null || isExpired) return false;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final expDate = DateTime(exp.year, exp.month, exp.day);
    final diff = expDate.difference(todayDate).inDays;
    return diff >= 0 && diff <= 30;
  }

  String get displaySubtitle {
    final parts = <String>[
      if (genericName.trim().isNotEmpty) genericName.trim(),
      if (strength.trim().isNotEmpty) strength.trim(),
      if (dosageForm.trim().isNotEmpty) dosageForm.trim(),
    ];
    return parts.join(' • ');
  }

  /// Matches search query against medicine details, barcode, or batch number.
  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        genericName.toLowerCase().contains(q) ||
        category.toLowerCase().contains(q) ||
        (barcode?.toLowerCase().contains(q) ?? false) ||
        batchNumber.toLowerCase().contains(q);
  }

  factory Medicine.fromJson(Map<String, dynamic> json) {
    return Medicine(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      genericName: (json['generic_name'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'General',
      barcode: (json['barcode'] as String?)?.trim().isEmpty == true
          ? null
          : json['barcode'] as String?,
      dosageForm: (json['dosage_form'] as String?) ?? 'Tablet',
      strength: (json['strength'] as String?) ?? '',
      manufacturer: (json['manufacturer'] as String?) ?? '',
      batchNumber: (json['batch_number'] as String?) ?? '',
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'].toString())
          : null,
      unitPrice: _toDouble(json['unit_price']),
      costPrice: _toDouble(json['cost_price']),
      stockQuantity: _toInt(json['stock_quantity']),
      reorderLevel: _toInt(json['reorder_level'], fallback: 10),
      requiresPrescription: (json['requires_prescription'] as bool?) ?? false,
      isActive: (json['is_active'] as bool?) ?? true,
      description: (json['description'] as String?) ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now().toUtc(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'].toString())
          : DateTime.now().toUtc(),
    );
  }

  Medicine copyWith({
    String? id,
    String? name,
    String? genericName,
    String? category,
    String? barcode,
    bool clearBarcode = false,
    String? dosageForm,
    String? strength,
    String? manufacturer,
    String? batchNumber,
    DateTime? expiryDate,
    bool clearExpiryDate = false,
    double? unitPrice,
    double? costPrice,
    int? stockQuantity,
    int? reorderLevel,
    bool? requiresPrescription,
    bool? isActive,
    String? description,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Medicine(
      id: id ?? this.id,
      name: name ?? this.name,
      genericName: genericName ?? this.genericName,
      category: category ?? this.category,
      barcode: clearBarcode ? null : (barcode ?? this.barcode),
      dosageForm: dosageForm ?? this.dosageForm,
      strength: strength ?? this.strength,
      manufacturer: manufacturer ?? this.manufacturer,
      batchNumber: batchNumber ?? this.batchNumber,
      expiryDate: clearExpiryDate ? null : (expiryDate ?? this.expiryDate),
      unitPrice: unitPrice ?? this.unitPrice,
      costPrice: costPrice ?? this.costPrice,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      reorderLevel: reorderLevel ?? this.reorderLevel,
      requiresPrescription: requiresPrescription ?? this.requiresPrescription,
      isActive: isActive ?? this.isActive,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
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

/// Payload used when creating or updating a medicine record.
class MedicineInput {
  const MedicineInput({
    required this.name,
    required this.genericName,
    required this.category,
    this.barcode,
    required this.dosageForm,
    required this.strength,
    required this.manufacturer,
    required this.batchNumber,
    this.expiryDate,
    required this.unitPrice,
    required this.costPrice,
    required this.stockQuantity,
    required this.reorderLevel,
    required this.requiresPrescription,
    required this.isActive,
    required this.description,
  });

  final String name;
  final String genericName;
  final String category;
  final String? barcode;
  final String dosageForm;
  final String strength;
  final String manufacturer;
  final String batchNumber;
  final DateTime? expiryDate;
  final double unitPrice;
  final double costPrice;
  final int stockQuantity;
  final int reorderLevel;
  final bool requiresPrescription;
  final bool isActive;
  final String description;

  Map<String, dynamic> toDbMap() {
    final trimmedBarcode = barcode?.trim() ?? '';
    return {
      'name': name.trim(),
      'generic_name': genericName.trim(),
      'category': category.trim(),
      'barcode': trimmedBarcode.isEmpty ? null : trimmedBarcode,
      'dosage_form': dosageForm.trim(),
      'strength': strength.trim(),
      'manufacturer': manufacturer.trim(),
      'batch_number': batchNumber.trim(),
      'expiry_date': expiryDate != null
          ? '${expiryDate!.year.toString().padLeft(4, '0')}-'
                '${expiryDate!.month.toString().padLeft(2, '0')}-'
                '${expiryDate!.day.toString().padLeft(2, '0')}'
          : null,
      'unit_price': double.parse(unitPrice.toStringAsFixed(2)),
      'cost_price': double.parse(costPrice.toStringAsFixed(2)),
      'stock_quantity': stockQuantity,
      'reorder_level': reorderLevel,
      'requires_prescription': requiresPrescription,
      'is_active': isActive,
      'description': description.trim(),
    };
  }
}

const List<String> kMedicineCategories = [
  'Analgesics',
  'Antibiotics',
  'Antihistamines',
  'Cardiovascular',
  'Dermatology',
  'Diabetes',
  'First Aid',
  'Gastrointestinal',
  'Respiratory',
  'Vitamins',
  'Other',
];

const List<String> kDosageForms = [
  'Tablet',
  'Capsule',
  'Syrup',
  'Injection',
  'Inhaler',
  'Cream',
  'Ointment',
  'Drops',
  'Powder',
  'Solution',
  'Other',
];
