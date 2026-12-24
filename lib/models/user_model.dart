class UserModel {
  final String id;
  final String fullName;
  final String username;
  final String? avatarUrl;
  final String? bio;
  final String city;
  final String country;
  final DateTime joinedAt;
  final int reviewsCount;
  final int applicationsCount;
  final int unreadMessages;
  final int wishlistCount;
  final int orderCount;
  final bool hasCv;
  final DateTime? cvUpdatedAt;
  final bool hasStore;
  final String? gender; // 'male' | 'female' | 'other' | null

  const UserModel({
    required this.id,
    required this.fullName,
    required this.username,
    this.avatarUrl,
    this.bio,
    required this.city,
    required this.country,
    required this.joinedAt,
    required this.reviewsCount,
    required this.applicationsCount,
    required this.unreadMessages,
    required this.wishlistCount,
    required this.orderCount,
    required this.hasCv,
    this.cvUpdatedAt,
    required this.hasStore,
    this.gender,
  });

  /// Construct from Supabase response map
  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as String,
      fullName: map['display_name'] as String? ?? map['username'] as String,
      username: map['username'] as String,
      avatarUrl: map['avatar_url'] as String?,
      bio: map['bio'] as String?,
      city: (map['location'] as String? ?? '').split(',').first.trim(),
      country: 'Uganda',
      joinedAt: DateTime.parse(map['created_at'] as String),
      reviewsCount: map['review_count'] as int? ?? 0,
      applicationsCount: map['application_count'] as int? ?? 0,
      unreadMessages: map['unread_messages'] as int? ?? 0,
      wishlistCount: map['wishlist_count'] as int? ?? 0,
      orderCount: map['order_count'] as int? ?? 0,
      hasCv: map['cv_url'] != null,
      cvUpdatedAt: map['cv_updated_at'] != null
          ? DateTime.parse(map['cv_updated_at'] as String)
          : null,
      hasStore: map['has_store'] as bool? ?? false,
      gender: map['gender'] as String?,
    );
  }

  UserModel copyWith({
    String? fullName,
    String? username,
    String? avatarUrl,
    String? bio,
    String? city,
    bool? hasCv,
    DateTime? cvUpdatedAt,
    bool? hasStore,
    int? unreadMessages,
    int? wishlistCount,
    int? orderCount,
    int? applicationsCount,
    int? reviewsCount,
    String? gender,
  }) {
    return UserModel(
      id: id,
      fullName: fullName ?? this.fullName,
      username: username ?? this.username,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      city: city ?? this.city,
      country: country ?? this.country,
      joinedAt: joinedAt,
      reviewsCount: reviewsCount ?? this.reviewsCount,
      applicationsCount: applicationsCount ?? this.applicationsCount,
      unreadMessages: unreadMessages ?? this.unreadMessages,
      wishlistCount: wishlistCount ?? this.wishlistCount,
      orderCount: orderCount ?? this.orderCount,
      hasCv: hasCv ?? this.hasCv,
      cvUpdatedAt: cvUpdatedAt ?? this.cvUpdatedAt,
      hasStore: hasStore ?? this.hasStore,
      gender: gender ?? this.gender,
    );
  }
}
