import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Result of a location request. Always check [status] before
/// trusting [position] — most UI flows should degrade to a
/// manual fallback (e.g. the existing city dropdown) rather
/// than block on this ever succeeding.
enum LocationStatus {
  success,
  serviceDisabled, // device GPS/location services are off
  permissionDenied, // user said no, can ask again
  permissionDeniedForever, // user said no permanently, must use settings
  timeout,
  error,
}

class LocationResult {
  final LocationStatus status;
  final Position? position;
  final String? message;

  const LocationResult({required this.status, this.position, this.message});

  bool get isSuccess => status == LocationStatus.success && position != null;
}

/// A nearby store/job/service row returned by the matching
/// Supabase RPC. Distance is pre-computed server-side via the
/// haversine_km SQL function — never recomputed on-device.
class NearbyResult {
  final String id;
  final String title;
  final String? imageUrl;
  final String? cityCode;
  final double distanceKm;

  NearbyResult({
    required this.id,
    required this.title,
    this.imageUrl,
    this.cityCode,
    required this.distanceKm,
  });

  factory NearbyResult.fromStoreRow(Map<String, dynamic> row) => NearbyResult(
        id: row['id'] as String,
        title: row['name'] as String,
        imageUrl: row['cover_url'] as String?,
        cityCode: row['city_code'] as String?,
        distanceKm: (row['distance_km'] as num).toDouble(),
      );

  factory NearbyResult.fromTitleRow(Map<String, dynamic> row) => NearbyResult(
        id: row['id'] as String,
        title: row['title'] as String,
        distanceKm: (row['distance_km'] as num).toDouble(),
      );
}

class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  final SupabaseClient _supabase = Supabase.instance.client;

  /// Single GPS snapshot. Use this at discrete moments (store
  /// creation, "near me" tap) — never start a continuous stream,
  /// it isn't needed here and drains battery on patchy networks.
  ///
  /// Always returns a [LocationResult] rather than throwing, so
  /// callers can branch on [LocationStatus] and fall back to
  /// manual city selection without a try/catch at every call site.
  Future<LocationResult> getCurrentSnapshot() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          status: LocationStatus.serviceDisabled,
          message: 'Location services are turned off on this device.',
        );
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationResult(
          status: LocationStatus.permissionDenied,
          message: 'Location permission was not granted.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          status: LocationStatus.permissionDeniedForever,
          message:
              'Location permission is permanently denied. Enable it from device settings to use this feature.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          // Medium is enough for "which city / how far" sorting.
          // High/best accuracy costs battery for no real benefit
          // at marketplace-radius distances.
        ),
      ).timeout(const Duration(seconds: 15));

      return LocationResult(status: LocationStatus.success, position: position);
    } on TimeoutException {
      return const LocationResult(
        status: LocationStatus.timeout,
        message: 'Could not get a location fix in time.',
      );
    } catch (e, st) {
      debugPrint('getCurrentSnapshot failed: $e\n$st');
      return LocationResult(
          status: LocationStatus.error, message: e.toString());
    }
  }

  /// Persists the current user's last known location via the
  /// save_user_location RPC. Fire-and-forget from the caller's
  /// perspective — failure here should never block whatever
  /// screen triggered it.
  Future<void> saveUserLocation(double lat, double lng) async {
    try {
      await _supabase.rpc('save_user_location', params: {
        'p_lat': lat,
        'p_lng': lng,
      });
    } catch (e, st) {
      // Logged but not surfaced: a failed location save must never
      // interrupt the user's actual task (browsing, posting, etc).
      debugPrint('save_user_location failed: $e\n$st');
    }
  }

  /// Convenience: capture + persist in one call, for screens
  /// that just want to "ping" the user's location in the
  /// background (e.g. on Market tab open).
  Future<LocationResult> captureAndSave() async {
    final result = await getCurrentSnapshot();
    if (result.isSuccess) {
      await saveUserLocation(
        result.position!.latitude,
        result.position!.longitude,
      );
    }
    return result;
  }

  /// Stores within [radiusKm] of the given point, nearest first.
  Future<List<NearbyResult>> nearbyStores({
    required double lat,
    required double lng,
    double radiusKm = 25,
  }) async {
    final rows = await _supabase.rpc('nearby_stores', params: {
      'user_lat': lat,
      'user_lng': lng,
      'radius_km': radiusKm,
    });
    return (rows as List)
        .map((row) => NearbyResult.fromStoreRow(row as Map<String, dynamic>))
        .toList();
  }

  /// Jobs within [radiusKm] of the given point, nearest first.
  Future<List<NearbyResult>> nearbyJobs({
    required double lat,
    required double lng,
    double radiusKm = 25,
  }) async {
    final rows = await _supabase.rpc('nearby_jobs', params: {
      'user_lat': lat,
      'user_lng': lng,
      'radius_km': radiusKm,
    });
    return (rows as List)
        .map((row) => NearbyResult.fromTitleRow(row as Map<String, dynamic>))
        .toList();
  }

  /// Services within [radiusKm] of the given point, nearest first.
  Future<List<NearbyResult>> nearbyServices({
    required double lat,
    required double lng,
    double radiusKm = 25,
  }) async {
    final rows = await _supabase.rpc('nearby_services', params: {
      'user_lat': lat,
      'user_lng': lng,
      'radius_km': radiusKm,
    });
    return (rows as List)
        .map((row) => NearbyResult.fromTitleRow(row as Map<String, dynamic>))
        .toList();
  }
}
