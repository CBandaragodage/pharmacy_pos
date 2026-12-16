import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/features/admin/data/admin_repository.dart';
import 'package:pharmacy_pos/features/admin/domain/pharmacy_settings.dart';
import 'package:pharmacy_pos/features/admin/providers/admin_provider.dart';
import 'package:pharmacy_pos/features/auth/data/auth_repository.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';
import 'package:pharmacy_pos/features/medicines/data/medicine_repository.dart';
import 'package:pharmacy_pos/features/medicines/domain/medicine.dart';
import 'package:pharmacy_pos/features/medicines/presentation/inventory_page.dart';
import 'package:pharmacy_pos/features/medicines/presentation/expiry_management_page.dart';
import 'package:pharmacy_pos/features/medicines/providers/medicine_provider.dart';
import 'package:pharmacy_pos/features/pos/data/sales_repository.dart';
import 'package:pharmacy_pos/features/pos/domain/sale.dart';
import 'package:pharmacy_pos/features/pos/presentation/pos_page.dart';
import 'package:pharmacy_pos/features/pos/providers/pos_provider.dart';
import 'package:pharmacy_pos/features/transactions/presentation/transactions_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo(this.user);
  final AppUser user;

  @override
  Stream<sb.AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<AppUser?> fetchProfile({String? userId}) async => user;

  @override
  Future<AppUser?> getCurrentUser() async => user;

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async => user;

  @override
  Future<void> signOut({String reason = 'MANUAL'}) async {}
}

class _FakeAdminRepo implements AdminRepository {
  @override
  Future<List<AppUser>> fetchAllUsers() async => const [];

  @override
  Future<PharmacySettings> fetchSettings() async => const PharmacySettings();

  @override
  Future<PharmacySettings> updateSettings(PharmacySettings settings) async =>
      settings;

  @override
  Future<AppUser> updateUser({
    required String userId,
    required String fullName,
    required UserRole role,
    required bool isActive,
  }) => throw UnimplementedError();
}

class _InMemoryStore implements MedicineRepository, SalesRepository {
  _InMemoryStore(this.medicines);

  final List<Medicine> medicines;
  final List<Sale> sales = [];
  int _seq = 1;

  @override
  Future<List<Medicine>> fetchMedicines({bool includeInactive = false}) async {
    return medicines.where((m) => includeInactive || m.isActive).toList();
  }

  @override
  Future<Medicine?> findByBarcode(String barcode) async {
    for (final m in medicines) {
      if (m.isActive && m.barcode == barcode.trim()) return m;
    }
    return null;
  }

  @override
  Future<Medicine> createMedicine(MedicineInput input) async {
    final now = DateTime.now().toUtc();
    final created = Medicine(
      id: 'med-${medicines.length + 1}',
      name: input.name,
      genericName: input.genericName,
      category: input.category,
      barcode: input.barcode,
      dosageForm: input.dosageForm,
      strength: input.strength,
      manufacturer: input.manufacturer,
      batchNumber: input.batchNumber,
      expiryDate: input.expiryDate,
      unitPrice: input.unitPrice,
      costPrice: input.costPrice,
      stockQuantity: input.stockQuantity,
      reorderLevel: input.reorderLevel,
      requiresPrescription: input.requiresPrescription,
      isActive: input.isActive,
      description: input.description,
      createdAt: now,
      updatedAt: now,
    );
    medicines.add(created);
    return created;
  }

  @override
  Future<Medicine> updateMedicine(String id, MedicineInput input) async {
    final idx = medicines.indexWhere((m) => m.id == id);
    final updated = medicines[idx].copyWith(
      name: input.name,
      genericName: input.genericName,
      category: input.category,
      unitPrice: input.unitPrice,
      stockQuantity: input.stockQuantity,
    );
    medicines[idx] = updated;
    return updated;
  }

  @override
  Future<Medicine> adjustStock({
    required String medicineId,
    required int newQuantity,
    required String reason,
  }) async {
    final idx = medicines.indexWhere((m) => m.id == medicineId);
    final updated = medicines[idx].copyWith(stockQuantity: newQuantity);
    medicines[idx] = updated;
    return updated;
  }

  @override
  Future<Medicine> setMedicineActive({
    required String medicineId,
    required bool isActive,
  }) async {
    final idx = medicines.indexWhere((m) => m.id == medicineId);
    final updated = medicines[idx].copyWith(isActive: isActive);
    medicines[idx] = updated;
    return updated;
  }

  @override
  Future<Sale> completeSale(CompleteSaleRequest request) async {
    final saleItems = <SaleItem>[];
    var subtotal = 0.0;
    final saleId = 'sale-$_seq';
    final receiptNo = 'RCP-20261206-${_seq.toString().padLeft(4, '0')}';
    _seq++;

    for (final line in request.items) {
      final idx = medicines.indexWhere((m) => m.id == line.medicineId);
      final med = medicines[idx];
      final lineTotal = med.unitPrice * line.quantity;
      subtotal += lineTotal;
      medicines[idx] = med.copyWith(
        stockQuantity: med.stockQuantity - line.quantity,
      );
      saleItems.add(
        SaleItem(
          id: 'si-${saleItems.length + 1}',
          saleId: saleId,
          medicineId: med.id,
          medicineName: med.name,
          genericName: med.genericName,
          barcode: med.barcode ?? '',
          batchNumber: med.batchNumber,
          quantity: line.quantity,
          unitPrice: med.unitPrice,
          lineTotal: lineTotal,
        ),
      );
    }

    final total = subtotal - request.discountAmount;
    final change = request.paymentMethod == PaymentMethod.cash
        ? (request.cashReceived - total).clamp(0.0, double.infinity)
        : 0.0;

    final sale = Sale(
      id: saleId,
      receiptNumber: receiptNo,
      cashierId: 'uid-cashier',
      cashierName: 'Nimal Perera',
      customerName: request.customerName,
      customerPhone: request.customerPhone,
      subtotal: subtotal,
      discountAmount: request.discountAmount,
      taxAmount: 0,
      totalAmount: total,
      paymentMethod: request.paymentMethod,
      cashReceived: request.cashReceived,
      cardAmount: request.cardAmount,
      changeAmount: change,
      cardReference: request.cardReference,
      status: SaleStatus.completed,
      notes: request.notes,
      createdAt: DateTime.now().toUtc(),
      items: saleItems,
    );
    sales.insert(0, sale);
    return sale;
  }

  @override
  Future<List<Sale>> fetchSales({String? cashierId, int limit = 200}) async {
    return sales
        .where((s) => cashierId == null || s.cashierId == cashierId)
        .take(limit)
        .toList();
  }

  @override
  Future<Sale> voidSale({
    required String saleId,
    required String reason,
  }) async {
    final idx = sales.indexWhere((s) => s.id == saleId);
    final old = sales[idx];
    for (final item in old.items) {
      final mIdx = medicines.indexWhere((m) => m.id == item.medicineId);
      if (mIdx >= 0) {
        medicines[mIdx] = medicines[mIdx].copyWith(
          stockQuantity: medicines[mIdx].stockQuantity + item.quantity,
        );
      }
    }
    final voided = Sale(
      id: old.id,
      receiptNumber: old.receiptNumber,
      cashierId: old.cashierId,
      cashierName: old.cashierName,
      customerName: old.customerName,
      customerPhone: old.customerPhone,
      subtotal: old.subtotal,
      discountAmount: old.discountAmount,
      taxAmount: old.taxAmount,
      totalAmount: old.totalAmount,
      paymentMethod: old.paymentMethod,
      cashReceived: old.cashReceived,
      cardAmount: old.cardAmount,
      changeAmount: old.changeAmount,
      cardReference: old.cardReference,
      status: SaleStatus.voided,
      voidReason: reason,
      notes: old.notes,
      createdAt: old.createdAt,
      items: old.items,
    );
    sales[idx] = voided;
    return voided;
  }
}

void main() {
  final now = DateTime.utc(2026, 6, 1);

  List<Medicine> seedMedicines() => [
    Medicine(
      id: 'med-1',
      name: 'Panadol 500mg',
      genericName: 'Paracetamol',
      category: 'Analgesics',
      barcode: '8901234560011',
      dosageForm: 'Tablet',
      strength: '500mg',
      manufacturer: 'GSK',
      batchNumber: 'PAN-01',
      expiryDate: DateTime.now().add(const Duration(days: 180)),
      unitPrice: 15.0,
      costPrice: 10.0,
      stockQuantity: 20,
      reorderLevel: 5,
      requiresPrescription: false,
      isActive: true,
      description: 'Pain reliever',
      createdAt: now,
      updatedAt: now,
    ),
    Medicine(
      id: 'med-2',
      name: 'Amoxil 500mg',
      genericName: 'Amoxicillin',
      category: 'Antibiotics',
      barcode: '8901234560028',
      dosageForm: 'Capsule',
      strength: '500mg',
      manufacturer: 'GSK',
      batchNumber: 'AMX-02',
      expiryDate: DateTime.now().add(const Duration(days: 180)),
      unitPrice: 45.0,
      costPrice: 30.0,
      stockQuantity: 10,
      reorderLevel: 3,
      requiresPrescription: true,
      isActive: true,
      description: 'Antibiotic',
      createdAt: now,
      updatedAt: now,
    ),
  ];

  final adminUser = AppUser(
    id: 'uid-admin',
    fullName: 'Admin User',
    email: 'admin@pharmacy.lk',
    role: UserRole.admin,
    isActive: true,
    createdAt: now,
  );

  testWidgets(
    'POS checkout completes cash sale, shows receipt, and reduces stock',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final store = _InMemoryStore(seedMedicines());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_FakeAuthRepo(adminUser)),
            adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
            medicineRepositoryProvider.overrideWithValue(store),
            salesRepositoryProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(body: PosPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // FR-03 & FR-04: Both medicines visible with prices and stock
      expect(find.text('Panadol 500mg'), findsOneWidget);
      expect(find.text('20 left'), findsOneWidget);
      expect(find.text('Amoxil 500mg'), findsOneWidget);

      // Search by barcode
      await tester.enterText(find.byType(TextField).first, '8901234560028');
      await tester.pumpAndSettle();
      expect(find.text('Amoxil 500mg'), findsOneWidget);
      expect(find.text('Panadol 500mg'), findsNothing);

      // Clear search
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      // FR-05: Add Panadol 500mg to cart
      await tester.tap(find.widgetWithText(FilledButton, 'Add').first);
      await tester.pumpAndSettle();
      expect(find.text('Billing Cart (1)'), findsOneWidget);

      // FR-06: Proceed to payment
      await tester.tap(find.text('Proceed to Payment'));
      await tester.pumpAndSettle();
      expect(find.text('Record Payment'), findsOneWidget);

      await tester.tap(find.text('Complete Sale'));
      await tester.pumpAndSettle();

      // FR-07: Receipt dialog shown
      expect(find.text('Sales Receipt'), findsOneWidget);
      expect(find.text('RCP-20261206-0001'), findsOneWidget);

      // Close receipt and verify FR-09 stock automatically decreased 20 -> 19
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('19 left'), findsOneWidget);
    },
  );

  testWidgets('InventoryPage adds a new medicine (FR-10)', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = _InMemoryStore(seedMedicines());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(adminUser)),
          adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
          medicineRepositoryProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: InventoryPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Medicine'));
    await tester.pumpAndSettle();

    expect(find.text('Add New Medicine'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Medicine Name *'),
      'Vitamin C 500mg',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Unit Selling Price (LKR) *'),
      '25.00',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Stock Quantity *'),
      '50',
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Add Medicine'));
    await tester.pumpAndSettle();

    expect(find.text('Vitamin C 500mg'), findsOneWidget);
  });

  testWidgets('Inventory search filters medicines by batch number', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = _InMemoryStore(seedMedicines());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(adminUser)),
          adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
          medicineRepositoryProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: InventoryPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'AMX-02');
    await tester.pumpAndSettle();

    expect(find.text('Amoxil 500mg'), findsOneWidget);
    expect(find.text('Panadol 500mg'), findsNothing);
    expect(find.text('Batch: AMX-02'), findsOneWidget);
    expect(find.text('Stock: 10'), findsOneWidget);
  });

  testWidgets('Expiry management filters medicines by batch number', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = _InMemoryStore(seedMedicines());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(adminUser)),
          adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
          medicineRepositoryProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: ExpiryManagementPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'pan-01');
    await tester.pumpAndSettle();

    expect(find.text('Panadol 500mg'), findsOneWidget);
    expect(find.text('Amoxil 500mg'), findsNothing);
    expect(find.text('Batch: PAN-01'), findsOneWidget);
    expect(find.text('Stock: 20'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear batch search'));
    await tester.pumpAndSettle();
    expect(find.text('Panadol 500mg'), findsOneWidget);
    expect(find.text('Amoxil 500mg'), findsOneWidget);
  });

  testWidgets(
    'TransactionsPage displays sales history and voids sale (FR-08)',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final store = _InMemoryStore(seedMedicines());
      await store.completeSale(
        const CompleteSaleRequest(
          items: [(medicineId: 'med-1', quantity: 2)],
          paymentMethod: PaymentMethod.card,
          cardAmount: 30.0,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_FakeAuthRepo(adminUser)),
            adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
            medicineRepositoryProvider.overrideWithValue(store),
            salesRepositoryProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(body: TransactionsPage(ownOnly: false)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('RCP-20261206-0001'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);

      await tester.tap(find.text('Void Sale'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Void Reason *'),
        'Wrong item entered',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Void Sale'));
      await tester.pumpAndSettle();

      expect(find.text('Voided'), findsWidgets);
      expect(store.medicines.first.stockQuantity, 20);
    },
  );
}
