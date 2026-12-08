import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/user_role.dart';
import '../../providers/auth_provider.dart';

/// Conditionally renders [child] only when the current active user satisfies
/// [allowedRoles] and/or [requiredPermission].
class RoleGuard extends ConsumerWidget {
  const RoleGuard({
    super.key,
    required this.child,
    this.allowedRoles,
    this.requiredPermission,
    this.fallback = const SizedBox.shrink(),
  }) : assert(
          allowedRoles != null || requiredPermission != null,
          'Provide allowedRoles, requiredPermission, or both.',
        );

  final Widget child;
  final Set<UserRole>? allowedRoles;
  final Permission? requiredPermission;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null || !user.isActive) {
      return fallback;
    }

    final roleAllowed =
        allowedRoles == null || allowedRoles!.contains(user.role);
    final permissionAllowed =
        requiredPermission == null || user.can(requiredPermission!);

    if (roleAllowed && permissionAllowed) {
      return child;
    }

    return fallback;
  }
}
