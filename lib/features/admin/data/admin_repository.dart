import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/domain/app_user.dart';
import '../../auth/domain/user_role.dart';
import '../domain/pharmacy_settings.dart';

/// Contract for staff management (FR-02) and pharmacy settings.
abstract interface class AdminRepository {
  Future<List<AppUser>> fetchAllUsers();

  Future<AppUser> updateUser({
    required String userId,
    required String fullName,
    required UserRole role,
    required bool isActive,
  });

  Future<PharmacySettings> fetchSettings();

  Future<PharmacySettings> updateSettings(PharmacySettings settings);
}

/// Supabase-backed implementation of [AdminRepository].
class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AppUser>> fetchAllUsers() async {
    final rows = await _client
        .from('users')
        .select()
        .order('created_at', ascending: true);

    return (rows as List<dynamic>)
        .map((row) => AppUser.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  @override
  Future<AppUser> updateUser({
    required String userId,
    required String fullName,
    required UserRole role,
    required bool isActive,
  }) async {
    final data = await _client
        .from('users')
        .update({
          'full_name': fullName.trim(),
          'role': role.dbValue,
          'is_active': isActive,
        })
        .eq('id', userId)
        .select()
        .single();

    final updated = AppUser.fromJson(Map<String, dynamic>.from(data));
    await _logActivity(
      action: 'USER_UPDATED',
      tableName: 'users',
      recordId: updated.id,
      details: {
        'email': updated.email,
        'role': updated.role.dbValue,
        'is_active': updated.isActive,
      },
    );
    return updated;
  }

  @override
  Future<PharmacySettings> fetchSettings() async {
    try {
      final data = await _client
          .from('pharmacy_settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (data == null) return const PharmacySettings();
      return PharmacySettings.fromJson(Map<String, dynamic>.from(data));
    } catch (error) {
      debugPrint('Using default pharmacy settings: $error');
      return const PharmacySettings();
    }
  }

  @override
  Future<PharmacySettings> updateSettings(PharmacySettings settings) async {
    final userId = _client.auth.currentUser?.id;
    final data = await _client
        .from('pharmacy_settings')
        .update({
          ...settings.toDbMap(),
          'updated_by': ?userId,
        })
        .eq('id', 1)
        .select()
        .single();

    final saved = PharmacySettings.fromJson(Map<String, dynamic>.from(data));
    await _logActivity(
      action: 'SETTINGS_UPDATED',
      tableName: 'pharmacy_settings',
      recordId: '1',
      details: saved.toDbMap(),
    );
    return saved;
  }

  Future<void> _logActivity({
    required String action,
    required String tableName,
    required String recordId,
    Map<String, dynamic> details = const {},
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _client.from('activity_logs').insert({
        'user_id': userId,
        'action': action,
        'table_name': tableName,
        'record_id': recordId,
        'details': details,
      });
    } catch (error) {
      debugPrint('Admin activity log skipped: $error');
    }
  }
}
