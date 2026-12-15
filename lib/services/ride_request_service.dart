// lib/services/ride_request_service.dart
//
// Ride requests (sql/ride_requests.sql).
//
//   passenger: placeRequest(), fetchMyLatest(), cancel(), subscribeMine()
//   rider:     fetchForStore(), countNew(), markReviewing(), accept(),
//              decline(), complete(), subscribeStore()
//
// The passenger never writes the table: placeRequest() calls an RPC that
// checks the rider is active and online, and limits open requests. Status
// changes are an RPC too, which only allows the next legal step.
//
// Cost: one query per screen load (latest 100 requests), and a realtime
// channel that exists only while a request screen or a rider page is open.

import 'package:flutter/foundation.dart' show VoidCallback, debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/ride_request.dart';

class RideRequestException implements Exception {
  const RideRequestException(this.message);
  final String message;

  @override
  String toString() => message;
}

class RideRequestService {
  RideRequestService._();
  static final RideRequestService instance = RideRequestService._();

  static const String _columns =
      'id, store_id, passenger_name, passenger_phone, pickup, destination, '
      'note, status, created_at';

  static const int _maxRows = 100;

  SupabaseClient get _db => Supabase.instance.client;

  // ── Passenger ─────────────────────────────────────────────────

  Future<void> placeRequest({
    required String storeId,
    required String pickup,
    required String destination,
    String? note,
  }) async {
    try {
      await _db.rpc('place_ride_request', params: {
        'p_store_id': storeId,
        'p_pickup': pickup,
        'p_destination': destination,
        'p_note': note,
      });
    } on PostgrestException catch (e, st) {
      debugPrint('RideRequestService.placeRequest failed: $e\n$st');
      throw RideRequestException(_translate(e));
    }
  }

  /// The signed-in passenger's latest request to one rider (null if none).
  Future<RideRequest?> fetchMyLatest(String storeId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    try {
      final row = await _db
          .from('ride_requests')
          .select(_columns)
          .eq('store_id', storeId)
          .eq('passenger_id', uid)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return row == null
          ? null
          : RideRequest.fromMap(Map<String, dynamic>.from(row));
    } on PostgrestException catch (e, st) {
      debugPrint('RideRequestService.fetchMyLatest failed: $e\n$st');
      throw RideRequestException(_translate(e));
    }
  }

  Future<void> cancel(String requestId) =>
      _setStatus(requestId, RideRequestStatus.cancelled);

  /// Calls [onChange] when one of the passenger's requests to [storeId]
  /// changes (the rider moved it along). Close it with [unsubscribe].
  RealtimeChannel? subscribeMine(
    String storeId, {
    required VoidCallback onChange,
  }) {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    return _db
        .channel('my_ride_requests:$uid:$storeId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'ride_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'passenger_id',
            value: uid,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  // ── Rider ─────────────────────────────────────────────────────

  Future<List<RideRequest>> fetchForStore(String storeId) async {
    try {
      final rows = await _db
          .from('ride_requests')
          .select(_columns)
          .eq('store_id', storeId)
          .order('created_at', ascending: false)
          .limit(_maxRows);
      return [
        for (final row in rows)
          RideRequest.fromMap(Map<String, dynamic>.from(row)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('RideRequestService.fetchForStore failed: $e\n$st');
      throw RideRequestException(_translate(e));
    }
  }

  /// Requests the rider has not opened yet (capped at 100, like the list).
  Future<int> countNew(String storeId) async {
    try {
      final rows = await _db
          .from('ride_requests')
          .select('id')
          .eq('store_id', storeId)
          .eq('status', RideRequestStatus.sent.name)
          .limit(_maxRows);
      return rows.length;
    } on PostgrestException catch (e, st) {
      debugPrint('RideRequestService.countNew failed: $e\n$st');
      return 0;
    }
  }

  Future<void> markReviewing(String id) =>
      _setStatus(id, RideRequestStatus.reviewing);
  Future<void> accept(String id) => _setStatus(id, RideRequestStatus.confirmed);
  Future<void> decline(String id) => _setStatus(id, RideRequestStatus.declined);
  Future<void> complete(String id) =>
      _setStatus(id, RideRequestStatus.completed);

  /// Calls [onChange] whenever a request of [storeId] is added or changed.
  /// Close it with [unsubscribe].
  RealtimeChannel subscribeStore(
    String storeId, {
    required VoidCallback onChange,
  }) {
    return _db
        .channel('ride_requests:$storeId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'ride_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'store_id',
            value: storeId,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  Future<void> unsubscribe(RealtimeChannel channel) async {
    try {
      await _db.removeChannel(channel);
    } catch (e, st) {
      debugPrint('RideRequestService.unsubscribe failed: $e\n$st');
    }
  }

  // ── Shared ────────────────────────────────────────────────────

  Future<void> _setStatus(String id, RideRequestStatus status) async {
    try {
      await _db.rpc('set_ride_request_status', params: {
        'p_request_id': id,
        'p_status': status.name,
      });
    } on PostgrestException catch (e, st) {
      debugPrint('RideRequestService._setStatus(${status.name}) failed: '
          '$e\n$st');
      throw RideRequestException(_translate(e));
    }
  }

  /// The SQL functions raise readable messages; show those, and a generic
  /// line for anything else (network, permissions).
  String _translate(PostgrestException e) {
    final m = e.message.trim();
    final readable = e.code == 'P0001' && m.isNotEmpty;
    return readable ? m : "Couldn't reach the server. Try again.";
  }
}
