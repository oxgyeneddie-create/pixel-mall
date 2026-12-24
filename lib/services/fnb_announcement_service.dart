// lib/services/fnb_announcement_service.dart
//
// The announcement banner of a Food & Beverages centre
// (sql/fnb_announcements.sql). One row per centre: readers get one tiny
// query when the page opens; the owner writes through RPCs.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/fnb_announcement.dart';

class AnnouncementException implements Exception {
  const AnnouncementException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FnbAnnouncementService {
  FnbAnnouncementService._();
  static final FnbAnnouncementService instance = FnbAnnouncementService._();

  SupabaseClient get _db => Supabase.instance.client;

  /// The live announcement, or null. RLS already hides an expired one.
  Future<FnbAnnouncement?> fetch(String storeId) async {
    try {
      final row = await _db
          .from('store_announcements')
          .select('message, expires_at')
          .eq('store_id', storeId)
          .maybeSingle();
      if (row == null) return null;
      final announcement =
          FnbAnnouncement.fromMap(Map<String, dynamic>.from(row));
      return announcement.message.isEmpty ? null : announcement;
    } on PostgrestException catch (e, st) {
      debugPrint('FnbAnnouncementService.fetch failed: $e\n$st');
      throw AnnouncementException(_translate(e));
    }
  }

  /// [days] null = stays until removed.
  Future<void> post(String storeId, String message, {int? days}) async {
    try {
      await _db.rpc('set_store_announcement', params: {
        'p_store_id': storeId,
        'p_message': message.trim(),
        'p_days': days,
      });
    } on PostgrestException catch (e, st) {
      debugPrint('FnbAnnouncementService.post failed: $e\n$st');
      throw AnnouncementException(_translate(e));
    }
  }

  Future<void> clear(String storeId) async {
    try {
      await _db
          .rpc('clear_store_announcement', params: {'p_store_id': storeId});
    } on PostgrestException catch (e, st) {
      debugPrint('FnbAnnouncementService.clear failed: $e\n$st');
      throw AnnouncementException(_translate(e));
    }
  }

  String _translate(PostgrestException e) {
    if (e.code == 'P0001') return e.message;
    if (e.message.toLowerCase().contains('permission denied') ||
        e.code == '42501') {
      return "You don't have permission to do that.";
    }
    return 'Something went wrong. Please try again.';
  }
}

/// A centre's live announcement. Auto-disposed so a closed page does not
/// hold it; invalidate after the owner posts or removes one.
final fnbAnnouncementProvider =
    FutureProvider.autoDispose.family<FnbAnnouncement?, String>((ref, storeId) {
  return FnbAnnouncementService.instance.fetch(storeId);
});
