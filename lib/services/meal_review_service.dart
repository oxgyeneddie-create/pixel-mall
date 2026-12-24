// lib/services/meal_review_service.dart
//
// Per-meal reviews (sql/fnb_meal_reviews.sql).
//
//   read:   fetchState()   one call: may I review, and what did I write
//           fetchReviews() a page of reviews, newest first
//   write:  submit() / delete()  through RPCs, which check that the person
//           has a completed order with the meal in it
//
// The dish rating shown on the menu lives on menu_items (avg_rating,
// review_count), so lists never call this service.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/meal_review.dart';

class MealReviewException implements Exception {
  const MealReviewException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MealReviewService {
  MealReviewService._();
  static final MealReviewService instance = MealReviewService._();

  SupabaseClient get _db => Supabase.instance.client;

  Future<MealReviewState> fetchState(String itemId) async {
    // Signed-out visitors can read reviews but never write one.
    if (_db.auth.currentUser == null) return MealReviewState.none;
    try {
      final rows = await _db
          .rpc('my_meal_review_state', params: {'p_item_id': itemId}) as List;
      if (rows.isEmpty) return MealReviewState.none;
      return MealReviewState.fromMap(
        Map<String, dynamic>.from(rows.first as Map),
      );
    } on PostgrestException catch (e, st) {
      debugPrint('MealReviewService.fetchState failed: $e\n$st');
      throw MealReviewException(_translate(e));
    }
  }

  Future<List<MealReview>> fetchReviews({
    required String itemId,
    required int limit,
    required int offset,
  }) async {
    try {
      final rows = await _db.rpc('get_meal_reviews', params: {
        'p_item_id': itemId,
        'p_limit': limit,
        'p_offset': offset,
      }) as List;
      return [
        for (final row in rows)
          MealReview.fromMap(Map<String, dynamic>.from(row as Map)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('MealReviewService.fetchReviews failed: $e\n$st');
      throw MealReviewException(_translate(e));
    }
  }

  /// Fresh average and count for one meal, read after a review is written so
  /// the page does not wait for the menu to reload.
  Future<({double average, int count})> fetchSummary(String itemId) async {
    try {
      final row = await _db
          .from('menu_items')
          .select('avg_rating, review_count')
          .eq('id', itemId)
          .maybeSingle();
      return (
        average: (row?['avg_rating'] as num?)?.toDouble() ?? 0,
        count: (row?['review_count'] as num?)?.toInt() ?? 0,
      );
    } on PostgrestException catch (e, st) {
      debugPrint('MealReviewService.fetchSummary failed: $e\n$st');
      throw MealReviewException(_translate(e));
    }
  }

  Future<void> submit({
    required String itemId,
    required int rating,
    required String body,
  }) async {
    try {
      await _db.rpc('submit_meal_review', params: {
        'p_item_id': itemId,
        'p_rating': rating,
        'p_body': body.trim(),
      });
    } on PostgrestException catch (e, st) {
      debugPrint('MealReviewService.submit failed: $e\n$st');
      throw MealReviewException(_translate(e));
    }
  }

  Future<void> delete(String itemId) async {
    try {
      await _db.rpc('delete_meal_review', params: {'p_item_id': itemId});
    } on PostgrestException catch (e, st) {
      debugPrint('MealReviewService.delete failed: $e\n$st');
      throw MealReviewException(_translate(e));
    }
  }

  /// The RPCs raise plain sentences ("Only people who have received this
  /// meal can review it."), which are safe to show as they are.
  String _translate(PostgrestException e) {
    if (e.code == 'P0001') return e.message;
    if (e.message.toLowerCase().contains('permission denied') ||
        e.code == '42501') {
      return "You don't have permission to do that.";
    }
    return 'Something went wrong. Please try again.';
  }
}
