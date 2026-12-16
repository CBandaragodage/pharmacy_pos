import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/settings_page.dart';
import '../../features/admin/presentation/users_page.dart';
import '../../features/auth/domain/user_role.dart';
import '../../features/auth/presentation/change_password_page.dart';
import '../../features/auth/presentation/forgot_password_page.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/profile_page.dart';
import '../../features/auth/presentation/splash_page.dart';
import '../../features/auth/presentation/widgets/inactivity_guard.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/medicines/presentation/expiry_management_page.dart';
import '../../features/medicines/presentation/inventory_page.dart';
import '../../features/pos/presentation/pos_page.dart';
import '../../features/transactions/presentation/dashboard_page.dart';
import '../../features/transactions/presentation/reports_page.dart';
import '../../features/transactions/presentation/shift_summary_page.dart';
import '../../features/transactions/presentation/transactions_page.dart';
import '../providers/app_settings_provider.dart';
import '../theme/app_colors.dart';
import 'app_shells.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Listenable bridge notifying `GoRouter` whenever Riverpod [authProvider] changes.
class _AuthRouterRefreshNotifier extends ChangeNotifier {
  _AuthRouterRefreshNotifier(Ref ref) {
    _sub = ref.listen<AsyncValue<AuthSessionState>>(
      authProvider,
      (_, _) => notifyListeners(),
    );
  }

  late final ProviderSubscription<AsyncValue<AuthSessionState>> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  const publicRoutes = {'/login', '/forgot-password'};
  const adminRoutes = {
    '/dashboard',
    '/dashboard/pos',
    '/inventory',
    '/expiry-management',
    '/transactions',
    '/reports',
    '/users',
    '/settings',
    '/dashboard/profile',
  };
  const permissionProtectedRoutes = {
    '/dashboard/pos': Permission.sell,
    '/inventory': Permission.viewInventory,
    '/expiry-management': Permission.viewInventory,
    '/transactions': Permission.viewAllTransactions,
    '/reports': Permission.viewReports,
    '/users': Permission.manageUsers,
    '/settings': Permission.manageSettings,
  };
  const cashierOnlyRoutes = {'/history', '/summary', '/pos/profile'};

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final authState = ref.read(authProvider);

      // Keep splash visible only while the initial session restore is running.
      if (authState.isLoading && location == '/splash') {
        return null;
      }

      final session = authState.valueOrNull;
      final isAuthenticated = session is AuthAuthenticated;

      if (!isAuthenticated) {
        // Stay on /login or /forgot-password during sign-in attempts/errors.
        if (publicRoutes.contains(location)) {
          return null;
        }
        return '/login';
      }

      final user = session.user;
      final requiredPermission = permissionProtectedRoutes[location];
      if (requiredPermission != null && !user.can(requiredPermission)) {
        _showAccessDeniedSnackbar(ref);
        return user.role.homeRoute;
      }

      // Redirect authenticated users away from splash or public auth pages.
      if (location == '/splash' || publicRoutes.contains(location)) {
        return user.role.homeRoute;
      }

      // Normalize generic /profile to the active role's shell profile route.
      if (location == '/profile') {
        return user.role == UserRole.cashier
            ? '/pos/profile'
            : '/dashboard/profile';
      }

      // Cashier trying to open any Admin / Supervisor route -> /pos + Access denied.
      if (user.role == UserRole.cashier && adminRoutes.contains(location)) {
        _showAccessDeniedSnackbar(ref);
        return '/pos';
      }

      // Supervisors cannot access either POS shell.
      if (user.role == UserRole.supervisor &&
          (location == '/pos' || location == '/dashboard/pos')) {
        _showAccessDeniedSnackbar(ref);
        return '/dashboard';
      }

      // Admin opening /pos -> route into Admin shell's POS route.
      if (user.role == UserRole.admin && location == '/pos') {
        return '/dashboard/pos';
      }

      // Admin / Supervisor trying to open cashier-only tabs.
      if (user.role.isAdminOrSupervisor &&
          cashierOnlyRoutes.contains(location)) {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (context, state) => InactivityGuard(
          navigatorKey: rootNavigatorKey,
          child: const ChangePasswordPage(),
        ),
      ),

      // Cashier Shell
      ShellRoute(
        builder: (context, state, child) => InactivityGuard(
          navigatorKey: rootNavigatorKey,
          child: CashierShellScaffold(
            currentPath: state.matchedLocation,
            child: child,
          ),
        ),
        routes: [
          GoRoute(path: '/pos', builder: (context, state) => const PosPage()),
          GoRoute(
            path: '/history',
            builder: (context, state) => const TransactionsPage(ownOnly: true),
          ),
          GoRoute(
            path: '/summary',
            builder: (context, state) => const ShiftSummaryPage(),
          ),
          GoRoute(
            path: '/pos/profile',
            builder: (context, state) => const ProfilePage(),
          ),
        ],
      ),

      // Admin & Supervisor Shell
      ShellRoute(
        builder: (context, state, child) => InactivityGuard(
          navigatorKey: rootNavigatorKey,
          child: AdminShellScaffold(
            currentPath: state.matchedLocation,
            child: child,
          ),
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardPage(),
          ),
          GoRoute(
            path: '/dashboard/pos',
            builder: (context, state) => const PosPage(),
          ),
          GoRoute(
            path: '/inventory',
            builder: (context, state) => const InventoryPage(),
          ),
          GoRoute(
            path: '/expiry-management',
            builder: (context, state) => const ExpiryManagementPage(),
          ),
          GoRoute(
            path: '/transactions',
            builder: (context, state) => const TransactionsPage(ownOnly: false),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportsPage(),
          ),
          GoRoute(
            path: '/users',
            builder: (context, state) => const UsersPage(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsPage(),
          ),
          GoRoute(
            path: '/dashboard/profile',
            builder: (context, state) => const ProfilePage(),
          ),
        ],
      ),
    ],
  );
});

void _showAccessDeniedSnackbar(Ref ref) {
  final message = ref.read(appStringsProvider).accessDenied;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final messenger = scaffoldMessengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.danger),
      );
  });
}
