// lib/services/menu_service.dart
//
// Data access for Food & Beverages service centres: the menu
// (public.menu_items), the dine-in / takeaway / delivery options
// (stores.service_details), menu photos (storage bucket `menu-images`) and
// the number customers send their order to.
//
// Owner-only writes are enforced by RLS. RLS blocks silently (0 rows, no
// error), so every write checks that a row actually came back.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/menu_item.dart';
import '../utils/mime_type_helper.dart';
import 'store_service.dart';

class MenuException implements Exception {
  const MenuException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MenuService {
  MenuService._();
  static final MenuService instance = MenuService._();

  static const String _bucket = 'menu-images';
  static const String _columns =
      'id, store_id, name, description, price, section, image_url, '
      'image_urls, is_available, ingredients, spice_levels, '
      'discount_percent, discount_ends_at, avg_rating, review_count';

  /// A menu is read in one request; this cap only guards against a runaway
  /// row count.
  static const int _maxItems = 300;

  final SupabaseClient _db = Supabase.instance.client;

  // ── Menu ──────────────────────────────────────────────────────

  Future<List<MenuItem>> fetchMenu(String storeId) async {
    try {
      final rows = await _db
          .from('menu_items')
          .select(_columns)
          .eq('store_id', storeId)
          .order('created_at')
          .limit(_maxItems);
      return [
        for (final row in rows) MenuItem.fromMap(Map<String, dynamic>.from(row)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.fetchMenu failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  /// Cheap "does this centre have a menu yet?" check: one row, one column.
  Future<bool> hasMenu(String storeId) async {
    try {
      final rows = await _db
          .from('menu_items')
          .select('id')
          .eq('store_id', storeId)
          .limit(1);
      return rows.isNotEmpty;
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.hasMenu failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  /// Creates the item, or updates it when [id] is given.
  Future<MenuItem> saveItem({
    String? id,
    required String storeId,
    required String name,
    required String description,
    required num price,
    required String section,
    required bool isAvailable,
    required List<String> imageUrls,
    List<String> ingredients = const [],
    List<SpiceLevel> spiceLevels = const [],
  }) async {
    final values = <String, dynamic>{
      'name': name.trim(),
      'description': description.trim(),
      'price': price,
      'section': section.trim(),
      'is_available': isAvailable,
      // image_url mirrors the first photo so older readers keep working.
      'image_url': imageUrls.isEmpty ? null : imageUrls.first,
      'image_urls': imageUrls,
      'ingredients': ingredients,
      'spice_levels': [for (final level in spiceLevels) level.key],
    };

    try {
      final List<dynamic> rows;
      if (id == null) {
        rows = await _db
            .from('menu_items')
            .insert({'store_id': storeId, ...values})
            .select(_columns);
      } else {
        rows = await _db
            .from('menu_items')
            .update(values)
            .eq('id', id)
            .select(_columns);
      }
      if (rows.isEmpty) {
        throw const MenuException(
          'The item was not saved (no permission or item not found).',
        );
      }
      return MenuItem.fromMap(Map<String, dynamic>.from(rows.first as Map));
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.saveItem failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  Future<void> setAvailable(String itemId, bool available) async {
    try {
      final rows = await _db
          .from('menu_items')
          .update({'is_available': available})
          .eq('id', itemId)
          .select('id');
      if (rows.isEmpty) {
        throw const MenuException('Could not update this item.');
      }
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.setAvailable failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  /// Starts a deal on a dish, or ends it when [percent] is null. [endsAt]
  /// null = runs until the owner ends it. A deal with an end time is a flash
  /// sale. The database re-checks the limits (sql/fnb_deals.sql).
  Future<void> setDeal(
    String itemId, {
    required int? percent,
    DateTime? endsAt,
  }) async {
    try {
      final rows = await _db
          .from('menu_items')
          .update({
            'discount_percent': percent,
            // An end time without a percentage is rejected by the database.
            'discount_ends_at':
                percent == null ? null : endsAt?.toUtc().toIso8601String(),
          })
          .eq('id', itemId)
          .select('id');
      if (rows.isEmpty) {
        throw const MenuException('Could not update this deal.');
      }
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.setDeal failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  /// Deletes the item and, best effort, its photos.
  Future<void> deleteItem(MenuItem item) async {
    try {
      final rows = await _db
          .from('menu_items')
          .delete()
          .eq('id', item.id)
          .select('id');
      if (rows.isEmpty) {
        throw const MenuException('Could not delete this item.');
      }
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.deleteItem failed: $e\n$st');
      throw MenuException(_translate(e));
    }
    await removeImages(item.imageUrls);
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
      debugPrint('MenuService.uploadImage failed: $e\n$st');
      throw MenuException('Photo upload failed: ${e.message}');
    }
  }

  /// Non-throwing: an orphaned file is better than failing the caller.
  Future<void> removeImage(String publicUrl) async {
    final ok = await StoreService.instance.deleteImage(
      bucket: _bucket,
      publicUrl: publicUrl,
    );
    if (!ok) debugPrint('MenuService.removeImage: could not remove $publicUrl');
  }

  Future<void> removeImages(Iterable<String> publicUrls) async {
    for (final url in publicUrls) {
      await removeImage(url);
    }
  }

  // ── Ordering ──────────────────────────────────────────────────

  /// The number orders are sent to, or null when the owner has not switched
  /// WhatsApp on or has not saved a number.
  Future<String?> fetchWhatsappNumber(String storeId) async {
    try {
      final row = await _db
          .from('stores')
          .select('whatsapp, whatsapp_enabled')
          .eq('id', storeId)
          .maybeSingle();
      if (row == null) return null;
      final enabled = row['whatsapp_enabled'] as bool? ?? false;
      final number = (row['whatsapp'] as String?)?.trim() ?? '';
      return enabled && number.isNotEmpty ? number : null;
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.fetchWhatsappNumber failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  // ── Options ───────────────────────────────────────────────────

  Future<FnbOptions> fetchOptions(String storeId) async {
    try {
      final row = await _db
          .from('stores')
          .select('service_details')
          .eq('id', storeId)
          .maybeSingle();
      return FnbOptions.fromDetails(row?['service_details']);
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.fetchOptions failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  /// Writes the "fnb" key and leaves any other kind's details untouched.
  Future<void> saveOptions(String storeId, FnbOptions options) async {
    try {
      final row = await _db
          .from('stores')
          .select('service_details')
          .eq('id', storeId)
          .maybeSingle();
      final current = row?['service_details'];
      final merged = <String, dynamic>{
        if (current is Map) ...Map<String, dynamic>.from(current),
        'fnb': options.toJson(),
      };
      final rows = await _db
          .from('stores')
          .update({'service_details': merged})
          .eq('id', storeId)
          .select('id');
      if (rows.isEmpty) {
        throw const MenuException(
          'Options were not saved (no permission or centre not found).',
        );
      }
    } on PostgrestException catch (e, st) {
      debugPrint('MenuService.saveOptions failed: $e\n$st');
      throw MenuException(_translate(e));
    }
  }

  String _translate(PostgrestException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('permission denied') || e.code == '403') {
      return "You don't have permission to do that.";
    }
    if (msg.contains('check constraint')) {
      return 'One of the values is too long or not allowed.';
    }
    return e.message;
  }
}

/// The public menu of one centre. Auto-disposed so a closed page does not
/// keep the list in memory; invalidate it after the owner edits.
final fnbMenuProvider =
    FutureProvider.autoDispose.family<List<MenuItem>, String>((ref, storeId) {
  return MenuService.instance.fetchMenu(storeId);
});

/// Whether a centre has any menu items. Drives the "Menu" entry on its page,
/// so the page itself never downloads the menu.
final fnbHasMenuProvider =
    FutureProvider.autoDispose.family<bool, String>((ref, storeId) {
  return MenuService.instance.hasMenu(storeId);
});

final fnbOptionsProvider =
    FutureProvider.autoDispose.family<FnbOptions, String>((ref, storeId) {
  return MenuService.instance.fetchOptions(storeId);
});

/// Where a customer's order goes. Null = no WhatsApp ordering for this centre.
final fnbWhatsappProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, storeId) {
  return MenuService.instance.fetchWhatsappNumber(storeId);
});