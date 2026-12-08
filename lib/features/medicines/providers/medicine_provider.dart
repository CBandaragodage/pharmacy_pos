import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/medicine_repository.dart';
import '../domain/medicine.dart';

final medicineRepositoryProvider = Provider<MedicineRepository>((ref) {
  return SupabaseMedicineRepository(Supabase.instance.client);
});

/// Active medicines catalog used in POS search & selection (FR-03, FR-04).
final activeMedicinesProvider = FutureProvider<List<Medicine>>((ref) async {
  return ref.watch(medicineRepositoryProvider).fetchMedicines(
        includeInactive: false,
      );
});

/// Full inventory catalog including inactive medicines (FR-10).
final allMedicinesProvider = FutureProvider<List<Medicine>>((ref) async {
  return ref.watch(medicineRepositoryProvider).fetchMedicines(
        includeInactive: true,
      );
});

/// Helper to invalidate both medicine catalog providers after edits or sales.
void invalidateMedicineProviders(WidgetRef ref) {
  ref.invalidate(activeMedicinesProvider);
  ref.invalidate(allMedicinesProvider);
}
