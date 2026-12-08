import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/medicine.dart';

/// Contract for medicine inventory operations (FR-03, FR-04, FR-10).
abstract interface class MedicineRepository {
  Future<List<Medicine>> fetchMedicines({bool includeInactive = false});

  Future<Medicine?> findByBarcode(String barcode);

  Future<Medicine> createMedicine(MedicineInput input);

  Future<Medicine> updateMedicine(String id, MedicineInput input);

  Future<Medicine> adjustStock({
    required String medicineId,
    required int newQuantity,
    required String reason,
  });

  Future<Medicine> setMedicineActive({
    required String medicineId,
    required bool isActive,
  });
}

/// Supabase-backed implementation of [MedicineRepository].
class SupabaseMedicineRepository implements MedicineRepository {
  SupabaseMedicineRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Medicine>> fetchMedicines({bool includeInactive = false}) async {
    var query = _client.from('medicines').select();
    if (!includeInactive) {
      query = query.eq('is_active', true);
    }
    final rows = await query.order('name', ascending: true);
    return (rows as List<dynamic>)
        .map((row) => Medicine.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  @override
  Future<Medicine?> findByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return null;

    final data = await _client
        .from('medicines')
        .select()
        .eq('barcode', trimmed)
        .eq('is_active', true)
        .maybeSingle();

    if (data == null) return null;
    return Medicine.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<Medicine> createMedicine(MedicineInput input) async {
    final userId = _client.auth.currentUser?.id;
    final payload = {
      ...input.toDbMap(),
      'updated_by': ?userId,
    };

    final data = await _client
        .from('medicines')
        .insert(payload)
        .select()
        .single();

    final created = Medicine.fromJson(Map<String, dynamic>.from(data));
    await _logActivity(
      action: 'MEDICINE_CREATED',
      recordId: created.id,
      details: {
        'name': created.name,
        'category': created.category,
        'stock_quantity': created.stockQuantity,
        'unit_price': created.unitPrice,
      },
    );
    return created;
  }

  @override
  Future<Medicine> updateMedicine(String id, MedicineInput input) async {
    final userId = _client.auth.currentUser?.id;
    final payload = {
      ...input.toDbMap(),
      'updated_by': ?userId,
    };

    final data = await _client
        .from('medicines')
        .update(payload)
        .eq('id', id)
        .select()
        .single();

    final updated = Medicine.fromJson(Map<String, dynamic>.from(data));
    await _logActivity(
      action: 'MEDICINE_UPDATED',
      recordId: updated.id,
      details: {
        'name': updated.name,
        'stock_quantity': updated.stockQuantity,
        'unit_price': updated.unitPrice,
      },
    );
    return updated;
  }

  @override
  Future<Medicine> adjustStock({
    required String medicineId,
    required int newQuantity,
    required String reason,
  }) async {
    if (newQuantity < 0) {
      throw ArgumentError('Stock quantity cannot be negative.');
    }

    final userId = _client.auth.currentUser?.id;
    final data = await _client
        .from('medicines')
        .update({
          'stock_quantity': newQuantity,
          'updated_by': ?userId,
        })
        .eq('id', medicineId)
        .select()
        .single();

    final updated = Medicine.fromJson(Map<String, dynamic>.from(data));
    await _logActivity(
      action: 'STOCK_ADJUSTED',
      recordId: updated.id,
      details: {
        'name': updated.name,
        'new_quantity': newQuantity,
        'reason': reason.trim(),
      },
    );
    return updated;
  }

  @override
  Future<Medicine> setMedicineActive({
    required String medicineId,
    required bool isActive,
  }) async {
    final userId = _client.auth.currentUser?.id;
    final data = await _client
        .from('medicines')
        .update({
          'is_active': isActive,
          'updated_by': ?userId,
        })
        .eq('id', medicineId)
        .select()
        .single();

    final updated = Medicine.fromJson(Map<String, dynamic>.from(data));
    await _logActivity(
      action: isActive ? 'MEDICINE_ACTIVATED' : 'MEDICINE_DEACTIVATED',
      recordId: updated.id,
      details: {'name': updated.name},
    );
    return updated;
  }

  Future<void> _logActivity({
    required String action,
    required String recordId,
    Map<String, dynamic> details = const {},
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _client.from('activity_logs').insert({
        'user_id': userId,
        'action': action,
        'table_name': 'medicines',
        'record_id': recordId,
        'details': details,
      });
    } catch (error) {
      debugPrint('Medicine activity log skipped: $error');
    }
  }
}
