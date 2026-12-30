import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/core/utils/pdf_downloader.dart';
import 'package:pharmacy_pos/features/admin/data/admin_repository.dart';
import 'package:pharmacy_pos/features/admin/domain/pharmacy_settings.dart';
import 'package:pharmacy_pos/features/admin/providers/admin_provider.dart';
import 'package:pharmacy_pos/features/auth/data/auth_repository.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';
import 'package:pharmacy_pos/features/medicines/data/medicine_repository.dart';
import 'package:pharmacy_pos/features/medicines/domain/medicine.dart';
import 'package:pharmacy_pos/features/medicines/providers/medicine_provider.dart';
import 'package:pharmacy_pos/features/pos/data/sales_repository.dart';
import 'package:pharmacy_pos/features/pos/domain/sale.dart';
import 'package:pharmacy_pos/features/pos/providers/pos_provider.dart';
import 'package:pharmacy_pos/features/transactions/domain/report_data.dart';
import 'package:pharmacy_pos/features/transactions/presentation/reports_page.dart';
import 'package:pharmacy_pos/features/transactions/utils/report_pdf_builder.dart';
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
  }) async =>
      user;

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
  }) =>
      throw UnimplementedError();
}

class _FakeMedicineRepo implements MedicineRepository {
  _FakeMedicineRepo(this.medicines);
  final List<Medicine> medicines;

  @override
  Future<Medicine> adjustStock({
    required String medicineId,
    required int newQuantity,
    required String reason,
  }) =>
      throw UnimplementedError();

  @override
  Future<Medicine> createMedicine(MedicineInput input) =>
      throw UnimplementedError();

  @override
  Future<List<Medicine>> fetchMedicines({bool includeInactive = false}) async =>
      medicines.where((m) => includeInactive || m.isActive).toList();

  @override
  Future<Medicine?> findByBarcode(String barcode) async => null;

  @override
  Future<Medicine> setMedicineActive({
    required String medicineId,
    required bool isActive,
  }) =>
      throw UnimplementedError();

  @override
  Future<Medicine> updateMedicine(String id, MedicineInput input) =>
      throw UnimplementedError();
}

class _FakeSalesRepo implements SalesRepository {
  _FakeSalesRepo(this.sales);
  final List<Sale> sales;

  @override
  Future<Sale> completeSale(CompleteSaleRequest request) =>
      throw UnimplementedError();

  @override
  Future<List<Sale>> fetchSales({String? cashierId, int limit = 200}) async =>
      sales;

  @override
  Future<Sale> voidSale({required String saleId, required String reason}) =>
      throw UnimplementedError();
}

bool _hasPdfHeader(Uint8List bytes) {
  if (bytes.length < 5) return false;
  return ascii.decode(bytes.sublist(0, 5), allowInvalid: true) == '%PDF-';
}

void main() {
  final now = DateTime.now();

  Medicine makeMed({
    required String id,
    required String name,
    required double unitPrice,
    required double costPrice,
    required int stockQuantity,
    bool isActive = true,
  }) {
    return Medicine(
      id: id,
      name: name,
      genericName: name,
      category: 'Analgesics',
      dosageForm: 'Tablet',
      strength: '500mg',
      manufacturer: 'GSK',
      batchNumber: 'B01',
      unitPrice: unitPrice,
      costPrice: costPrice,
      stockQuantity: stockQuantity,
      reorderLevel: 10,
      requiresPrescription: false,
      isActive: isActive,
      description: '',
      createdAt: now,
      updatedAt: now,
    );
  }

  Sale makeSale({
    required String id,
    required String receiptNumber,
    required DateTime createdAt,
    required double totalAmount,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    SaleStatus status = SaleStatus.completed,
    double cashReceived = 0,
    double changeAmount = 0,
    double discountAmount = 0,
    double taxAmount = 0,
    List<SaleItem> items = const [],
  }) {
    return Sale(
      id: id,
      receiptNumber: receiptNumber,
      cashierId: 'cashier-1',
      cashierName: 'Nimal Perera',
      customerName: 'Walk-in Customer',
      customerPhone: '',
      subtotal: totalAmount + discountAmount - taxAmount,
      discountAmount: discountAmount,
      taxAmount: taxAmount,
      totalAmount: totalAmount,
      paymentMethod: paymentMethod,
      cashReceived: cashReceived == 0 ? totalAmount : cashReceived,
      cardAmount: paymentMethod == PaymentMethod.card ? totalAmount : 0,
      changeAmount: changeAmount,
      cardReference: '',
      status: status,
      notes: '',
      createdAt: createdAt,
      items: items,
    );
  }

  final sampleMedicines = [
    makeMed(
      id: 'med-1',
      name: 'Panadol 500mg',
      unitPrice: 20,
      costPrice: 12,
      stockQuantity: 50,
    ),
    makeMed(
      id: 'med-2',
      name: 'Amoxicillin 250mg',
      unitPrice: 45,
      costPrice: 30,
      stockQuantity: 10,
    ),
    makeMed(
      id: 'med-3',
      name: 'Archived Med',
      unitPrice: 100,
      costPrice: 60,
      stockQuantity: 99,
      isActive: false,
    ),
  ];

  final sampleSales = [
    makeSale(
      id: 'sale-today',
      receiptNumber: 'RCP-001',
      createdAt: now,
      totalAmount: 200,
      paymentMethod: PaymentMethod.cash,
      items: const [
        SaleItem(
          id: 'si-1',
          saleId: 'sale-today',
          medicineId: 'med-1',
          medicineName: 'Panadol 500mg',
          genericName: 'Paracetamol',
          barcode: '111',
          batchNumber: 'B01',
          quantity: 10,
          unitPrice: 20,
          lineTotal: 200,
        ),
      ],
    ),
    makeSale(
      id: 'sale-5d',
      receiptNumber: 'RCP-002',
      createdAt: now.subtract(const Duration(days: 5)),
      totalAmount: 450,
      paymentMethod: PaymentMethod.card,
      items: const [
        SaleItem(
          id: 'si-2',
          saleId: 'sale-5d',
          medicineId: 'med-2',
          medicineName: 'Amoxicillin 250mg',
          genericName: 'Amoxicillin',
          barcode: '222',
          batchNumber: 'B02',
          quantity: 10,
          unitPrice: 45,
          lineTotal: 450,
        ),
      ],
    ),
    makeSale(
      id: 'sale-20d',
      receiptNumber: 'RCP-003',
      createdAt: now.subtract(const Duration(days: 20)),
      totalAmount: 100,
      paymentMethod: PaymentMethod.cash,
    ),
    makeSale(
      id: 'sale-60d',
      receiptNumber: 'RCP-004',
      createdAt: now.subtract(const Duration(days: 60)),
      totalAmount: 800,
      paymentMethod: PaymentMethod.card,
    ),
  ];

  group('ReportData & ReportPdfBuilder', () {
    test('scopes sales accurately across today, 7D, 30D, and all', () {
      final todayMetrics = SalesReportMetrics.fromSales(
        sampleSales,
        ReportPeriod.today,
        now: now,
      );
      expect(todayMetrics.completedSales.length, 1);
      expect(todayMetrics.grossRevenue, 200);

      final weekMetrics = SalesReportMetrics.fromSales(
        sampleSales,
        ReportPeriod.week,
        now: now,
      );
      expect(weekMetrics.completedSales.length, 2);
      expect(weekMetrics.grossRevenue, 650);
      expect(weekMetrics.cashRevenue, 200);
      expect(weekMetrics.cardRevenue, 450);

      final monthMetrics = SalesReportMetrics.fromSales(
        sampleSales,
        ReportPeriod.month,
        now: now,
      );
      expect(monthMetrics.completedSales.length, 3);
      expect(monthMetrics.grossRevenue, 750);

      final allMetrics = SalesReportMetrics.fromSales(
        sampleSales,
        ReportPeriod.all,
        now: now,
      );
      expect(allMetrics.completedSales.length, 4);
      expect(allMetrics.grossRevenue, 1550);
    });

    test('builds valid PDF bytes and filenames for all periods and sections',
        () async {
      final inventory =
          InventoryValuationMetrics.fromMedicines(sampleMedicines);
      expect(inventory.totalUnits, 60);
      expect(inventory.costValue, 900);
      expect(inventory.retailValue, 1450);
      expect(inventory.potentialMargin, 550);

      for (final period in ReportPeriod.values) {
        final metrics = SalesReportMetrics.fromSales(
          sampleSales,
          period,
          now: now,
        );
        final bytes = await ReportPdfBuilder.build(
          period: period,
          salesMetrics: metrics,
          inventoryMetrics: inventory,
          settings: const PharmacySettings(),
          generatedBy: 'Admin User',
          generatedAt: now,
        );
        expect(_hasPdfHeader(bytes), isTrue);
        final filename = ReportPdfBuilder.buildFilename(
          period: period,
          now: now,
        );
        expect(filename, contains(period.fileSlug));
        expect(filename.endsWith('.pdf'), isTrue);
      }

      for (final section in ReportSection.values) {
        final metrics = SalesReportMetrics.fromSales(
          sampleSales,
          ReportPeriod.month,
          now: now,
        );
        final bytes = await ReportPdfBuilder.build(
          period: ReportPeriod.month,
          salesMetrics: metrics,
          inventoryMetrics: inventory,
          settings: const PharmacySettings(),
          section: section,
          generatedBy: 'Admin User',
          generatedAt: now,
        );
        expect(_hasPdfHeader(bytes), isTrue);
        final filename = ReportPdfBuilder.buildFilename(
          period: ReportPeriod.month,
          section: section,
          now: now,
        );
        expect(filename, contains(section.fileSlug));
      }
    });
  });

  group('ReportsPage admin PDF downloads', () {
    Widget buildReportsWidget({
      required UserRole role,
      required List<({String filename, Uint8List bytes})> downloads,
    }) {
      final user = AppUser(
        id: 'user-1',
        fullName: role == UserRole.admin ? 'Admin User' : 'Supervisor User',
        email: 'user@pharmacy.lk',
        role: role,
        isActive: true,
        createdAt: now,
      );

      return ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo(user)),
          adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
          medicineRepositoryProvider
              .overrideWithValue(_FakeMedicineRepo(sampleMedicines)),
          salesRepositoryProvider
              .overrideWithValue(_FakeSalesRepo(sampleSales)),
          pdfDownloadHandlerProvider.overrideWithValue((bytes, filename) async {
            downloads.add((filename: filename, bytes: bytes));
            return filename;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: ReportsPage()),
        ),
      );
    }

    testWidgets('admin can download today, 7D, 30D, all, and separate reports',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final downloads = <({String filename, Uint8List bytes})>[];
      await tester.pumpWidget(
        buildReportsWidget(role: UserRole.admin, downloads: downloads),
      );
      await tester.pumpAndSettle();

      expect(find.text('Download 30D PDF'), findsOneWidget);
      expect(find.text('Download Separately'), findsOneWidget);

      // Download default 30D PDF.
      await tester.tap(find.text('Download 30D PDF'));
      await tester.pumpAndSettle();
      expect(downloads.length, 1);
      expect(downloads.last.filename, contains('30days'));
      expect(_hasPdfHeader(downloads.last.bytes), isTrue);

      // Switch to Today and download.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download Today PDF'));
      await tester.pumpAndSettle();
      expect(downloads.length, 2);
      expect(downloads.last.filename, contains('today'));
      expect(_hasPdfHeader(downloads.last.bytes), isTrue);

      // Switch to 7D and download.
      await tester.tap(find.text('7D'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download 7D PDF'));
      await tester.pumpAndSettle();
      expect(downloads.length, 3);
      expect(downloads.last.filename, contains('7days'));
      expect(_hasPdfHeader(downloads.last.bytes), isTrue);

      // Switch to All and download.
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download All PDF'));
      await tester.pumpAndSettle();
      expect(downloads.length, 4);
      expect(downloads.last.filename, contains('all_time'));
      expect(_hasPdfHeader(downloads.last.bytes), isTrue);

      // Open Download Separately menu and download Inventory Valuation only.
      await tester.tap(find.text('Download Separately'));
      await tester.pumpAndSettle();
      expect(find.text('Today Report (PDF)'), findsOneWidget);
      expect(find.text('Last 7 Days Report (PDF)'), findsOneWidget);
      expect(find.text('Last 30 Days Report (PDF)'), findsOneWidget);
      expect(find.text('All Time Report (PDF)'), findsOneWidget);

      await tester.tap(find.text('Inventory Valuation (PDF)'));
      await tester.pumpAndSettle();
      expect(downloads.length, 5);
      expect(downloads.last.filename, contains('inventory_valuation'));
      expect(_hasPdfHeader(downloads.last.bytes), isTrue);
    });

    testWidgets('supervisor sees reports without admin PDF download controls',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final downloads = <({String filename, Uint8List bytes})>[];
      await tester.pumpWidget(
        buildReportsWidget(role: UserRole.supervisor, downloads: downloads),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reports & Analytics'), findsOneWidget);
      expect(find.text('Download 30D PDF'), findsNothing);
      expect(find.text('Download Separately'), findsNothing);
    });
  });
}
