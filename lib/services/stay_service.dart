// lib/services/stay_service.dart
//
// Data access for Stays (sql/stays.sql).
//
//   guest:  fetchListings(), fetchRoomTypes(), fetchUnavailableNights(),
//           requestBooking(), fetchMyBookings(), cancelBooking()
//   owner:  fetchStoreBookings(), respond(), saveRoomType(),
//           setRoomActive(), deleteRoomType(), saveDetails()
//
// The guest never writes the booking tables. request_stay_booking() reads the
// price from the room type, so the total is always the server's, and
// respond_stay_booking() re-checks every night before it confirms. Room
// types are written with plain table calls; RLS limits them to the owner and
// blocks silently (0 rows, no error), so every write checks a row came back.
//
// Cost: one query per screen load, one RPC for the whole calendar window
// (not one per month), and a realtime channel only while an owner or guest
// bookings screen is open. Photos are shrunk by the picker before upload
// (see room_type_editor_screen.dart), which is the cheapest egress saving.

import 'package:flutter/foundation.dart' show VoidCallback, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/stay_models.dart';
import '../utils/mime_type_helper.dart';
import 'store_service.dart';

class StayException implements Exception {
  const StayException(this.message);
  final String message;

  @override
  String toString() => message;
}

class StayService {
  StayService._();
  static final StayService instance = StayService._();

  static const String _bucket = 'stay-images';

  static const String _roomColumns =
      'id, store_id, name, description, price_per_night, rooms_total, '
      'max_guests, image_urls, is_active, price_period, deposit';

  static const String _bookingColumns =
      'id, booking_no, store_id, room_type_id, guest_name, guest_phone, '
      'check_in, check_out, nights, rooms, adults, total, payment_method, '
      'status, expires_at, created_at, '
      'stay_room_types(name), tour_places(name), stores(name, logo_url, cover_url, whatsapp)';

  /// Latest bookings only; older ones stay in the database.
  static const int _maxBookings = 200;
  static const int _maxListings = 60;

  SupabaseClient get _db => Supabase.instance.client;

  // ── Directory ─────────────────────────────────────────────────

  /// Active Stays centres that have at least one active room type, best
  /// rated first. The filter on categories.name keeps other service kinds
  /// out (same name match the rest of the app uses).
  /// Names are a bonus for search, so a failure here must not empty the list.
  Future<Map<Object?, String>> _businessNames(
      List<Map<String, dynamic>> rows) async {
    final ids = {
      for (final r in rows)
        if (r['business_id'] != null) r['business_id'] as Object,
    };
    if (ids.isEmpty) return {};
    try {
      final found = await _db
          .from('businesses')
          .select('id, name')
          .inFilter('id', ids.toList());
      return {for (final b in found) b['id']: b['name'] as String};
    } catch (e, st) {
      debugPrint('StayService business names failed: $e\n$st');
      return {};
    }
  }

  Future<List<StayListing>> fetchListings() async {
    try {
      final rows = await _db
          .from('stores')
          .select(
            'id, name, cover_url, logo_url, location, city_code, rating, '
            'review_count, created_at, service_details, business_id, '
            'categories!category_id!inner(name), '
            'stay_room_types(price_per_night, price_period, is_active)',
          )
          .eq('is_active', true)
          .eq('store_type', 'service')
          .ilike('categories.name', 'real estate%')
          .order('rating', ascending: false)
          .limit(_maxListings);
      // Places without a priced room are listed too; the card says so.
      final businesses = await _businessNames(rows);
      return [
        for (final row in rows)
          StayListing.fromMap({
            ...row,
            'business_name': businesses[row['business_id']],
          }),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.fetchListings failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  // ── Rooms ─────────────────────────────────────────────────────

  Future<List<StayRoomType>> fetchRoomTypes(
    String storeId, {
    bool includeInactive = false,
  }) async {
    try {
      var query = _db.from('stay_room_types').select(_roomColumns).eq(
            'store_id',
            storeId,
          );
      if (!includeInactive) query = query.eq('is_active', true);
      final rows = await query.order('price_per_night').limit(100);
      return [
        for (final row in rows)
          StayRoomType.fromMap(Map<String, dynamic>.from(row)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.fetchRoomTypes failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  /// Nights with no room left in [from, to). One call covers the whole
  /// calendar the guest can scroll through.
  Future<Set<DateTime>> fetchUnavailableNights(
    String roomTypeId,
    DateTime from,
    DateTime to,
  ) async {
    try {
      final rows = await _db.rpc('stay_unavailable_nights', params: {
        'p_room_type_id': roomTypeId,
        'p_from': stayDateKey(from),
        'p_to': stayDateKey(to),
      });
      return {
        for (final v in rows as List)
          if (v is String) _parseDate(v),
      };
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.fetchUnavailableNights failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  // ── Guest ─────────────────────────────────────────────────────

  Future<StayRequested> requestBooking({
    required String roomTypeId,
    required DateTime checkIn,
    required DateTime checkOut,
    required int rooms,
    required int adults,
  }) async {
    try {
      final result = await _db.rpc('request_stay_booking', params: {
        'p_room_type_id': roomTypeId,
        'p_check_in': stayDateKey(checkIn),
        'p_check_out': stayDateKey(checkOut),
        'p_rooms': rooms,
        'p_adults': adults,
      });
      final map = Map<String, dynamic>.from(result as Map);
      return StayRequested(
        id: map['id'] as String,
        bookingNo: (map['booking_no'] as num).toInt(),
        total: (map['total'] as num).toInt(),
      );
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.requestBooking failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  /// The signed-in guest's own bookings, newest first.
  Future<List<StayBooking>> fetchMyBookings() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw const StayException('Sign in to see your bookings.');
    try {
      final rows = await _db
          .from('stay_bookings')
          .select(_bookingColumns)
          .eq('guest_id', uid)
          .order('created_at', ascending: false)
          .limit(_maxBookings);
      return _bookings(rows);
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.fetchMyBookings failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  Future<void> cancelBooking(String bookingId) async {
    try {
      await _db.rpc('cancel_stay_booking', params: {'p_booking_id': bookingId});
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.cancelBooking failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  // ── Owner ─────────────────────────────────────────────────────

  /// Whether the signed-in user owns [storeId]. Decides which page a Stays
  /// centre opens (owner screen or guest page).
  Future<bool> isOwner(String storeId) async {
    if (_db.auth.currentUser == null) return false;
    try {
      final value =
          await _db.rpc('is_store_owner', params: {'p_store_id': storeId});
      return value == true;
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.isOwner failed: $e\n$st');
      return false;
    }
  }

  Future<List<StayBooking>> fetchStoreBookings(String storeId) async {
    try {
      final rows = await _db
          .from('stay_bookings')
          .select(_bookingColumns)
          .eq('store_id', storeId)
          .order('created_at', ascending: false)
          .limit(_maxBookings);
      return _bookings(rows);
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.fetchStoreBookings failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  Future<void> respond(String bookingId, {required bool confirm}) async {
    try {
      await _db.rpc('respond_stay_booking', params: {
        'p_booking_id': bookingId,
        'p_action': confirm ? 'confirm' : 'decline',
      });
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.respond failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  Future<void> saveRoomType({
    String? id,
    required String storeId,
    required String name,
    required String description,
    required int pricePerNight,
    required int roomsTotal,
    required int maxGuests,
    required List<String> imageUrls,
    required bool isActive,
    required bool isMonthly,
    int? deposit,
  }) async {
    final values = <String, dynamic>{
      'name': name.trim(),
      'description': description.trim(),
      'price_per_night': pricePerNight,
      'rooms_total': roomsTotal,
      'max_guests': maxGuests,
      'image_urls': imageUrls,
      'is_active': isActive,
      'price_period': isMonthly ? 'month' : 'night',
      'deposit': isMonthly ? deposit : null,
    };
    try {
      final rows = id == null
          ? await _db
              .from('stay_room_types')
              .insert({...values, 'store_id': storeId}).select('id')
          : await _db
              .from('stay_room_types')
              .update(values)
              .eq('id', id)
              .select('id');
      if (rows.isEmpty) {
        throw const StayException(
          'The room was not saved (no permission, or it no longer exists).',
        );
      }
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.saveRoomType failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  Future<void> setRoomActive(String roomTypeId, bool active) async {
    try {
      final rows = await _db
          .from('stay_room_types')
          .update({'is_active': active})
          .eq('id', roomTypeId)
          .select('id');
      if (rows.isEmpty) throw const StayException('Could not update the room.');
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.setRoomActive failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  /// Deleting also deletes that room's bookings (ON DELETE CASCADE). The
  /// owner screen only offers it when there are none still ahead; switching
  /// a room off is the normal way to stop selling it.
  Future<void> deleteRoomType(StayRoomType room) async {
    try {
      final rows = await _db
          .from('stay_room_types')
          .delete()
          .eq('id', room.id)
          .select('id');
      if (rows.isEmpty) throw const StayException('Could not delete the room.');
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.deleteRoomType failed: $e\n$st');
      throw StayException(_translate(e));
    }
    await removeImages(room.imageUrls);
  }

  // ── Property details (stores.service_details -> "stay") ───────

  Future<StayDetails> fetchDetails(String storeId) async {
    try {
      final row = await _db
          .from('stores')
          .select('service_details')
          .eq('id', storeId)
          .maybeSingle();
      return StayDetails.fromServiceDetails(row?['service_details']);
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.fetchDetails failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  /// Writes the "stay" key and leaves any other kind's details untouched.
  Future<void> saveDetails(String storeId, StayDetails details) async {
    try {
      final row = await _db
          .from('stores')
          .select('service_details')
          .eq('id', storeId)
          .maybeSingle();
      final current = row?['service_details'];
      final merged = <String, dynamic>{
        if (current is Map) ...Map<String, dynamic>.from(current),
        'stay': details.toJson(),
      };
      final rows = await _db
          .from('stores')
          .update({'service_details': merged})
          .eq('id', storeId)
          .select('id');
      if (rows.isEmpty) {
        throw const StayException(
          'Details were not saved (no permission or centre not found).',
        );
      }
    } on PostgrestException catch (e, st) {
      debugPrint('StayService.saveDetails failed: $e\n$st');
      throw StayException(_translate(e));
    }
  }

  // ── Photos ────────────────────────────────────────────────────

  /// Uploads a picked photo and returns its public URL.
  Future<String> uploadImage(String storeId, XFile file) async {
    final ext = file.path.split('.').last.toLowerCase();
    final path = '$storeId/${DateTime.now().microsecondsSinceEpoch}.$ext';
    try {
      final bytes = await file.readAsBytes();
      await _db.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mimeTypeForPath(file.path)),
          );
      return _db.storage.from(_bucket).getPublicUrl(path);
    } on StorageException catch (e, st) {
      debugPrint('StayService.uploadImage failed: $e\n$st');
      throw StayException('Photo upload failed: ${e.message}');
    }
  }

  /// Non-throwing: an orphaned file is better than failing the caller.
  Future<void> removeImages(Iterable<String> publicUrls) async {
    for (final url in publicUrls) {
      final ok = await StoreService.instance.deleteImage(
        bucket: _bucket,
        publicUrl: url,
      );
      if (!ok) debugPrint('StayService.removeImages: could not remove $url');
    }
  }

  // ── Live updates ──────────────────────────────────────────────

  /// Calls [onChange] whenever a booking of [storeId] is added or changed.
  RealtimeChannel subscribeStore(
    String storeId, {
    required VoidCallback onChange,
  }) {
    return _db
        .channel('stay_bookings:store:$storeId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'stay_bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'store_id',
            value: storeId,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  /// Calls [onChange] when one of the guest's bookings changes (the owner
  /// answered). Null when nobody is signed in.
  RealtimeChannel? subscribeMine({required VoidCallback onChange}) {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    return _db
        .channel('stay_bookings:guest:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'stay_bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'guest_id',
            value: uid,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  Future<void> unsubscribe(RealtimeChannel channel) async {
    try {
      await _db.removeChannel(channel);
    } catch (e, st) {
      debugPrint('StayService.unsubscribe failed: $e\n$st');
    }
  }

  // ── Helpers ───────────────────────────────────────────────────

  List<StayBooking> _bookings(List<dynamic> rows) => [
        for (final row in rows)
          StayBooking.fromMap(Map<String, dynamic>.from(row as Map)),
      ];

  DateTime _parseDate(String v) {
    final p = DateTime.parse(v);
    return DateTime(p.year, p.month, p.day);
  }

  /// Our functions raise plain sentences ("Those dates are fully booked."),
  /// which are safe to show as they are. Database-level errors get a
  /// generic line.
  String _translate(PostgrestException e) {
    final lower = e.message.toLowerCase();
    if (lower.contains('permission denied') || e.code == '42501') {
      return "You don't have permission to do that.";
    }
    if (e.code == 'P0001') return e.message;
    if (lower.contains('check constraint')) {
      return 'One of the values is too long or not allowed.';
    }
    return 'Something went wrong. Please try again.';
  }
}

// ── Providers ───────────────────────────────────────────────────

/// The Stays directory. Auto-disposed so a closed screen frees the list;
/// invalidate it after anything that changes a listing.
final stayListingsProvider =
    FutureProvider.autoDispose<List<StayListing>>((ref) {
  return StayService.instance.fetchListings();
});

/// Rooms a guest can book.
final stayRoomTypesProvider = FutureProvider.autoDispose
    .family<List<StayRoomType>, String>((ref, storeId) {
  return StayService.instance.fetchRoomTypes(storeId);
});

/// Every room, including switched-off ones, for the owner.
final stayOwnerRoomTypesProvider = FutureProvider.autoDispose
    .family<List<StayRoomType>, String>((ref, storeId) {
  return StayService.instance.fetchRoomTypes(storeId, includeInactive: true);
});

final stayDetailsProvider =
    FutureProvider.autoDispose.family<StayDetails, String>((ref, storeId) {
  return StayService.instance.fetchDetails(storeId);
});

final stayIsOwnerProvider =
    FutureProvider.autoDispose.family<bool, String>((ref, storeId) {
  return StayService.instance.isOwner(storeId);
});

/// City code -> name ("KLA" -> "Kampala"), used to match a destination to a
/// listing's city. Small and rarely changing, so it is kept for the session.
/// It is cosmetic: if it fails, destinations still match on the address text.
final stayCityNamesProvider = FutureProvider<Map<String, String>>((ref) async {
  try {
    final rows = await StoreService.instance.fetchActiveCities();
    return {
      for (final r in rows)
        if (r['code'] is String && r['name'] is String)
          r['code'] as String: r['name'] as String,
    };
  } catch (e, st) {
    debugPrint('stayCityNamesProvider failed: $e\n$st');
    return const {};
  }
});

/// The signed-in guest's bookings. Invalidate when the owner answers.
final stayMyBookingsProvider =
    FutureProvider.autoDispose<List<StayBooking>>((ref) {
  return StayService.instance.fetchMyBookings();
});

/// An owner's booking requests for one centre.
final stayStoreBookingsProvider = FutureProvider.autoDispose
    .family<List<StayBooking>, String>((ref, storeId) {
  return StayService.instance.fetchStoreBookings(storeId);
});
