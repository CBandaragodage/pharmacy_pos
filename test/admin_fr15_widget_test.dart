import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/l10n/app_strings.dart';
import 'package:pharmacy_pos/core/providers/app_settings_provider.dart';
import 'package:pharmacy_pos/features/admin/data/admin_repository.dart';
import 'package:pharmacy_pos/features/admin/domain/pharmacy_settings.dart';
import 'package:pharmacy_pos/features/admin/presentation/users_page.dart';
import 'package:pharmacy_pos/features/admin/providers/admin_provider.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';
import 'package:pharmacy_pos/features/pos/data/sales_repository.dart';
import 'package:pharmacy_pos/features/pos/domain/sale.dart';
import 'package:pharmacy_pos/features/pos/providers/pos_provider.dart';
import 'package:pharmacy_pos/features/transactions/presentation/transactions_page.dart';

class _AdminRepo implements AdminRepository {
  _AdminRepo(this.users);

  final List<AppUser> users;
  int fetchCalls = 0;
  bool failUpdate = false;
  String? updatedUserId;
  String? updatedFullName;
  UserRole? updatedRole;
  bool? updatedIsActive;

  @override
  Future<List<AppUser>> fetchAllUsers() async {
    fetchCalls++;
    return users;
  }

  @override
  Future<AppUser> updateUser({
    required String userId,
    required String fullName,
    required UserRole role,
    required bool isActive,
  }) async {
    if (failUpdate) throw StateError('permission denied');
    updatedUserId = userId;
    updatedFullName = fullName;
    updatedRole = role;
    updatedIsActive = isActive;
    final index = users.indexWhere((user) => user.id == userId);
    final updated = users[index].copyWith(
      fullName: fullName,
      role: role,
      isActive: isActive,
    );
    users[index] = updated;
    return updated;
  }

  @override
  Future<PharmacySettings> fetchSettings() async => const PharmacySettings();

  @override
  Future<PharmacySettings> updateSettings(PharmacySettings settings) async =>
      settings;
}

class _SalesRepo implements SalesRepository {
  _SalesRepo(this.sales);

  final List<Sale> sales;

  @override
  Future<List<Sale>> fetchSales({String? cashierId, int limit = 200}) async =>
      sales
          .where((sale) => cashierId == null || sale.cashierId == cashierId)
          .take(limit)
          .toList();

  @override
  Future<Sale> completeSale(CompleteSaleRequest request) =>
      throw UnimplementedError();

  @override
  Future<Sale> voidSale({required String saleId, required String reason}) =>
      throw UnimplementedError();
}

void main() {
  final now = DateTime.utc(2026, 12, 1);
  final admin = AppUser(
    id: 'admin-id',
    fullName: 'Admin User',
    email: 'admin@pharmacy.lk',
    role: UserRole.admin,
    isActive: true,
    createdAt: now,
  );
  final cashier = AppUser(
    id: 'cashier-id',
    fullName: 'Nimal Perera',
    email: 'nimal@pharmacy.lk',
    role: UserRole.cashier,
    isActive: true,
    createdAt: now,
  );

  testWidgets('admin can assign a supervisor role and disable a cashier', (
    tester,
  ) async {
    final repo = _AdminRepo([cashier]);
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(admin),
          appStringsProvider.overrideWithValue(
            const AppStrings(AppLanguage.en),
          ),
          adminRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: UsersPage())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Edit'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<UserRole>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SUPERVISOR').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField).first,
      'Nimal Perera Updated',
    );
    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(repo.updatedUserId, cashier.id);
    expect(repo.updatedFullName, 'Nimal Perera Updated');
    expect(repo.updatedRole, UserRole.supervisor);
    expect(repo.updatedIsActive, isFalse);
    expect(repo.fetchCalls, 2);
    expect(find.text('Nimal Perera Updated'), findsOneWidget);
    expect(find.text('Supervisor').last, findsOneWidget);
    expect(find.text('Disabled'), findsOneWidget);
  });

  testWidgets('staff update errors are shown to the admin', (tester) async {
    final repo = _AdminRepo([cashier])..failUpdate = true;
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(admin),
          appStringsProvider.overrideWithValue(
            const AppStrings(AppLanguage.en),
          ),
          adminRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: UsersPage())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Failed to update staff member'),
      findsOneWidget,
    );
    expect(repo.fetchCalls, 1);
  });

  testWidgets('staff search and role filters show matching users', (
    tester,
  ) async {
    final supervisor = AppUser(
      id: 'supervisor-id',
      fullName: 'Sunil Silva',
      email: 'sunil@pharmacy.lk',
      role: UserRole.supervisor,
      isActive: true,
      createdAt: now,
    );
    final repo = _AdminRepo([cashier, supervisor, admin]);
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(admin),
          appStringsProvider.overrideWithValue(
            const AppStrings(AppLanguage.en),
          ),
          adminRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: UsersPage())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Supervisor'));
    await tester.pumpAndSettle();
    expect(find.text('sunil@pharmacy.lk'), findsOneWidget);
    expect(find.text('nimal@pharmacy.lk'), findsNothing);
    expect(find.text('admin@pharmacy.lk'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'All (3)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Search staff by name or email...',
      ),
      'sunil',
    );
    await tester.pumpAndSettle();

    expect(find.text('sunil@pharmacy.lk'), findsOneWidget);
    expect(find.text('nimal@pharmacy.lk'), findsNothing);
    expect(find.text('admin@pharmacy.lk'), findsNothing);
  });

  testWidgets('staff list can refresh when its contents do not fill screen', (
    tester,
  ) async {
    final repo = _AdminRepo([admin]);
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(admin),
          appStringsProvider.overrideWithValue(
            const AppStrings(AppLanguage.en),
          ),
          adminRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: UsersPage())),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.fetchCalls, 1);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(repo.fetchCalls, 2);
  });

  testWidgets('all-transactions view can search by cashier name', (
    tester,
  ) async {
    final repo = _SalesRepo([
      _sale('receipt-nimal', 'Nimal Perera', 'cashier-id', now),
      _sale('receipt-sunil', 'Sunil Silva', 'cashier-2', now),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(admin),
          appStringsProvider.overrideWithValue(
            const AppStrings(AppLanguage.en),
          ),
          salesRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TransactionsPage(ownOnly: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('receipt-nimal'), findsOneWidget);
    expect(find.text('receipt-sunil'), findsOneWidget);

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText ==
                'Search receipt #, customer, cashier, or medicine...',
      ),
      'Nimal',
    );
    await tester.pumpAndSettle();

    expect(find.text('receipt-nimal'), findsOneWidget);
    expect(find.text('receipt-sunil'), findsNothing);
    expect(find.text('Cashier: Nimal Perera'), findsOneWidget);
  });
}

Sale _sale(String receipt, String cashierName, String cashierId, DateTime at) =>
    Sale(
      id: receipt,
      receiptNumber: receipt,
      cashierId: cashierId,
      cashierName: cashierName,
      customerName: 'Walk-in Customer',
      customerPhone: '',
      subtotal: 100,
      discountAmount: 0,
      taxAmount: 0,
      totalAmount: 100,
      paymentMethod: PaymentMethod.cash,
      cashReceived: 100,
      cardAmount: 0,
      changeAmount: 0,
      cardReference: '',
      status: SaleStatus.completed,
      notes: '',
      createdAt: at,
    );
