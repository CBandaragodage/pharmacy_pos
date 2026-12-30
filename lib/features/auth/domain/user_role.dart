import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/status_badge.dart';

/// Application user roles matching the `public.user_role` PostgreSQL enum.
enum UserRole {
  cashier('cashier'),
  supervisor('supervisor'),
  admin('admin');

  const UserRole(this.dbValue);

  /// Exact string representation stored in Supabase `public.users.role`.
  final String dbValue;

  /// Parses a role string from PostgreSQL/JSON, defaulting safely to [cashier].
  static UserRole fromString(String? value) {
    return switch (value?.toLowerCase().trim()) {
      'admin' => UserRole.admin,
      'supervisor' => UserRole.supervisor,
      _ => UserRole.cashier,
    };
  }

  /// Default landing route after login.
  String get homeRoute => switch (this) {
    UserRole.cashier => '/pos',
    UserRole.supervisor || UserRole.admin => '/dashboard',
  };

  bool get isAdminOrSupervisor =>
      this == UserRole.admin || this == UserRole.supervisor;

  String localizedLabel(AppStrings strings) => switch (this) {
    UserRole.admin => strings.roleAdmin,
    UserRole.supervisor => strings.roleSupervisor,
    UserRole.cashier => strings.roleCashier,
  };

  BadgeTone get badgeTone => switch (this) {
    UserRole.admin => BadgeTone.primary,
    UserRole.supervisor => BadgeTone.info,
    UserRole.cashier => BadgeTone.success,
  };
}

/// Fine-grained capabilities checked across routes and UI widgets.
enum Permission {
  sell,
  viewOwnTransactions,
  viewAllTransactions,
  voidSale,
  viewInventory,
  adjustStock,
  viewReports,
  manageUsers,
  manageSettings,
  viewActivityLogs,
}

extension PermissionLabelX on Permission {
  String get label => switch (this) {
    Permission.sell => 'POS Billing',
    Permission.viewOwnTransactions => 'Own Sales History',
    Permission.viewAllTransactions => 'All Transactions',
    Permission.voidSale => 'Void Sales',
    Permission.viewInventory => 'Inventory',
    Permission.adjustStock => 'Adjust Stock',
    Permission.viewReports => 'Reports',
    Permission.manageUsers => 'Users & Roles',
    Permission.manageSettings => 'Settings',
    Permission.viewActivityLogs => 'Activity Logs',
  };
}

/// Role-based access control (RBAC) permission matrix.
abstract final class RolePermissions {
  static const Map<UserRole, Set<Permission>> _matrix = {
    UserRole.cashier: {Permission.sell, Permission.viewOwnTransactions},
    UserRole.supervisor: {
      Permission.viewInventory,
      Permission.viewReports,
      Permission.viewAllTransactions,
      Permission.voidSale,
      Permission.adjustStock,
      Permission.viewActivityLogs,
    },
    UserRole.admin: {
      Permission.sell,
      Permission.viewOwnTransactions,
      Permission.viewAllTransactions,
      Permission.voidSale,
      Permission.viewInventory,
      Permission.adjustStock,
      Permission.viewReports,
      Permission.manageUsers,
      Permission.manageSettings,
      Permission.viewActivityLogs,
    },
  };

  /// Returns `true` if [role] grants [permission].
  static bool can(UserRole? role, Permission permission) {
    if (role == null) return false;
    return _matrix[role]?.contains(permission) ?? false;
  }

  /// Returns all permissions granted to [role].
  static Set<Permission> permissionsFor(UserRole role) {
    return Set.unmodifiable(_matrix[role] ?? const <Permission>{});
  }

  /// Concise, user-facing summary for role and access screens.
  static String summaryFor(UserRole role) => switch (role) {
    UserRole.cashier => 'POS billing, medicine search and selection, own sales history, and shift summary.',
    UserRole.supervisor => 'Dashboard monitoring, inventory and stock operations, all transactions, void sales, and reports.',
    UserRole.admin => 'Full operational access including POS, inventory, transactions, reports, users, roles, and settings.',
  };

  /// Ordered permission labels suitable for cards and staff detail displays.
  static List<String> labelsFor(UserRole role) {
    final permissions = permissionsFor(role).toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    return permissions.map((permission) => permission.label).toList();
  }
}

extension UserRolePermissionX on UserRole {
  /// Convenience method: `user.role.can(Permission.voidSale)`.
  bool can(Permission permission) => RolePermissions.can(this, permission);
}
