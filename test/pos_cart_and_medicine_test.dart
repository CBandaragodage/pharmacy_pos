import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/admin/data/admin_repository.dart';
import 'package:pharmacy_pos/features/admin/domain/pharmacy_settings.dart';
import 'package:pharmacy_pos/features/admin/providers/admin_provider.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/medicines/domain/medicine.dart';
import 'package:pharmacy_pos/features/pos/domain/sale.dart';
import 'package:pharmacy_pos/features/pos/presentation/widgets/receipt_dialog.dart';
import 'package:pharmacy_pos/features/pos/providers/pos_provider.dart';

class _StubAdminRepo implements AdminRepository {
  _StubAdminRepo(this.settings);
  final PharmacySettings settings;

  @override
  Future<List<AppUser>> fetchAllUsers() async => const [];

  @override
  Future<PharmacySettings> fetchSettings() async => settings;

  @override
  Future<PharmacySettings> updateSettings(PharmacySettings s) async => s;

  @override
  Future<AppUser> updateUser({
    required String userId,
    required String fullName,
    required UserRole role,
    required bool isActive,
  }) =>
      throw UnimplementedError();
}

void main() {
  final now = DateTime.utc(2026, 6, 1);

  Medicine makeMed({
    String id = 'med-1',
    String name = 'Panadol 500mg',
    String genericName = 'Paracetamol',
    String category = 'Analgesics',
    String? barcode = '8901234560011',
    double unitPrice = 15.0,
    int stockQuantity = 5,
    int reorderLevel = 10,
    DateTime? expiryDate,
    bool isActive = true,
  }) {
    return Medicine(
      id: id,
      name: name,
      genericName: genericName,
      category: category,
      barcode: barcode,
      dosageForm: 'Tablet',
      strength: '500mg',
      manufacturer: 'GSK',
      batchNumber: 'B01',
      expiryDate: expiryDate ?? DateTime.now().add(const Duration(days: 120)),
      unitPrice: unitPrice,
      costPrice: 10.0,
      stockQuantity: stockQuantity,
      reorderLevel: reorderLevel,
      requiresPrescription: false,
      isActive: isActive,
      description: 'Pain reliever',
      createdAt: now,
      updatedAt: now,
    );
  }

  group('Medicine search & status helpers (FR-03, FR-04)', () {
    test('matchesQuery matches name, genericName, category, and barcode', () {
      final med = makeMed();
      expect(med.matchesQuery('panadol'), isTrue);
      expect(med.matchesQuery('paracet'), isTrue);
      expect(med.matchesQuery('Analgesics'), isTrue);
      expect(med.matchesQuery('8901234560011'), isTrue);
      expect(med.matchesQuery('amoxicillin'), isFalse);
    });

    test('computes stock and expiry flags accurately', () {
      final low = makeMed(stockQuantity: 4, reorderLevel: 10);
      expect(low.isLowStock, isTrue);
      expect(low.isOutOfStock, isFalse);

      final empty = makeMed(stockQuantity: 0);
      expect(empty.isOutOfStock, isTrue);

      final expired = makeMed(
        expiryDate: DateTime.now().subtract(const Duration(days: 2)),
      );
      expect(expired.isExpired, isTrue);
      expect(expired.isExpiringSoon, isFalse);

      final soon = makeMed(
        expiryDate: DateTime.now().add(const Duration(days: 10)),
      );
      expect(soon.isExpired, isFalse);
      expect(soon.isExpiringSoon, isTrue);
    });
  });

  group('CartNotifier billing calculations & stock guards (FR-05, FR-09)', () {
    test('calculates subtotal, discount, tax, and enforces stock ceiling', () async {
      final container = ProviderContainer(
        overrides: [
          adminRepositoryProvider.overrideWithValue(
            _StubAdminRepo(const PharmacySettings(taxRate: 10.0)),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(pharmacySettingsProvider.future);

      final medA = makeMed(id: 'a', unitPrice: 100.0, stockQuantity: 2);
      final medB = makeMed(id: 'b', name: 'Cetirizine', unitPrice: 50.0, stockQuantity: 0);

      final notifier = container.read(cartProvider.notifier);

      expect(notifier.addMedicine(medB), CartAddResult.outOfStock);
      expect(notifier.addMedicine(medA), CartAddResult.added);
      expect(notifier.addMedicine(medA), CartAddResult.incremented);
      expect(notifier.addMedicine(medA), CartAddResult.exceedsStock);

      notifier.setDiscount(20.0);

      final cart = container.read(cartProvider);
      expect(cart.totalItemCount, 2);
      expect(cart.subtotal, 200.0);
      expect(cart.effectiveDiscount, 20.0);
      expect(cart.taxableAmount, 180.0);
      expect(cart.taxAmount, 18.0);
      expect(cart.totalAmount, 198.0);
    });
  });

  group('Receipt generation formatting (FR-07, FR-08)', () {
    test('builds itemized plain-text receipt with payment details', () {
      final sale = Sale.fromJson({
        'id': 'sale-1',
        'receipt_number': 'RCP-20261206-0001',
        'cashier_id': 'uid-1',
        'cashier_name': 'Nimal Perera',
        'customer_name': 'Walk-in Customer',
        'customer_phone': '',
        'subtotal': 150.0,
        'discount_amount': 10.0,
        'tax_amount': 0.0,
        'total_amount': 140.0,
        'payment_method': 'cash',
        'cash_received': 200.0,
        'card_amount': 0.0,
        'change_amount': 60.0,
        'card_reference': '',
        'status': 'completed',
        'notes': '',
        'created_at': '2026-12-06T10:00:00Z',
        'items': [
          {
            'id': 'item-1',
            'sale_id': 'sale-1',
            'medicine_id': 'med-1',
            'medicine_name': 'Panadol 500mg',
            'generic_name': 'Paracetamol',
            'barcode': '8901234560011',
            'batch_number': 'B01',
            'quantity': 10,
            'unit_price': 15.0,
            'line_total': 150.0,
          }
        ],
      });

      final text = ReceiptDialog(sale: sale).buildPlainTextReceipt();
      expect(text, contains('RCP-20261206-0001'));
      expect(text, contains('Panadol 500mg'));
      expect(text, contains('140.00'));
      expect(text, contains('Change'));
      expect(text, contains('60.00'));
    });
  });
}
