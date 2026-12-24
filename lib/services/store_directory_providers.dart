// lib/services/store_directory_providers.dart
//
// Data for the store cards (Market "Popular Shops" and the Explore
// stores screen). Plain select queries on the existing stores table; no new
// SQL.
//
//  - cityNamesProvider            city code -> city name, one small query
//  - explorePopularStoresProvider top 20 product stores by sales
//  - exploreNearbyStoresProvider  nearby_stores RPC (8 km), nearest first
//  - storesByCategoryProvider     one query, grouped into category rows
//
// Every provider logs its failure and rethrows, so each section can show its
// own message and Retry.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Columns the store cards read.
const String kStoreCardColumns =
    'id, name, store_slug, logo_url, cover_url, rating, review_count, '
    'city_code';

/// Radius of the "Shops in your area" row, same as the old Near You row.
const double kNearbyRadiusKm = 8;

/// city_code -> city name, e.g. {'KLA': 'Kampala'}.
final cityNamesProvider = FutureProvider<Map<String, String>>((ref) async {
  try {
    final rows = await Supabase.instance.client
        .from('cities')
        .select('code, name')
        .eq('is_active', true);
    return {
      for (final r in List<Map<String, dynamic>>.from(rows))
        r['code'] as String: r['name'] as String,
    };
  } catch (e, st) {
    debugPrint('cityNamesProvider failed: $e\n$st');
    rethrow;
  }
});

final explorePopularStoresProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  try {
    final res = await Supabase.instance.client
        .from('stores')
        .select(kStoreCardColumns)
        .eq('is_active', true)
        .eq('store_type', 'product')
        .order('total_sales', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(res);
  } catch (e, st) {
    debugPrint('explorePopularStoresProvider failed: $e\n$st');
    rethrow;
  }
});

/// Stores within [kNearbyRadiusKm], nearest first. Each row carries
/// distance_km from the RPC.
final exploreNearbyStoresProvider = FutureProvider.family<
    List<Map<String, dynamic>>,
    ({double lat, double lng})>((ref, coords) async {
  try {
    final res = await Supabase.instance.client.rpc('nearby_stores', params: {
      'user_lat': coords.lat,
      'user_lng': coords.lng,
      'radius_km': kNearbyRadiusKm,
    });
    return List<Map<String, dynamic>>.from(res as List);
  } catch (e, st) {
    debugPrint('exploreNearbyStoresProvider failed: $e\n$st');
    rethrow;
  }
});

/// One category row of stores.
class StoreCategoryGroup {
  const StoreCategoryGroup(this.name, this.stores);

  final String name;
  final List<Map<String, dynamic>> stores;
}

/// Newest-best 60 product stores in one query, grouped by category on the
/// device. Biggest groups first, at most 8 groups of 10 stores each, so a
/// large marketplace cannot turn this screen into a download.
final storesByCategoryProvider =
    FutureProvider<List<StoreCategoryGroup>>((ref) async {
  try {
    final res = await Supabase.instance.client
        .from('stores')
        .select('$kStoreCardColumns, categories!category_id(name)')
        .eq('is_active', true)
        .eq('store_type', 'product')
        .order('total_sales', ascending: false)
        .limit(60);

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final row in List<Map<String, dynamic>>.from(res)) {
      final join = row['categories'];
      final name = join is Map && join['name'] is String
          ? join['name'] as String
          : 'Other';
      grouped.putIfAbsent(name, () => []).add(row);
    }

    final groups = [
      for (final e in grouped.entries)
        StoreCategoryGroup(e.key, e.value.take(10).toList()),
    ]..sort((a, b) => b.stores.length.compareTo(a.stores.length));

    return groups.take(8).toList();
  } catch (e, st) {
    debugPrint('storesByCategoryProvider failed: $e\n$st');
    rethrow;
  }
});
