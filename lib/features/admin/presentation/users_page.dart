import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/providers/app_settings_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/domain/user_role.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/admin_provider.dart';

/// Admin-only Staff & Role Management screen (FR-02).
class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});

  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  final _searchCtrl = TextEditingController();
  UserRole? _roleFilter;
  bool _saving = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _editUser(AppUser target, AppUser currentUser) async {
    final nameCtrl = TextEditingController(text: target.fullName);
    var selectedRole = target.role;
    var isActive = target.isActive;
    final isSelf = target.id == currentUser.id;
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Manage Staff • ${target.displayName}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    target.email,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name *'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Full name is required'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<UserRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'Assigned Role',
                    ),
                    items: UserRole.values
                        .map(
                          (role) => DropdownMenuItem(
                            value: role,
                            child: Text(role.name.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: isSelf
                        ? null
                        : (role) {
                            if (role != null) {
                              setDialogState(() => selectedRole = role);
                            }
                          },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    RolePermissions.summaryFor(selectedRole),
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final permission in RolePermissions.labelsFor(
                        selectedRole,
                      ))
                        StatusBadge(label: permission, tone: BadgeTone.neutral),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Account Active'),
                    subtitle: isSelf
                        ? const Text(
                            'You cannot disable or demote your own admin session.',
                          )
                        : null,
                    value: isActive,
                    activeThumbColor: AppColors.primary,
                    onChanged: isSelf
                        ? null
                        : (val) => setDialogState(() => isActive = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    final newName = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (confirmed != true) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .updateUser(
            userId: target.id,
            fullName: newName,
            role: selectedRole,
            isActive: isActive,
          );
      ref.invalidate(staffUsersProvider);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Updated ${target.email}.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update staff member: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showProvisionGuide() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add New Staff Account'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: const Text(
            'For security, authentication credentials are created in Supabase Auth (never with a service_role key in the client app):\n\n'
            '1. Open Supabase Dashboard → Authentication → Users → Add user.\n'
            '2. Enter the staff email & initial password, and enable Auto Confirm.\n'
            '3. The database creates a Cashier profile automatically. Refresh this screen to load it.\n'
            '4. Click Edit on that staff member here to assign their role (Cashier, Supervisor, or Admin) and Full Name.',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(staffUsersProvider);
    final currentUser = ref.watch(currentUserProvider);
    final strings = ref.watch(appStringsProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(staffUsersProvider);
        await ref.read(staffUsersProvider.future);
      },
      child: usersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Failed to load staff: $err')),
        data: (users) {
          final query = _searchCtrl.text.trim().toLowerCase();
          final filtered = users.where((u) {
            if (_roleFilter != null && u.role != _roleFilter) return false;
            if (query.isEmpty) return true;
            return u.fullName.toLowerCase().contains(query) ||
                u.email.toLowerCase().contains(query);
          }).toList();

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final heading = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Staff & Role Management',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Assign Cashier, Supervisor, or Admin roles and manage access',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          );
                          final addStaffButton = FilledButton.icon(
                            onPressed: _showProvisionGuide,
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                            label: const Text('Add Staff'),
                          );

                          if (constraints.maxWidth >= 600) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: heading),
                                const SizedBox(width: 12),
                                addStaffButton,
                              ],
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              heading,
                              const SizedBox(height: 12),
                              addStaffButton,
                            ],
                          );
                        },
                      ),
                      if (_saving) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                      ],
                      const SizedBox(height: 14),
                      _RoleMatrixSummary(strings: strings),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search staff by name or email...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text('All (${users.length})'),
                            selected: _roleFilter == null,
                            onSelected: (_) =>
                                setState(() => _roleFilter = null),
                          ),
                          for (final role in UserRole.values)
                            ChoiceChip(
                              label: Text(role.localizedLabel(strings)),
                              selected: _roleFilter == role,
                              onSelected: (_) =>
                                  setState(() => _roleFilter = role),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final staff = filtered[idx];
                    final isSelf = currentUser?.id == staff.id;
                    final staffDetails = Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.14,
                          ),
                          child: Text(
                            staff.displayName[0].toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    staff.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (isSelf)
                                    const StatusBadge(
                                      label: 'You',
                                      tone: BadgeTone.neutral,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                staff.email,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Last login: ${Formatters.dateTime(staff.lastLoginAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  StatusBadge(
                                    label: staff.role.localizedLabel(strings),
                                    tone: staff.role.badgeTone,
                                  ),
                                  StatusBadge(
                                    label: staff.isActive
                                        ? strings.statusActive
                                        : strings.statusDisabled,
                                    tone: staff.isActive
                                        ? BadgeTone.success
                                        : BadgeTone.danger,
                                  ),
                                  StatusBadge(
                                    label:
                                        '${RolePermissions.permissionsFor(staff.role).length} permissions',
                                    tone: BadgeTone.neutral,
                                    icon: Icons.security_outlined,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                    final editButton = currentUser == null
                        ? null
                        : OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                            ),
                            onPressed: _saving
                                ? null
                                : () => _editUser(staff, currentUser),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          );

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            if (editButton == null) return staffDetails;

                            if (constraints.maxWidth >= 560) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: staffDetails),
                                  const SizedBox(width: 12),
                                  editButton,
                                ],
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                staffDetails,
                                const SizedBox(height: 12),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: editButton,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RoleMatrixSummary extends StatelessWidget {
  const _RoleMatrixSummary({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Role Access Matrix',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final role in UserRole.values) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBadge(
                      label: role.localizedLabel(strings),
                      tone: role.badgeTone,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      RolePermissions.summaryFor(role),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (role != UserRole.admin) const Divider(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}
