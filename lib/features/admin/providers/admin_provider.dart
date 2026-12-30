import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/domain/app_user.dart';
import '../data/admin_repository.dart';
import '../data/activity_log_repository.dart';
import '../domain/activity_log.dart';
import '../domain/pharmacy_settings.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return SupabaseAdminRepository(Supabase.instance.client);
});

final staffUsersProvider = FutureProvider<List<AppUser>>((ref) async {
  return ref.watch(adminRepositoryProvider).fetchAllUsers();
});

final pharmacySettingsProvider = FutureProvider<PharmacySettings>((ref) async {
  return ref.watch(adminRepositoryProvider).fetchSettings();
});

final activityLogRepositoryProvider = Provider<ActivityLogRepository>((ref) {
  return SupabaseActivityLogRepository(Supabase.instance.client);
});

final activityLogsProvider =
    FutureProvider.family<List<ActivityLog>, ActivityLogFilters>((
      ref,
      filters,
    ) {
      return ref
          .watch(activityLogRepositoryProvider)
          .fetchActivityLogs(filters: filters);
    });
