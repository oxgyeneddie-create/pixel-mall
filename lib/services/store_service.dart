// lib/services/store_service.dart
//
// All store-related database operations for Pixel Mall.
// Matches the exact API contract used by create_store_screen.dart.

import 'package:flutter/foundation.dart' show debugPrint;
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/store_model.dart';
import '../utils/mime_type_helper.dart';

class StoreService {
  StoreService._();
  static final StoreService instance = StoreService._();

  final _db = Supabase.instance.client;

  // ─────────────────────────────────────────────────────────────
  // DROPDOWNS
  // ─────────────────────────────────────────────────────────────

  /// Returns all active cities: [{code, name}, ...]
  Future<List<Map<String, dynamic>>> fetchActiveCities() async {
    try {
      final rows = await _db
          .from('cities')
          .select('code, name')
          .eq('is_active', true)
          .order('name');
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  /// Returns all categories: [{id, name}, ...]
  Future<List<Map<String, dynamic>>> fetchCategories() async {
    try {
      final rows =
          await _db.from('categories').select('id, name').order('name');
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  /// Service categories: the talent categories, in admin order. Used by
  /// the "Open a service centre" picker. Product categories share the
  /// table and must never appear there.
  Future<List<Map<String, dynamic>>> fetchServiceCategories() async {
    try {
      final rows = await _db
          .from('categories')
          .select('id, name, slug, sort_order')
          .eq('type', 'talent')
          .order('sort_order', ascending: true);
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  // ─────────────────────────────────────────────────────────────
  // CREATE
  // ─────────────────────────────────────────────────────────────

  /// Opens a new store for the authenticated user.
  ///
  /// Accepts raw [File] objects for cover and logo — uploads them
  /// internally after the store row is created. Image failures are
  /// non-fatal and never block store creation.
  ///
  /// Returns the full [StoreModel] on success.
  /// Throws [StoreException] on failure.
  Future<StoreModel> createStore({
    required String name,
    required String description,
    required String categoryId,
    required String cityCode,
    required String whatsappNumber, // param name matches screen
    File? coverImageFile, // param name matches screen
    File? logoFile, // param name matches screen
    String? location,
    double? lat,
    double? lng,
    String storeType = 'product', // 'product' | 'service'
    String providerType = 'organization', // service centres only
  }) async {
    final user = _db.auth.currentUser;
    if (user == null) throw const StoreException('Not authenticated.');

    try {
      // Step 1 — Create the store row via RPC
      final rpcResult = await _db.rpc(
        storeType == 'service'
            ? 'create_service_centre_with_id'
            : 'create_store_with_id',
        params: {
          'p_owner_id': user.id,
          'p_name': name.trim(),
          'p_description': description.trim(),
          'p_category_id': categoryId,
          'p_city_code': cityCode.toUpperCase(),
          'p_whatsapp': whatsappNumber.trim(),
          'p_location': location,
          'p_lat': lat,
          'p_lng': lng,
          if (storeType == 'service') 'p_provider_type': providerType,
        },
      ) as Map<String, dynamic>;

      final storeId = rpcResult['store_id'] as String;

      // Step 2 — Upload images (non-fatal: failures never roll back the store)
      String? coverUrl;
      String? logoUrl;

      if (coverImageFile != null) {
        try {
          coverUrl = await uploadImage(
            storeId: storeId,
            bucket: 'store-covers',
            file: coverImageFile,
          );
        } catch (_) {
          // Image upload failed — store is still created successfully
        }
      }

      if (logoFile != null) {
        try {
          logoUrl = await uploadImage(
            storeId: storeId,
            bucket: 'store-logos',
            file: logoFile,
          );
        } catch (_) {
          // Image upload failed — store is still created successfully
        }
      }

      // Step 3 — Patch image URLs onto the store row if we got any
      if (coverUrl != null || logoUrl != null) {
        await _patchImages(
          storeId: storeId,
          coverUrl: coverUrl,
          logoUrl: logoUrl,
        );
      }

      // Step 4 — Fetch and return the full StoreModel
      return await fetchStoreById(storeId);
    } on StoreException {
      rethrow;
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    } catch (e) {
      throw StoreException('Unexpected error: $e');
    }
  }

  Future<void> _patchImages({
    required String storeId,
    String? coverUrl,
    String? logoUrl,
  }) async {
    final patch = <String, dynamic>{};
    if (coverUrl != null) patch['cover_url'] = coverUrl;
    if (logoUrl != null) patch['logo_url'] = logoUrl;
    if (patch.isEmpty) return;
    await _db.from('stores').update(patch).eq('id', storeId);
  }

  // ─────────────────────────────────────────────────────────────
  // READ
  // ─────────────────────────────────────────────────────────────

  /// Returns the active store owned by the current user, or null if none.
  Future<StoreModel?> fetchMyStore() async {
    final user = _db.auth.currentUser;
    if (user == null) return null;

    try {
      final row = await _db
          .from('stores')
          .select(
            'id, owner_id, name, description, cover_url, logo_url, '
            'category_id, city_code, store_number, store_slug, '
            'whatsapp, location, lat, lng, follower_count, total_sales, '
            'rating, review_count, is_active, created_at, '
            'categories!category_id(name)',
          )
          .eq('owner_id', user.id)
          .eq('store_type', 'product')
          .eq('is_active', true)
          .maybeSingle();

      if (row == null) return null;
      return StoreModel.fromMap(row);
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  /// Returns every service centre owned by [ownerId], oldest first.
  ///
  /// A person can hold one individual and one organization centre per kind,
  /// so this is a list. [ownerId] must be public.users.id, which is what
  /// stores.owner_id holds (the create RPC translates the auth uid into it).
  /// The auth uid matches no store, so never pass it here.
  Future<List<StoreModel>> fetchMyServiceCentres({
    required String ownerId,
  }) async {
    try {
      final rows = await _db
          .from('stores')
          .select(
            'id, owner_id, name, description, cover_url, logo_url, '
            'category_id, city_code, store_number, store_slug, '
            'whatsapp, location, lat, lng, follower_count, total_sales, '
            'rating, review_count, is_active, created_at, store_type, '
            'provider_type, categories!category_id(name)',
          )
          .eq('owner_id', ownerId)
          .eq('store_type', 'service')
          .isFilter('deleted_at', null)
          .order('created_at');

      return (rows as List)
          .map((r) => StoreModel.fromMap(r as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  /// Returns a store by its UUID.
  Future<StoreModel> fetchStoreById(String storeId) async {
    try {
      final row = await _db
          .from('stores')
          .select(
            'id, owner_id, name, description, cover_url, logo_url, '
            'category_id, city_code, store_number, store_slug, '
            'whatsapp, location, lat, lng, follower_count, total_sales, '
            'rating, review_count, is_active, created_at, store_type, '
            'provider_type, categories!category_id(name)',
          )
          .eq('id', storeId)
          .single();

      return StoreModel.fromMap(row);
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  // ─────────────────────────────────────────────────────────────
  // UPDATE
  // ─────────────────────────────────────────────────────────────

  /// Updates editable store fields. Only non-null values are patched.
  Future<StoreModel> updateStore({
    required String storeId,
    String? name,
    String? description,
    String? whatsapp,
    String? location,
    double? lat,
    double? lng,
    String? coverUrl,
    String? logoUrl,
    bool? isActive,
  }) async {
    final patch = <String, dynamic>{};
    if (name != null) patch['name'] = name.trim();
    if (description != null) patch['description'] = description.trim();
    if (whatsapp != null) patch['whatsapp'] = whatsapp.trim();
    // An empty address clears the column.
    if (location != null) {
      patch['location'] = location.trim().isEmpty ? null : location.trim();
    }
    // The pin only moves as a pair.
    if (lat != null && lng != null) {
      patch['lat'] = lat;
      patch['lng'] = lng;
    }
    if (coverUrl != null) patch['cover_url'] = coverUrl;
    if (logoUrl != null) patch['logo_url'] = logoUrl;
    if (isActive != null) patch['is_active'] = isActive;

    if (patch.isEmpty) return fetchStoreById(storeId);

    try {
      await _db.from('stores').update(patch).eq('id', storeId);
      return fetchStoreById(storeId);
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  // ─────────────────────────────────────────────────────────────
  // STORAGE
  // ─────────────────────────────────────────────────────────────

  /// Uploads an image file and returns its public URL.
  /// [bucket] should be 'store-covers' or 'store-logos'.
  Future<String> uploadImage({
    required String storeId,
    required String bucket,
    required File file,
  }) async {
    final ext = file.path.split('.').last.toLowerCase();
    final path = '$storeId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    try {
      await _db.storage.from(bucket).upload(
            path,
            file,
            fileOptions: FileOptions(
              upsert: true,
              contentType: mimeTypeForPath(file.path),
            ),
          );
      return _db.storage.from(bucket).getPublicUrl(path);
    } on StorageException catch (e) {
      throw StoreException('Image upload failed: ${e.message}');
    }
  }

  /// Deletes a previously-uploaded image from storage given its public URL.
  ///
  /// Used to clean up the old cover/logo file when it's replaced, so
  /// storage doesn't silently accumulate orphaned files over time.
  ///
  /// Intentionally non-throwing: cleanup failures are logged and
  /// swallowed rather than surfaced, since a failed delete here should
  /// never undo or block an otherwise-successful image replacement.
  /// Returns true if deletion succeeded, false otherwise.
  Future<bool> deleteImage({
    required String bucket,
    required String publicUrl,
  }) async {
    try {
      // Supabase public URLs look like:
      //   https://<project>.supabase.co/storage/v1/object/public/<bucket>/<path>
      // The storage path is everything after '/public/<bucket>/'.
      final marker = '/public/$bucket/';
      final idx = publicUrl.indexOf(marker);
      if (idx == -1) return false;

      final path = publicUrl.substring(idx + marker.length);
      if (path.isEmpty) return false;

      final removed = await _db.storage.from(bucket).remove([path]);
      // A missing storage policy does not throw: it just removes nothing.
      if (removed.isEmpty) {
        debugPrint('deleteImage: nothing removed from $bucket/$path');
      }
      return removed.isNotEmpty;
    } catch (e, st) {
      debugPrint('deleteImage failed for $bucket: $e\n$st');
      // Non-fatal: an orphaned file is preferable to crashing the
      // calling flow over a cleanup step.
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // FOLLOW
  // ─────────────────────────────────────────────────────────────

  Future<void> toggleFollow(String storeId) async {
    try {
      await _db.rpc(
        'toggle_store_follow',
        params: {'p_store_id': storeId},
      );
    } on PostgrestException catch (e) {
      throw StoreException(_translatePostgrestError(e));
    }
  }

  // ─────────────────────────────────────────────────────────────
  // ERROR TRANSLATION
  // ─────────────────────────────────────────────────────────────

  String _translatePostgrestError(PostgrestException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('stores_one_centre_per_owner_kind')) {
      return 'You already have a centre of this kind with this account type.';
    }
    if (msg.contains('organization_only')) {
      return 'This kind of service can only be opened as an organization.';
    }
    if (msg.contains('duplicate') || msg.contains('unique')) {
      return 'A store with this name or details already exists.';
    }
    if (msg.contains('not authenticated') || e.code == '401') {
      return 'Please sign in to continue.';
    }
    if (msg.contains('permission denied') || e.code == '403') {
      return 'You don\'t have permission to do that.';
    }
    if (msg.contains('gen_random_bytes')) {
      return 'Database configuration error. Contact support.';
    }
    return e.message;
  }
}

// ─────────────────────────────────────────────────────────────
// EXCEPTION
// ─────────────────────────────────────────────────────────────

class StoreException implements Exception {
  const StoreException(this.message);
  final String message;

  @override
  String toString() => message;
}