// lib/services/store_page_service.dart
//
// Data access for the buyer-facing store page (store_public_page.dart).
// Kept separate from store_service.dart, which owns store create/update.
//
// Depends on these Supabase objects:
//   stores.social_links, stores.whatsapp_enabled        (004)
//   get_store_review_summary(), get_store_reviews()     (004)
//   is_following_store()                                (005)
//   submit_store_review()                               (006)
//   toggle_review_like(), review edit/delete policies   (003)

import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────
//  MODELS
// ─────────────────────────────────────────

class StorePageException implements Exception {
  const StorePageException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Store fields the page needs that StoreModel does not carry.
class StorePageExtras {
  const StorePageExtras({
    required this.socialLinks,
    required this.whatsappEnabled,
  });

  /// platform key -> https URL. Keys: youtube, tiktok, instagram, facebook,
  /// x, website.
  final Map<String, String> socialLinks;
  final bool whatsappEnabled;

  static const empty = StorePageExtras(socialLinks: {}, whatsappEnabled: false);

  factory StorePageExtras.fromMap(Map<String, dynamic> map) {
    final links = <String, String>{};
    final raw = map['social_links'];
    if (raw is Map) {
      raw.forEach((key, value) {
        if (key is String && value is String && value.isNotEmpty) {
          links[key] = value;
        }
      });
    }
    return StorePageExtras(
      socialLinks: links,
      whatsappEnabled: map['whatsapp_enabled'] as bool? ?? false,
    );
  }
}

class ReviewSummary {
  const ReviewSummary({
    required this.average,
    required this.count,
    required this.stars,
    required this.isOwnStore,
    this.myReviewId,
  });

  final double average;
  final int count;

  /// Index 0 = number of 1-star reviews ... index 4 = number of 5-star.
  final List<int> stars;
  final bool isOwnStore;

  /// Id of the signed-in person's own review of this store, if any.
  final String? myReviewId;

  static const empty = ReviewSummary(
    average: 0,
    count: 0,
    stars: [0, 0, 0, 0, 0],
    isOwnStore: false,
  );

  factory ReviewSummary.fromMap(Map<String, dynamic> m) {
    int n(String key) => (m[key] as num?)?.toInt() ?? 0;
    return ReviewSummary(
      average: (m['avg_rating'] as num?)?.toDouble() ?? 0,
      count: n('review_count'),
      stars: [n('star1'), n('star2'), n('star3'), n('star4'), n('star5')],
      isOwnStore: m['is_own_store'] as bool? ?? false,
      myReviewId: m['my_review_id'] as String?,
    );
  }
}

class StoreReview {
  const StoreReview({
    required this.id,
    required this.rating,
    required this.body,
    required this.createdAt,
    required this.editedAt,
    required this.likeCount,
    required this.reviewerName,
    required this.reviewerAvatar,
    required this.likedByMe,
    required this.isMine,
  });

  final String id;
  final int rating;
  final String body;
  final DateTime? createdAt;
  final DateTime? editedAt;
  final int likeCount;
  final String reviewerName;
  final String? reviewerAvatar;
  final bool likedByMe;
  final bool isMine;

  StoreReview copyWith({int? likeCount, bool? likedByMe}) => StoreReview(
        id: id,
        rating: rating,
        body: body,
        createdAt: createdAt,
        editedAt: editedAt,
        likeCount: likeCount ?? this.likeCount,
        reviewerName: reviewerName,
        reviewerAvatar: reviewerAvatar,
        likedByMe: likedByMe ?? this.likedByMe,
        isMine: isMine,
      );

  factory StoreReview.fromMap(Map<String, dynamic> m) {
    DateTime? date(String key) {
      final raw = m[key] as String?;
      return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    }

    return StoreReview(
      id: m['id'] as String,
      rating: (m['rating'] as num?)?.toInt() ?? 0,
      body: m['body'] as String? ?? '',
      createdAt: date('created_at'),
      editedAt: date('edited_at'),
      likeCount: (m['like_count'] as num?)?.toInt() ?? 0,
      reviewerName: m['reviewer_name'] as String? ?? 'Pixel Mall user',
      reviewerAvatar: m['reviewer_avatar'] as String?,
      likedByMe: m['liked_by_me'] as bool? ?? false,
      isMine: m['is_mine'] as bool? ?? false,
    );
  }
}

// ─────────────────────────────────────────
//  SERVICE
// ─────────────────────────────────────────

class StorePageService {
  StorePageService._();
  static final StorePageService instance = StorePageService._();

  final _db = Supabase.instance.client;

  // ── Store extras ──────────────────────────────────────────────

  Future<StorePageExtras> fetchExtras(String storeId) async {
    try {
      final row = await _db
          .from('stores')
          .select('social_links, whatsapp_enabled')
          .eq('id', storeId)
          .single();
      return StorePageExtras.fromMap(row);
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  /// City display name for a city code (e.g. KLA -> Kampala).
  Future<String?> fetchCityName(String cityCode) async {
    try {
      final row = await _db
          .from('cities')
          .select('name')
          .eq('code', cityCode)
          .maybeSingle();
      return row?['name'] as String?;
    } on PostgrestException {
      return null; // cosmetic; the page falls back to the code
    }
  }

  // ── Products ──────────────────────────────────────────────────

  /// Active products only, newest first, card fields only.
  Future<List<Map<String, dynamic>>> fetchProducts({
    required String storeId,
    required int offset,
    required int limit,
  }) async {
    try {
      final rows = await _db
          .from('products')
          .select('id, title, price, images')
          .eq('store_id', storeId)
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  /// Number of active products. Fetches ids only; a store is capped at a few
  /// dozen listings, so this stays tiny.
  Future<int> fetchProductCount(String storeId) async {
    try {
      final rows = await _db
          .from('products')
          .select('id')
          .eq('store_id', storeId)
          .eq('is_active', true)
          .limit(1000);
      return (rows as List).length;
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  // ── Follow ────────────────────────────────────────────────────

  Future<bool> isFollowing(String storeId) async {
    if (_db.auth.currentUser == null) return false;
    try {
      final res = await _db.rpc(
        'is_following_store',
        params: {'p_store_id': storeId},
      );
      return res == true;
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  // ── Reviews ───────────────────────────────────────────────────

  Future<ReviewSummary> fetchReviewSummary(String storeId) async {
    try {
      final res = await _db.rpc(
        'get_store_review_summary',
        params: {'p_store_id': storeId},
      );
      final rows = res as List;
      if (rows.isEmpty) return ReviewSummary.empty;
      return ReviewSummary.fromMap(
          Map<String, dynamic>.from(rows.first as Map));
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  /// [sort] is 'recent' or 'helpful'.
  Future<List<StoreReview>> fetchReviews({
    required String storeId,
    required int limit,
    required int offset,
    String sort = 'recent',
  }) async {
    try {
      final res = await _db.rpc('get_store_reviews', params: {
        'p_store_id': storeId,
        'p_limit': limit,
        'p_offset': offset,
        'p_sort': sort,
      });
      return (res as List)
          .map((row) =>
              StoreReview.fromMap(Map<String, dynamic>.from(row as Map)))
          .toList();
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  /// Current rating and text of one review (used to prefill the editor).
  Future<({int rating, String body})> fetchReview(String reviewId) async {
    try {
      final row = await _db
          .from('reviews')
          .select('rating, body')
          .eq('id', reviewId)
          .single();
      return (
        rating: (row['rating'] as num?)?.toInt() ?? 0,
        body: row['body'] as String? ?? '',
      );
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  Future<void> submitReview({
    required String storeId,
    required int rating,
    required String body,
  }) async {
    try {
      await _db.rpc('submit_store_review', params: {
        'p_store_id': storeId,
        'p_rating': rating,
        'p_body': body.trim(),
      });
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  Future<void> updateReview({
    required String reviewId,
    required int rating,
    required String body,
  }) async {
    final text = body.trim();
    try {
      await _db.from('reviews').update({
        'rating': rating,
        'body': text.isEmpty ? null : text,
      }).eq('id', reviewId);
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  Future<void> deleteReview(String reviewId) async {
    try {
      await _db.from('reviews').delete().eq('id', reviewId);
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  /// Returns true if the review is now liked, false if the like was removed.
  Future<bool> toggleReviewLike(String reviewId) async {
    try {
      final res = await _db.rpc(
        'toggle_review_like',
        params: {'p_review_id': reviewId},
      );
      return res == true;
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  // ── Seller settings ───────────────────────────────────────────

  /// Saves the WhatsApp switch and the social links for a store the caller
  /// owns. The database validates link keys, https and length (004).
  Future<void> saveStorePageSettings({
    required String storeId,
    required bool whatsappEnabled,
    required Map<String, String> socialLinks,
  }) async {
    try {
      final updated = await _db
          .from('stores')
          .update({
            'whatsapp_enabled': whatsappEnabled,
            'social_links': socialLinks,
          })
          .eq('id', storeId)
          .select('id');
      // Row-level security turns "not your store" into zero rows, not an error.
      if ((updated as List).isEmpty) {
        throw const StorePageException('Could not save. Is this your store?');
      }
    } on PostgrestException catch (e) {
      throw StorePageException(_translate(e));
    }
  }

  // ── Errors ────────────────────────────────────────────────────

  String _translate(PostgrestException e) {
    if (e.code == '23505') return 'You have already reviewed this store.';
    if (e.code == '28000') return 'Please sign in to continue.';
    // 42501 comes from the guard triggers and carries a readable message
    // ("You cannot review your own store or products.").
    return e.message;
  }
}
