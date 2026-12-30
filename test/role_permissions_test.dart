import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';

void main() {
  group('RolePermissions & AppUser.can', () {
    final now = DateTime.utc(2026, 1, 1);

    AppUser buildUser(UserRole role, {bool isActive = true}) => AppUser(
      id: 'user-1',
      fullName: 'Test Staff',
      email: 'staff@pharmacy.lk',
      role: role,
      isActive: isActive,
      createdAt: now,
    );

    test('cashier can sell and view own transactions only', () {
      final cashier = buildUser(UserRole.cashier);

      expect(cashier.can(Permission.sell), isTrue);
      expect(cashier.can(Permission.viewOwnTransactions), isTrue);

      expect(cashier.can(Permission.viewAllTransactions), isFalse);
      expect(cashier.can(Permission.voidSale), isFalse);
      expect(cashier.can(Permission.viewInventory), isFalse);
      expect(cashier.can(Permission.adjustStock), isFalse);
      expect(cashier.can(Permission.viewReports), isFalse);
      expect(cashier.can(Permission.manageUsers), isFalse);
      expect(cashier.can(Permission.manageSettings), isFalse);
      expect(cashier.can(Permission.viewActivityLogs), isFalse);
      expect(UserRole.cashier.homeRoute, '/pos');
    });

    test('supervisor can manage operations but not users or settings', () {
      final supervisor = buildUser(UserRole.supervisor);

      expect(supervisor.can(Permission.viewInventory), isTrue);
      expect(supervisor.can(Permission.viewReports), isTrue);
      expect(supervisor.can(Permission.viewAllTransactions), isTrue);
      expect(supervisor.can(Permission.voidSale), isTrue);
      expect(supervisor.can(Permission.adjustStock), isTrue);
      expect(supervisor.can(Permission.viewActivityLogs), isTrue);

      expect(supervisor.can(Permission.sell), isFalse);
      expect(supervisor.can(Permission.viewOwnTransactions), isFalse);
      expect(supervisor.can(Permission.manageUsers), isFalse);
      expect(supervisor.can(Permission.manageSettings), isFalse);
      expect(UserRole.supervisor.homeRoute, '/dashboard');
    });

    test('admin has full access across all permissions', () {
      final admin = buildUser(UserRole.admin);

      for (final permission in Permission.values) {
        expect(admin.can(permission), isTrue);
      }
      expect(UserRole.admin.homeRoute, '/dashboard');
    });

    test('parses every database role and maps supervisor profile JSON', () {
      expect(UserRole.fromString('cashier'), UserRole.cashier);
      expect(UserRole.fromString('admin'), UserRole.admin);
      expect(UserRole.fromString(' supervisor '), UserRole.supervisor);
      expect(UserRole.fromString('SUPERVISOR'), UserRole.supervisor);

      final supervisor = AppUser.fromJson({
        'id': 'user-supervisor',
        'full_name': 'Test Supervisor',
        'email': 'supervisor@pharmacy.lk',
        'role': 'supervisor',
        'is_active': true,
        'created_at': now.toIso8601String(),
      });

      expect(supervisor.role, UserRole.supervisor);
      expect(supervisor.toJson()['role'], 'supervisor');
      expect(supervisor.role.homeRoute, '/dashboard');
    });

    test('disabled user has zero permissions regardless of role', () {
      final disabledAdmin = buildUser(UserRole.admin, isActive: false);

      for (final permission in Permission.values) {
        expect(disabledAdmin.can(permission), isFalse);
      }
    });
  });
}
