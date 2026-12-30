/// Immutable audit-log row returned from `public.activity_logs`.
class ActivityLog {
  const ActivityLog({
    required this.id,
    required this.userId,
    required this.action,
    required this.tableName,
    required this.recordId,
    required this.details,
    required this.createdAt,
    this.actorName,
    this.actorEmail,
    this.category,
    this.source,
    this.oldValues,
    this.newValues,
  });

  final String id;
  final String? userId;
  final String action;
  final String? tableName;
  final String? recordId;
  final Map<String, dynamic> details;
  final DateTime createdAt;
  final String? actorName;
  final String? actorEmail;
  final String? category;
  final String? source;
  final Map<String, dynamic>? oldValues;
  final Map<String, dynamic>? newValues;

  String get actorDisplayName {
    final name = actorName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = actorEmail?.trim() ?? '';
    if (email.isNotEmpty) return email;
    return userId?.isNotEmpty == true ? 'User $userId' : 'System';
  }

  factory ActivityLog.fromJson(Map<String, dynamic> json) {
    return ActivityLog(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString(),
      action: (json['action'] as String?)?.trim() ?? 'UNKNOWN',
      tableName: json['table_name'] as String?,
      recordId: json['record_id']?.toString(),
      details: _map(json['details']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toUtc() ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      actorName: json['actor_name'] as String?,
      actorEmail: json['actor_email'] as String?,
      category: json['category'] as String?,
      source: json['source'] as String?,
      oldValues: _nullableMap(json['old_values']),
      newValues: _nullableMap(json['new_values']),
    );
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const <String, dynamic>{};
  }

  static Map<String, dynamic>? _nullableMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }
}
