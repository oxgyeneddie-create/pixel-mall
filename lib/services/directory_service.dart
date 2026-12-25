// lib/services/directory_service.dart
//
// Data access for the Rides and Education home screens.
//
//   lists:    fetchRides(), fetchSchools()
//   details:  fetchServiceDetails(), saveRideDetails(), saveEducationDetails()
//
// No new tables or functions: both kinds are rows of `stores`
// (store_type = 'service') and keep their extra details in
// stores.service_details (see directory_models.dart).
//
// Cost: one query per list load, capped at 60 rows and selecting only the
// columns a card shows. The category filter is a join on categories.name
// (the same name match the rest of the app uses). RLS limits the writes to
// the centre's owner and blocks silently (0 rows, no error), so every write
// checks that a row came back.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/directory_models.dart';

class DirectoryException implements Exception {
  const DirectoryException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DirectoryService {
  DirectoryService._();
  static final DirectoryService instance = DirectoryService._();

  static const int _maxListings = 60;

  static const String _listColumns =
      'id, name, cover_url, logo_url, location, city_code, rating, '
      'review_count, created_at, provider_type, service_details, lat, lng, '
      'categories!category_id!inner(name)';

  SupabaseClient get _db => Supabase.instance.client;

  // ── Lists ─────────────────────────────────────────────────────

  Future<List<DirectoryListing>> fetchRides() => _fetch('transport%');

  Future<List<DirectoryListing>> fetchSchools() => _fetch('educat%');

  Future<List<DirectoryListing>> _fetch(String categoryPattern) async {
    try {
      final rows = await _db
          .from('stores')
          .select(_listColumns)
          .eq('is_active', true)
          .eq('store_type', 'service')
          .ilike('categories.name', categoryPattern)
          .order('rating', ascending: false)
          .limit(_maxListings);
      return [
        for (final row in rows)
          DirectoryListing.fromMap(Map<String, dynamic>.from(row)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('DirectoryService._fetch($categoryPattern) failed: $e\n$st');
      throw const DirectoryException(
        "Couldn't load the list. Check your connection and try again.",
      );
    }
  }

  // ── Details (stores.service_details) ──────────────────────────

  /// The whole service_details value of one centre (null when none).
  Future<Object?> fetchServiceDetails(String storeId) async {
    try {
      final row = await _db
          .from('stores')
          .select('service_details')
          .eq('id', storeId)
          .maybeSingle();
      return row?['service_details'];
    } on PostgrestException catch (e, st) {
      debugPrint('DirectoryService.fetchServiceDetails failed: $e\n$st');
      throw const DirectoryException("Couldn't load the details.");
    }
  }

  Future<void> saveRideDetails(String storeId, RideDetails details) =>
      _merge(storeId, 'ride', details.toJson());

  Future<void> saveEducationDetails(
    String storeId,
    EducationDetails details,
  ) =>
      _merge(storeId, 'education', details.toJson());

  /// Writes one key of service_details and leaves the others (fnb, stay)
  /// untouched.
  Future<void> _merge(
    String storeId,
    String key,
    Map<String, dynamic> block,
  ) async {
    try {
      final current = await fetchServiceDetails(storeId);
      final merged = <String, dynamic>{
        if (current is Map) ...Map<String, dynamic>.from(current),
        key: block,
      };
      final rows = await _db
          .from('stores')
          .update({'service_details': merged})
          .eq('id', storeId)
          .select('id');
      if (rows.isEmpty) {
        throw const DirectoryException(
          'Details were not saved (no permission or centre not found).',
        );
      }
    } on PostgrestException catch (e, st) {
      debugPrint('DirectoryService._merge($key) failed: $e\n$st');
      throw const DirectoryException("Couldn't save the details. Try again.");
    }
  }
}

// ── Providers ───────────────────────────────────────────────────

final ridesProvider =
    FutureProvider.autoDispose<List<DirectoryListing>>(
  (ref) => DirectoryService.instance.fetchRides(),
);

final schoolsProvider =
    FutureProvider.autoDispose<List<DirectoryListing>>(
  (ref) => DirectoryService.instance.fetchSchools(),
);

/// One centre's service_details, for the details card on its page.
final centreDetailsProvider =
    FutureProvider.autoDispose.family<Object?, String>(
  (ref, storeId) => DirectoryService.instance.fetchServiceDetails(storeId),
);
