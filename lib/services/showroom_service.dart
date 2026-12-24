// lib/services/showroom_service.dart
//
// Data access for Showroom (landing page + player).
//
// Cost: the landing page is three small queries (followed stores, Explore,
// Service Center) plus one cached lookup of city names, and runs only when
// the tab is first opened or pulled to refresh.
//
// Identity: `video_likes.user_id` and `follows.follower_id` reference
// public.users.id, which is NOT the auth uid (users.auth_id holds that).
// The id is resolved once and cached per signed-in account.

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/video_model.dart';
import 'store_page_service.dart';
import 'store_service.dart';

class ShowroomException implements Exception {
  const ShowroomException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ShowroomService {
  ShowroomService._();
  static final ShowroomService instance = ShowroomService._();

  static const int _followedLimit = 20;
  static const int _exploreFetch = 24;
  static const int _serviceFetch = 20;

  static const String _select = '''
    id, uploader_id, store_id, kind, title, caption, tags,
    stream_url, thumbnail_url, like_count,
    uploader:users!uploader_id ( id, display_name, username, avatar_url ),
    store:stores!store_id ( id, name, logo_url, city_code ),
    product:products!product_id ( id, title, price )
  ''';

  SupabaseClient get _db => Supabase.instance.client;

  String? _cachedAuthId;
  String? _cachedUserId;
  Map<String, String>? _cityNames; // code -> name, loaded once per session

  bool get isSignedIn => _db.auth.currentUser != null;

  // ── Landing page ──────────────────────────────────────────────

  Future<ShowroomLanding> fetchLanding() async {
    try {
      final results = await Future.wait<Object?>([
        _fetchExplore(),
        _fetchServices(),
        _fetchFollowedStores(),
        _loadCityNames(),
      ]);

      final cities = results[3] as Map<String, String>;
      var explore = results[0] as List<ShowroomVideo>;
      var services = results[1] as List<ShowroomVideo>;
      final followed = results[2] as List<ShowroomStoreRef>;

      final liked = await _likedIds([
        ...explore.map((v) => v.id),
        ...services.map((v) => v.id),
      ]);

      ShowroomVideo finish(ShowroomVideo v) {
        var out = v;
        final store = v.store;
        if (store != null && store.cityCode != null) {
          out = out.copyWith(store: store.withCityName(cities[store.cityCode]));
        }
        return liked.contains(v.id) ? out.copyWith(isLiked: true) : out;
      }

      explore = explore.map(finish).toList();
      services = services.map(finish).toList();

      return ShowroomLanding(
        followedStores: followed,
        explore: explore,
        services: services,
      );
    } on PostgrestException catch (e, st) {
      debugPrint('ShowroomService.fetchLanding failed: ${e.message}\n$st');
      throw const ShowroomException('Could not load Showroom. Try again.');
    } catch (e, st) {
      debugPrint('ShowroomService.fetchLanding failed: $e\n$st');
      throw const ShowroomException(
          'Could not load Showroom. Check your connection.');
    }
  }

  /// Newest normal (non-service) videos, shuffled so Explore feels fresh.
  Future<List<ShowroomVideo>> _fetchExplore() async {
    final rows = await _db
        .from('videos')
        .select(_select)
        .eq('is_active', true)
        .not('stream_url', 'is', null)
        .or('kind.is.null,kind.neq.service')
        .order('created_at', ascending: false)
        .limit(_exploreFetch);
    final videos = _parse(rows)..shuffle(Random());
    return videos;
  }

  Future<List<ShowroomVideo>> _fetchServices() async {
    final rows = await _db
        .from('videos')
        .select(_select)
        .eq('is_active', true)
        .not('stream_url', 'is', null)
        .eq('kind', 'service')
        .order('created_at', ascending: false)
        .limit(_serviceFetch);
    return _parse(rows);
  }

  /// Non-fatal: if it fails the page just hides the row.
  Future<List<ShowroomStoreRef>> _fetchFollowedStores() async {
    try {
      final userId = await _currentUserId();
      if (userId == null) return const [];
      final rows = await _db
          .from('follows')
          .select('store:stores!store_id ( id, name, logo_url )')
          .eq('follower_id', userId)
          .not('store_id', 'is', null)
          .order('created_at', ascending: false)
          .limit(_followedLimit);
      return (rows as List)
          .cast<Map<String, dynamic>>()
          .map((r) => ShowroomStoreRef.fromMap(r['store']))
          .whereType<ShowroomStoreRef>()
          .toList();
    } catch (e, st) {
      debugPrint('ShowroomService._fetchFollowedStores failed: $e\n$st');
      return const [];
    }
  }

  List<ShowroomVideo> _parse(Object? rows) => (rows as List)
      .cast<Map<String, dynamic>>()
      .map(ShowroomVideo.fromMap)
      .toList();

  Future<Map<String, String>> _loadCityNames() async {
    final cached = _cityNames;
    if (cached != null) return cached;
    try {
      final rows = await _db.from('cities').select('code, name');
      final map = <String, String>{
        for (final r in (rows as List).cast<Map<String, dynamic>>())
          if (r['code'] is String && r['name'] is String)
            r['code'] as String: r['name'] as String,
      };
      _cityNames = map;
      return map;
    } catch (e, st) {
      // Cosmetic: the raw city code is shown instead.
      debugPrint('ShowroomService._loadCityNames failed: $e\n$st');
      return const {};
    }
  }

  // ── Likes ─────────────────────────────────────────────────────

  Future<void> setLiked(String videoId, bool liked) async {
    final userId = await _currentUserId();
    if (userId == null) {
      throw const ShowroomException(
          'Sign in from the Profile tab to like videos.');
    }
    try {
      if (liked) {
        await _db
            .from('video_likes')
            .insert({'video_id': videoId, 'user_id': userId});
      } else {
        await _db
            .from('video_likes')
            .delete()
            .eq('video_id', videoId)
            .eq('user_id', userId);
      }
    } on PostgrestException catch (e, st) {
      // 23505 = already liked; the end state the user wants is already true.
      if (liked && e.code == '23505') return;
      debugPrint('ShowroomService.setLiked failed: ${e.message}\n$st');
      throw const ShowroomException('Could not update your like. Try again.');
    } catch (e, st) {
      debugPrint('ShowroomService.setLiked failed: $e\n$st');
      throw const ShowroomException('Could not update your like. Try again.');
    }
  }

  Future<Set<String>> _likedIds(List<String> videoIds) async {
    if (videoIds.isEmpty) return {};
    try {
      final userId = await _currentUserId();
      if (userId == null) return {};
      final rows = await _db
          .from('video_likes')
          .select('video_id')
          .eq('user_id', userId)
          .inFilter('video_id', videoIds);
      return (rows as List).map((r) => r['video_id'] as String).toSet();
    } catch (e, st) {
      // Non-fatal: hearts just start un-filled.
      debugPrint('ShowroomService._likedIds failed: $e\n$st');
      return {};
    }
  }

  // ── Follow (existing store RPCs) ──────────────────────────────

  /// null when signed out, so callers don't cache a misleading `false`.
  Future<bool?> isFollowingStore(String storeId) async {
    if (!isSignedIn) return null;
    try {
      return await StorePageService.instance.isFollowing(storeId);
    } on StorePageException catch (e) {
      debugPrint('ShowroomService.isFollowingStore failed: ${e.message}');
      throw ShowroomException(e.message);
    }
  }

  Future<void> toggleFollowStore(String storeId) async {
    try {
      await StoreService.instance.toggleFollow(storeId);
    } on StoreException catch (e) {
      debugPrint('ShowroomService.toggleFollowStore failed: ${e.message}');
      throw ShowroomException(e.message);
    }
  }

  // ── Identity ──────────────────────────────────────────────────

  Future<String?> _currentUserId() async {
    final authId = _db.auth.currentUser?.id;
    if (authId == null) {
      _cachedAuthId = null;
      _cachedUserId = null;
      return null;
    }
    if (_cachedAuthId == authId && _cachedUserId != null) {
      return _cachedUserId;
    }
    final row = await _db
        .from('users')
        .select('id')
        .eq('auth_id', authId)
        .maybeSingle();
    _cachedAuthId = authId;
    _cachedUserId = row?['id'] as String?;
    return _cachedUserId;
  }
}
