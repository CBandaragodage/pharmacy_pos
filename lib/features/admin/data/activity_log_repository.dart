import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/activity_log.dart';

class ActivityLogFilters {
  const ActivityLogFilters({
    this.search = '',
    this.actorSearch = '',
    this.tableName,
    this.action = '',
    this.startDate,
    this.endDate,
  });

  final String search;
  final String actorSearch;
  final String? tableName;
  final String action;
  final DateTime? startDate;
  final DateTime? endDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActivityLogFilters &&
          search == other.search &&
          actorSearch == other.actorSearch &&
          tableName == other.tableName &&
          action == other.action &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode =>
      Object.hash(search, actorSearch, tableName, action, startDate, endDate);
}

bool matchesActivityLogFilters(ActivityLog log, ActivityLogFilters filters) {
  final search = filters.search.trim().toLowerCase();
  if (search.isNotEmpty) {
    final searchable = [
      log.action,
      log.tableName ?? '',
      log.recordId ?? '',
      log.actorName ?? '',
      log.actorEmail ?? '',
      log.category ?? '',
      log.source ?? '',
      log.details.toString(),
      log.oldValues?.toString() ?? '',
      log.newValues?.toString() ?? '',
    ].join(' ').toLowerCase();
    if (!searchable.contains(search)) return false;
  }

  final actorSearch = filters.actorSearch.trim().toLowerCase();
  if (actorSearch.isNotEmpty) {
    final searchableActor = [
      log.actorName ?? '',
      log.actorEmail ?? '',
      log.userId ?? '',
    ].join(' ').toLowerCase();
    if (!searchableActor.contains(actorSearch)) return false;
  }

  if (filters.tableName != null &&
      filters.tableName!.trim().isNotEmpty &&
      log.tableName != filters.tableName!.trim()) {
    return false;
  }

  if (filters.action.trim().isNotEmpty &&
      !log.action.toLowerCase().contains(filters.action.trim().toLowerCase())) {
    return false;
  }

  if (filters.startDate != null) {
    final start = DateTime.utc(
      filters.startDate!.year,
      filters.startDate!.month,
      filters.startDate!.day,
    );
    if (log.createdAt.isBefore(start)) return false;
  }

  if (filters.endDate != null) {
    final exclusiveEnd = DateTime.utc(
      filters.endDate!.year,
      filters.endDate!.month,
      filters.endDate!.day,
    ).add(const Duration(days: 1));
    if (!log.createdAt.isBefore(exclusiveEnd)) return false;
  }

  return true;
}

abstract interface class ActivityLogRepository {
  Future<List<ActivityLog>> fetchActivityLogs({
    required ActivityLogFilters filters,
    int limit = 500,
  });
}

class SupabaseActivityLogRepository implements ActivityLogRepository {
  SupabaseActivityLogRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<ActivityLog>> fetchActivityLogs({
    required ActivityLogFilters filters,
    int limit = 500,
  }) async {
    var query = _client.from('activity_logs').select();

    if (filters.tableName != null && filters.tableName!.trim().isNotEmpty) {
      query = query.eq('table_name', filters.tableName!.trim());
    }
    if (filters.action.trim().isNotEmpty) {
      query = query.ilike('action', '%${filters.action.trim()}%');
    }
    if (filters.startDate != null) {
      query = query.gte(
        'created_at',
        DateTime.utc(
          filters.startDate!.year,
          filters.startDate!.month,
          filters.startDate!.day,
        ).toIso8601String(),
      );
    }
    if (filters.endDate != null) {
      final exclusiveEnd = DateTime.utc(
        filters.endDate!.year,
        filters.endDate!.month,
        filters.endDate!.day,
      ).add(const Duration(days: 1));
      query = query.lt('created_at', exclusiveEnd.toIso8601String());
    }

    final rows = await query.order('created_at', ascending: false).limit(limit);

    final actorMap = await _fetchActors(
      (rows as List<dynamic>)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList(),
    );

    return (rows)
        .map((row) {
          final map = Map<String, dynamic>.from(row as Map);
          final actor = actorMap[map['user_id']?.toString()];
          if (actor != null) {
            map['actor_name'] = actor['full_name'];
            map['actor_email'] = actor['email'];
          }
          return ActivityLog.fromJson(map);
        })
        .where((log) => matchesActivityLogFilters(log, filters))
        .toList();
  }

  Future<Map<String, Map<String, dynamic>>> _fetchActors(
    List<Map<String, dynamic>> rows,
  ) async {
    final userIds = rows
        .map((row) => row['user_id']?.toString())
        .whereType<String>()
        .toSet()
        .toList();
    if (userIds.isEmpty) return const {};

    try {
      final actorRows = await _client
          .from('users')
          .select('id, full_name, email')
          .inFilter('id', userIds);

      return {
        for (final row in actorRows)
          Map<String, dynamic>.from(row)['id'].toString():
              Map<String, dynamic>.from(row),
      };
    } catch (_) {
      // The audit page can still render actor IDs; profile lookup is optional.
      return const {};
    }
  }
}
