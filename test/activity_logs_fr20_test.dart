import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/admin/data/activity_log_repository.dart';
import 'package:pharmacy_pos/features/admin/domain/activity_log.dart';
import 'package:pharmacy_pos/features/admin/presentation/activity_logs_page.dart';
import 'package:pharmacy_pos/features/admin/providers/admin_provider.dart';
import 'package:pharmacy_pos/features/auth/data/auth_repository.dart';
import 'package:pharmacy_pos/features/auth/domain/app_user.dart';
import 'package:pharmacy_pos/features/auth/domain/user_role.dart';
import 'package:pharmacy_pos/features/auth/presentation/widgets/role_guard.dart';
import 'package:pharmacy_pos/features/auth/providers/auth_provider.dart';

class _FakeActivityLogRepository implements ActivityLogRepository {
  _FakeActivityLogRepository(this.logs);

  final List<ActivityLog> logs;
  ActivityLogFilters? lastFilters;

  @override
  Future<List<ActivityLog>> fetchActivityLogs({
    required ActivityLogFilters filters,
    int limit = 500,
  }) async {
    lastFilters = filters;
    return logs
        .where((log) => matchesActivityLogFilters(log, filters))
        .toList();
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 1, 10, 30);
  final sampleLogs = <ActivityLog>[
    ActivityLog(
      id: 'log-1',
      userId: 'admin-id',
      action: 'SALE_VOIDED',
      tableName: 'sales',
      recordId: 'sale-1',
      details: const {'receipt_number': 'RCP-1001', 'reason': 'Incorrect item'},
      createdAt: now,
      actorName: 'Admin User',
      actorEmail: 'admin@pharmacy.lk',
    ),
    ActivityLog(
      id: 'log-2',
      userId: 'cashier-id',
      action: 'STOCK_QUANTITY_CHANGED_DB',
      tableName: 'medicines',
      recordId: 'medicine-1',
      details: const {'old_quantity': 5, 'new_quantity': 12},
      createdAt: now.subtract(const Duration(days: 2)),
      actorName: 'Nimal Perera',
      actorEmail: 'nimal@pharmacy.lk',
    ),
  ];

  AppUser user(UserRole role) => AppUser(
    id: 'user-id',
    fullName: '${role.dbValue} User',
    email: '${role.dbValue}@pharmacy.lk',
    role: role,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  test(
    'admin and supervisor are allowed to view activity logs; cashier is denied',
    () {
      expect(user(UserRole.admin).can(Permission.viewActivityLogs), isTrue);
      expect(
        user(UserRole.supervisor).can(Permission.viewActivityLogs),
        isTrue,
      );
      expect(user(UserRole.cashier).can(Permission.viewActivityLogs), isFalse);
    },
  );

  testWidgets('RoleGuard gates the activity logs screen by role', (
    tester,
  ) async {
    Future<void> pumpFor(AppUser currentUser) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [currentUserProvider.overrideWithValue(currentUser)],
          child: const MaterialApp(
            home: Scaffold(
              body: RoleGuard(
                requiredPermission: Permission.viewActivityLogs,
                fallback: Text('Denied'),
                child: Text('Allowed'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpFor(user(UserRole.supervisor));
    expect(find.text('Allowed'), findsOneWidget);

    await pumpFor(user(UserRole.cashier));
    expect(find.text('Denied'), findsOneWidget);
  });

  testWidgets('activity log rows render and JSON details open', (tester) async {
    final repo = _FakeActivityLogRepository(sampleLogs);
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user(UserRole.admin)),
          activityLogRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: ActivityLogsPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Activity Logs'), findsOneWidget);
    expect(find.text('SALE_VOIDED'), findsWidgets);
    expect(find.text('STOCK_QUANTITY_CHANGED_DB'), findsWidgets);

    await tester.tap(find.text('SALE_VOIDED').first);
    await tester.pumpAndSettle();

    expect(find.text('Details'), findsOneWidget);
    expect(find.textContaining('RCP-1001'), findsOneWidget);
    expect(find.textContaining('Incorrect item'), findsOneWidget);
  });

  test('text, actor, module, action and date filters are applied together', () {
    final log = sampleLogs.first;

    expect(
      matchesActivityLogFilters(
        log,
        ActivityLogFilters(
          search: 'RCP-1001',
          actorSearch: 'admin',
          tableName: 'sales',
          action: 'VOID',
          startDate: DateTime.utc(2026, 12, 1),
          endDate: DateTime.utc(2026, 12, 1),
        ),
      ),
      isTrue,
    );

    expect(
      matchesActivityLogFilters(
        log,
        const ActivityLogFilters(
          search: 'not-present',
          actorSearch: 'nimal',
          tableName: 'medicines',
          action: 'STOCK',
          startDate: null,
          endDate: null,
        ),
      ),
      isFalse,
    );
  });

  test('date range excludes logs outside the inclusive range', () {
    const filters = ActivityLogFilters(startDate: null, endDate: null);
    expect(matchesActivityLogFilters(sampleLogs.first, filters), isTrue);

    final range = ActivityLogFilters(
      startDate: DateTime.utc(2026, 11, 29),
      endDate: DateTime.utc(2026, 11, 30),
    );
    expect(matchesActivityLogFilters(sampleLogs.first, range), isFalse);
    expect(matchesActivityLogFilters(sampleLogs.last, range), isTrue);
  });

  testWidgets('search, actor, action and module filters reach the repository', (
    tester,
  ) async {
    final repo = _FakeActivityLogRepository(sampleLogs);
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user(UserRole.supervisor)),
          activityLogRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: ActivityLogsPage())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Search',
      ),
      'RCP-1001',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Actor',
      ),
      'admin',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Action',
      ),
      'VOID',
    );
    await tester.tap(
      find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'Module',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sales').last);
    await tester.pumpAndSettle();

    expect(repo.lastFilters?.search, 'RCP-1001');
    expect(repo.lastFilters?.actorSearch, 'admin');
    expect(repo.lastFilters?.action, 'VOID');
    expect(repo.lastFilters?.tableName, 'sales');
  });

  test('auth audit helper swallows logging errors', () async {
    var reportedError = false;

    await writeActivityLogSafely(
      () async => throw StateError('audit insert failed'),
      onError: (_) => reportedError = true,
    );

    expect(reportedError, isTrue);
  });
}
