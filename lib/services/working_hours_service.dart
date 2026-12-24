// lib/services/working_hours_service.dart
//
// Reads and writes stores.working_hours (sql/005_working_hours.sql).
// Kept separate from StoreService so buyers' store pages fetch only
// this one small column. Owner-only writes are enforced by the stores
// RLS update policy; save() also checks that a row was actually
// updated, because RLS blocks silently (0 rows, no error).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/working_hours.dart';

class WorkingHoursService {
  WorkingHoursService._();
  static final WorkingHoursService instance = WorkingHoursService._();

  final SupabaseClient _client = Supabase.instance.client;

  /// Returns null when the store has no hours set.
  Future<WorkingHours?> fetch(String storeId) async {
    final row = await _client
        .from('stores')
        .select('working_hours')
        .eq('id', storeId)
        .maybeSingle();
    if (row == null) return null;
    return WorkingHours.fromJson(row['working_hours']);
  }

  Future<void> save(String storeId, WorkingHours hours) async {
    final rows = await _client
        .from('stores')
        .update({'working_hours': hours.toJson()})
        .eq('id', storeId)
        .select('id');
    if ((rows as List).isEmpty) {
      throw Exception(
          'Working hours were not saved (no permission or store not found).');
    }
  }
}

final storeHoursProvider =
    FutureProvider.family<WorkingHours?, String>((ref, storeId) {
  return WorkingHoursService.instance.fetch(storeId);
});
