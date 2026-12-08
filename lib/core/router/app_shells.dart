import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/user_role.dart';
import '../../features/auth/presentation/widgets/role_guard.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../providers/app_settings_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/status_badge.dart';

class _NavDestination {
  const _NavDestination({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.requiredPermission,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Permission? requiredPermission;
}

/// Responsive shell for Cashiers:
/// - Phone (< 720px): Bottom NavigationBar (POS | History | Summary | Profile)
/// - Tablet/Web (>= 720px): NavigationRail
class CashierShellScaffold extends ConsumerWidget {
  const CashierShellScaffold({
    super.key,
    required this.child,
    required this.currentPath,
  });

  final Widget child;
  final String currentPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final user = ref.watch(currentUserProvider);

    final destinations = [
      _NavDestination(
        route: '/pos',
        label: strings.navPos,
        icon: Icons.point_of_sale_outlined,
        selectedIcon: Icons.point_of_sale_rounded,
      ),
      _NavDestination(
        route: '/history',
        label: strings.navHistory,
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
      ),
      _NavDestination(
        route: '/summary',
        label: strings.navSummary,
        icon: Icons.summarize_outlined,
        selectedIcon: Icons.summarize_rounded,
      ),
      _NavDestination(
        route: '/pos/profile',
        label: strings.navProfile,
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
      ),
    ];

    return _ResponsiveRoleShell(
      title: strings.appName,
      destinations: destinations,
      currentPath: currentPath,
      userRoleLabel: user?.role.localizedLabel(strings),
      userRoleTone: user?.role.badgeTone ?? BadgeTone.success,
      child: child,
    );
  }
}

/// Responsive shell for Admins & Supervisors:
/// - Phone (< 720px): Bottom NavigationBar (up to 5 primary items) + Drawer for extra admin routes
/// - Tablet/Web (>= 720px): NavigationRail with all permitted destinations
class AdminShellScaffold extends ConsumerWidget {
  const AdminShellScaffold({
    super.key,
    required this.child,
    required this.currentPath,
  });

  final Widget child;
  final String currentPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final user = ref.watch(currentUserProvider);

    final allDestinations = [
      _NavDestination(
        route: '/dashboard',
        label: strings.navDashboard,
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard_rounded,
      ),
      _NavDestination(
        route: '/dashboard/pos',
        label: strings.navPos,
        icon: Icons.point_of_sale_outlined,
        selectedIcon: Icons.point_of_sale_rounded,
        requiredPermission: Permission.sell,
      ),
      _NavDestination(
        route: '/inventory',
        label: strings.navInventory,
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2_rounded,
        requiredPermission: Permission.viewInventory,
      ),
      _NavDestination(
        route: '/transactions',
        label: strings.navTransactions,
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        requiredPermission: Permission.viewAllTransactions,
      ),
      _NavDestination(
        route: '/reports',
        label: strings.navReports,
        icon: Icons.bar_chart_outlined,
        selectedIcon: Icons.bar_chart_rounded,
        requiredPermission: Permission.viewReports,
      ),
      _NavDestination(
        route: '/users',
        label: strings.navUsers,
        icon: Icons.manage_accounts_outlined,
        selectedIcon: Icons.manage_accounts_rounded,
        requiredPermission: Permission.manageUsers,
      ),
      _NavDestination(
        route: '/settings',
        label: strings.navSettings,
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        requiredPermission: Permission.manageSettings,
      ),
      _NavDestination(
        route: '/dashboard/profile',
        label: strings.navProfile,
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
      ),
    ];

    final permitted = allDestinations.where((d) {
      if (d.requiredPermission == null) return true;
      return user?.can(d.requiredPermission!) ?? false;
    }).toList();

    return _ResponsiveRoleShell(
      title: strings.appName,
      destinations: permitted,
      currentPath: currentPath,
      userRoleLabel: user?.role.localizedLabel(strings),
      userRoleTone: user?.role.badgeTone ?? BadgeTone.primary,
      child: child,
    );
  }
}

class _ResponsiveRoleShell extends StatelessWidget {
  const _ResponsiveRoleShell({
    required this.title,
    required this.destinations,
    required this.currentPath,
    required this.child,
    this.userRoleLabel,
    this.userRoleTone = BadgeTone.primary,
  });

  final String title;
  final List<_NavDestination> destinations;
  final String currentPath;
  final Widget child;
  final String? userRoleLabel;
  final BadgeTone userRoleTone;

  int _selectedIndexFor(List<_NavDestination> items) {
    final exactIdx = items.indexWhere((d) => currentPath == d.route);
    if (exactIdx >= 0) return exactIdx;
    final prefixIdx = items.indexWhere((d) => currentPath.startsWith(d.route));
    return prefixIdx >= 0 ? prefixIdx : 0;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isTabletOrWeb = constraints.maxWidth >= 720;
        final extendedRail = constraints.maxWidth >= 1100;

        if (isTabletOrWeb) {
          final selectedIndex = _selectedIndexFor(destinations);
          return Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  const Icon(
                    Icons.local_pharmacy_rounded,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(title),
                ],
              ),
              actions: [
                if (userRoleLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: StatusBadge(
                      label: userRoleLabel!,
                      tone: userRoleTone,
                    ),
                  ),
              ],
            ),
            body: Row(
              children: [
                NavigationRail(
                  extended: extendedRail,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: (index) {
                    context.go(destinations[index].route);
                  },
                  destinations: destinations
                      .map(
                        (d) => NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: Text(d.label),
                        ),
                      )
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            ),
          );
        }

        // Phone layout: cap bottom NavigationBar at 5 destinations (putting extra
        // admin items in a Drawer when there are more than 5 permitted routes).
        final hasOverflow = destinations.length > 5;
        final bottomItems = hasOverflow
            ? [
                ...destinations.take(4),
                destinations.last, // Always keep Profile accessible in bottom bar.
              ]
            : destinations;
        final selectedIndex = _selectedIndexFor(bottomItems);

        return Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              if (userRoleLabel != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: StatusBadge(
                    label: userRoleLabel!,
                    tone: userRoleTone,
                  ),
                ),
            ],
          ),
          drawer: hasOverflow
              ? Drawer(
                  child: SafeArea(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      children: [
                        ListTile(
                          leading: const Icon(
                            Icons.local_pharmacy_rounded,
                            color: AppColors.primary,
                          ),
                          title: Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Divider(),
                        for (final dest in destinations)
                          ListTile(
                            leading: Icon(
                              currentPath == dest.route
                                  ? dest.selectedIcon
                                  : dest.icon,
                            ),
                            title: Text(dest.label),
                            selected: currentPath == dest.route,
                            onTap: () {
                              Navigator.of(context).pop();
                              context.go(dest.route);
                            },
                          ),
                      ],
                    ),
                  ),
                )
              : null,
          body: child,
          bottomNavigationBar: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) {
              context.go(bottomItems[index].route);
            },
            destinations: bottomItems
                .map(
                  (d) => NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: d.label,
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }
}

/// Demonstration screen for POS/Inventory/Admin modules showing RoleGuard
/// and Permission helpers enforcing RBAC in the UI.
class ModuleHomePage extends ConsumerWidget {
  const ModuleHomePage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final canVoidSale = ref.watch(canProvider(Permission.voidSale));
    final canManageUsers = ref.watch(canProvider(Permission.manageUsers));
    final canAdjustStock = ref.watch(canProvider(Permission.adjustStock));
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, size: 30, color: AppColors.primary),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active Role Permissions (${user?.role.dbValue ?? '-'})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusBadge(
                            label: 'Void Sale: ${canVoidSale ? 'Allowed' : 'Denied'}',
                            tone: canVoidSale
                                ? BadgeTone.success
                                : BadgeTone.neutral,
                          ),
                          StatusBadge(
                            label: 'Adjust Stock: ${canAdjustStock ? 'Allowed' : 'Denied'}',
                            tone: canAdjustStock
                                ? BadgeTone.success
                                : BadgeTone.neutral,
                          ),
                          StatusBadge(
                            label: 'Manage Users: ${canManageUsers ? 'Allowed' : 'Denied'}',
                            tone: canManageUsers
                                ? BadgeTone.success
                                : BadgeTone.neutral,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          RoleGuard(
                            requiredPermission: Permission.voidSale,
                            child: OutlinedButton.icon(
                              onPressed: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Void Sale action authorized'),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.cancel_outlined),
                              label: const Text('Void Sale (Supervisor/Admin)'),
                            ),
                          ),
                          RoleGuard(
                            allowedRoles: const {UserRole.admin},
                            child: OutlinedButton.icon(
                              onPressed: () => context.go('/users'),
                              icon: const Icon(Icons.admin_panel_settings_outlined),
                              label: const Text('Manage Users (Admin Only)'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
