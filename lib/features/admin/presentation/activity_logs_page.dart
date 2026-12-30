import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/domain/user_role.dart';
import '../../auth/presentation/widgets/role_guard.dart';
import '../data/activity_log_repository.dart';
import '../domain/activity_log.dart';
import '../providers/admin_provider.dart';

class ActivityLogsPage extends ConsumerStatefulWidget {
  const ActivityLogsPage({super.key});

  @override
  ConsumerState<ActivityLogsPage> createState() => _ActivityLogsPageState();
}

class _ActivityLogsPageState extends ConsumerState<ActivityLogsPage> {
  final _searchCtrl = TextEditingController();
  final _actorCtrl = TextEditingController();
  final _actionCtrl = TextEditingController();
  String? _tableName;
  DateTimeRange? _dateRange;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _actorCtrl.dispose();
    _actionCtrl.dispose();
    super.dispose();
  }

  ActivityLogFilters get _filters => ActivityLogFilters(
    search: _searchCtrl.text,
    actorSearch: _actorCtrl.text,
    tableName: _tableName,
    action: _actionCtrl.text,
    startDate: _dateRange?.start,
    endDate: _dateRange?.end,
  );

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _dateRange,
    );
    if (range != null) setState(() => _dateRange = range);
  }

  void _clearFilters() {
    setState(() {
      _searchCtrl.clear();
      _actorCtrl.clear();
      _actionCtrl.clear();
      _tableName = null;
      _dateRange = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return RoleGuard(
      requiredPermission: Permission.viewActivityLogs,
      fallback: const Center(
        child: Text('You do not have access to activity logs.'),
      ),
      child: _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    final theme = Theme.of(context);
    final logsAsync = ref.watch(activityLogsProvider(_filters));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Activity Logs',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Audit trail for account, inventory, settings, and sale activity',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Search',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _actorCtrl,
                    decoration: const InputDecoration(labelText: 'Actor'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _actionCtrl,
                    decoration: const InputDecoration(labelText: 'Action'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String>(
                    initialValue: _tableName,
                    isDense: true,
                    decoration: const InputDecoration(
                      labelText: 'Module',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'users', child: Text('Users')),
                      DropdownMenuItem(
                        value: 'medicines',
                        child: Text('Medicines'),
                      ),
                      DropdownMenuItem(value: 'sales', child: Text('Sales')),
                      DropdownMenuItem(
                        value: 'pharmacy_settings',
                        child: Text('Settings'),
                      ),
                      DropdownMenuItem(value: 'auth', child: Text('Auth')),
                    ],
                    onChanged: (value) => setState(() => _tableName = value),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _pickDateRange,
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    _dateRange == null
                        ? 'Date'
                        : '${Formatters.date(_dateRange!.start)} - '
                              '${Formatters.date(_dateRange!.end)}',
                  ),
                ),
                if (_dateRange != null ||
                    _searchCtrl.text.isNotEmpty ||
                    _actorCtrl.text.isNotEmpty ||
                    _actionCtrl.text.isNotEmpty ||
                    _tableName != null)
                  TextButton(
                    onPressed: _clearFilters,
                    child: const Text('Clear'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        logsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Failed to load activity logs: $error',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
          data: (logs) {
            if (logs.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: Text('No activity logs found.')),
                ),
              );
            }
            return Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < logs.length; i++) ...[
                    _ActivityLogTile(
                      log: logs[i],
                      onTap: () => _showDetails(context, logs[i]),
                    ),
                    if (i != logs.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  void _showDetails(BuildContext context, ActivityLog log) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(log.action),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailRow('Actor', log.actorDisplayName),
                _DetailRow('When', Formatters.dateTime(log.createdAt)),
                _DetailRow('Module', log.tableName ?? '-'),
                _DetailRow('Record', log.recordId ?? '-'),
                if (log.category != null) _DetailRow('Category', log.category!),
                if (log.source != null) _DetailRow('Source', log.source!),
                const SizedBox(height: 12),
                Text(
                  'Details',
                  style: Theme.of(ctx).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    JsonEncoder.withIndent('  ').convert({
                      'details': log.details,
                      if (log.oldValues != null) 'old_values': log.oldValues,
                      if (log.newValues != null) 'new_values': log.newValues,
                    }),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _ActivityLogTile extends StatelessWidget {
  const _ActivityLogTile({required this.log, required this.onTap});

  final ActivityLog log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = log.action.contains('VOID')
        ? BadgeTone.warning
        : log.action.contains('LOGIN_FAILED') || log.action.contains('DELETE')
        ? BadgeTone.danger
        : BadgeTone.neutral;

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: AppColors.primary.withValues(alpha: 0.10),
        child: const Icon(Icons.history, color: AppColors.primary),
      ),
      title: Text(
        log.action,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${log.actorDisplayName}'
        '${log.tableName != null ? ' • ${log.tableName}' : ''}'
        ' • ${Formatters.dateTime(log.createdAt)}',
      ),
      trailing: Wrap(
        spacing: 6,
        children: [
          StatusBadge(
            label: log.tableName ?? 'system',
            tone: BadgeTone.neutral,
          ),
          StatusBadge(label: log.action, tone: tone),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
