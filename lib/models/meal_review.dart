// lib/models/meal_review.dart
//
// Maps the rows of get_meal_reviews() and my_meal_review_state()
// (sql/fnb_meal_reviews.sql): what people said about one meal.

class MealReview {
  const MealReview({
    required this.id,
    required this.rating,
    required this.body,
    required this.createdAt,
    required this.editedAt,
    required this.reviewerName,
    required this.reviewerAvatar,
    required this.isMine,
  });

  final String id;
  final int rating;
  final String body;
  final DateTime? createdAt;
  final DateTime? editedAt;
  final String reviewerName;
  final String? reviewerAvatar;
  final bool isMine;

  factory MealReview.fromMap(Map<String, dynamic> m) {
    DateTime? date(String key) {
      final raw = m[key] as String?;
      return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    }

    return MealReview(
      id: m['id'] as String,
      rating: (m['rating'] as num?)?.toInt() ?? 0,
      body: (m['body'] as String?)?.trim() ?? '',
      createdAt: date('created_at'),
      editedAt: date('edited_at'),
      reviewerName: m['reviewer_name'] as String? ?? 'Pixel Mall user',
      reviewerAvatar: m['reviewer_avatar'] as String?,
      isMine: m['is_mine'] as bool? ?? false,
    );
  }
}

/// Whether the signed-in person may review a meal, and their review if they
/// already wrote one.
class MealReviewState {
  const MealReviewState({
    required this.canReview,
    required this.isOwner,
    this.myRating,
    this.myBody,
  });

  /// Has a completed order with this meal in it, and is not the owner.
  final bool canReview;
  final bool isOwner;

  /// Set when they already reviewed it (the button then reads "Edit").
  final int? myRating;
  final String? myBody;

  bool get hasReviewed => myRating != null;

  static const none = MealReviewState(canReview: false, isOwner: false);

  factory MealReviewState.fromMap(Map<String, dynamic> m) {
    return MealReviewState(
      canReview: m['can_review'] as bool? ?? false,
      isOwner: m['is_owner'] as bool? ?? false,
      myRating: (m['my_rating'] as num?)?.toInt(),
      myBody: m['my_body'] as String?,
    );
  }
}
