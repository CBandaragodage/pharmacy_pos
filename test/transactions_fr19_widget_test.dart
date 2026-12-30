import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/admin/domain/pharmacy_settings.dart';
import 'package:pharmacy_pos/features/admin/providers/admin_provider.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';
import 'package:pharmacy_pos/features/pos/data/sales_repository.dart';
import 'package:pharmacy_pos/features/pos/domain/sale.dart';
import 'package:pharmacy_pos/features/pos/providers/pos_provider.dart';
import 'package:pharmacy_pos/features/transactions/presentation/transactions_page.dart';

class _TransactionsRepository implements SalesRepository {
  _TransactionsRepository(this.sales, {this.voidError});

  final List<Sale> sales;
  final String? voidError;
  int fetchCalls = 0;
  int voidCalls = 0;

  @override
  Future<List<Sale>> fetchSales({String? cashierId, int limit = 200}) async {
    fetchCalls++;
    return sales
        .where((sale) => cashierId == null || sale.cashierId == cashierId)
        .take(limit)
        .toList();
  }

  @override
  Future<Sale> completeSale(CompleteSaleRequest request) =>
      throw UnimplementedError();

  @override
  Future<Sale> voidSale({
    required String saleId,
    required String reason,
  }) async {
    voidCalls++;
    if (voidError != null) throw StateError(voidError!);
    final index = sales.indexWhere((sale) => sale.id == saleId);
    if (index < 0 || sales[index].status == SaleStatus.voided) {
      throw StateError('Only completed sales can be voided.');
    }

    final old = sales[index];
    final updated = Sale(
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
      voidedBy: 'supervisor-id',
      voidedByName: 'Supervisor User',
      voidedAt: DateTime(2026, 12, 2, 10, 30),
      notes: old.notes,
      createdAt: old.createdAt,
      items: old.items,
    );
    sales[index] = updated;
    return updated;
  }
}

void main() {
  final completed = _sale();

  Future<void> pumpPage(
    WidgetTester tester, {
    required AppUser user,
    required _TransactionsRepository repository,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
          salesRepositoryProvider.overrideWithValue(repository),
          pharmacySettingsProvider.overrideWith(
            (ref) async => const PharmacySettings(),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TransactionsPage(ownOnly: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists completed and voided sales and shows item/void details', (
    tester,
  ) async {
    final voided = _sale(
      status: SaleStatus.voided,
      voidReason: 'Incorrect item',
      voidedBy: 'supervisor-id',
      voidedByName: 'Supervisor User',
      voidedAt: DateTime(2026, 12, 2, 10, 30),
    );
    final repository = _TransactionsRepository([completed, voided]);

    await pumpPage(tester, user: _user(UserRole.admin), repository: repository);

    expect(find.text('RCP-1001'), findsOneWidget);
    expect(find.text('RCP-1002'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Voided'), findsWidgets);
    expect(find.text('Cashier: Cashier User'), findsNWidgets(2));

    await tester.tap(find.widgetWithText(OutlinedButton, 'View Receipt').last);
    await tester.pumpAndSettle();

    expect(find.text('Batch: BATCH-42'), findsOneWidget);
    expect(find.text('Subtotal'), findsWidgets);
    expect(find.text('Payment Method'), findsOneWidget);
    expect(find.text('Voided by'), findsOneWidget);
    expect(find.text('Supervisor User'), findsOneWidget);
    expect(find.text('Voided at'), findsOneWidget);
    expect(find.text('Void Reason: Incorrect item'), findsOneWidget);
  });

  testWidgets('cashiers and disabled admins cannot void transactions', (
    tester,
  ) async {
    final repository = _TransactionsRepository([completed]);

    await pumpPage(
      tester,
      user: _user(UserRole.cashier),
      repository: repository,
    );
    expect(find.text('Void Sale'), findsNothing);
    expect(repository.voidCalls, 0);

    await pumpPage(
      tester,
      user: _user(UserRole.admin, isActive: false),
      repository: repository,
    );
    expect(find.text('Void Sale'), findsNothing);
    expect(repository.voidCalls, 0);
  });

  testWidgets(
    'requires a reason and surfaces void errors without hiding them',
    (tester) async {
      final repository = _TransactionsRepository([
        completed,
      ], voidError: 'Only completed sales can be voided.');

      await pumpPage(
        tester,
        user: _user(UserRole.supervisor),
        repository: repository,
      );
      await tester.tap(find.text('Void Sale'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Void Sale'));
      await tester.pumpAndSettle();
      expect(find.text('Please provide a reason'), findsOneWidget);
      expect(repository.voidCalls, 0);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Void Reason *'),
        'Incorrect item',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Void Sale'));
      await tester.pumpAndSettle();

      expect(repository.voidCalls, 1);
      expect(find.textContaining('Failed to void sale'), findsOneWidget);
    },
  );

  testWidgets('already-voided transactions cannot be voided again', (
    tester,
  ) async {
    final repository = _TransactionsRepository([
      _sale(
        status: SaleStatus.voided,
        voidReason: 'Already processed',
        voidedBy: 'supervisor-id',
      ),
    ]);

    await pumpPage(tester, user: _user(UserRole.admin), repository: repository);

    expect(find.text('Void Sale'), findsNothing);
    expect(repository.voidCalls, 0);
  });
}

AppUser _user(UserRole role, {bool isActive = true}) => AppUser(
  id: 'user-id',
  fullName: 'Test User',
  email: 'test@pharmacy.lk',
  role: role,
  isActive: isActive,
  createdAt: DateTime(2026, 12, 1),
);

Sale _sale({
  SaleStatus status = SaleStatus.completed,
  String? voidReason,
  String? voidedBy,
  String? voidedByName,
  DateTime? voidedAt,
}) => Sale(
  id: 'sale-${status.dbValue}',
  receiptNumber: status == SaleStatus.completed ? 'RCP-1001' : 'RCP-1002',
  cashierId: 'cashier-id',
  cashierName: 'Cashier User',
  customerName: 'Walk-in Customer',
  customerPhone: '',
  subtotal: 50,
  discountAmount: 5,
  taxAmount: 2,
  totalAmount: 47,
  paymentMethod: PaymentMethod.cash,
  cashReceived: 50,
  cardAmount: 0,
  changeAmount: 3,
  cardReference: '',
  status: status,
  voidReason: voidReason,
  voidedBy: voidedBy,
  voidedByName: voidedByName,
  voidedAt: voidedAt,
  notes: '',
  createdAt: DateTime(2026, 12, 1, 9),
  items: [
    SaleItem(
      id: 'item-1',
      saleId: 'sale-${status.dbValue}',
      medicineId: 'medicine-1',
      medicineName: 'Paracetamol',
      genericName: 'Paracetamol',
      barcode: '123',
      batchNumber: 'BATCH-42',
      quantity: 2,
      unitPrice: 25,
      lineTotal: 50,
    ),
  ],
);
