// lib/models/video_model.dart
//
// A Showroom video plus what it points at: the store that posted it, the
// uploader, and the product it features.
//
// Columns read from `videos`: id, uploader_id, store_id, caption, title,
// tags, stream_url, thumbnail_url, like_count, kind.
// Joined: users (display_name, username, avatar_url),
//         stores (name, logo_url, city_code), products (title, price).
//
// Thumbnails come from videos.thumbnail_url only. The upload flow writes the
// full Bunny thumbnail URL there, so the app needs no CDN host setting.

class ShowroomStoreRef {
  const ShowroomStoreRef({
    required this.id,
    required this.name,
    this.logoUrl,
    this.cityCode,
    this.cityName,
  });

  final String id;
  final String name;
  final String? logoUrl;
  final String? cityCode;
  final String? cityName;

  /// "Kampala" when the city table resolved it, otherwise the raw code.
  String? get locationLabel {
    final name = cityName;
    if (name != null && name.isNotEmpty) return name;
    final code = cityCode;
    return (code == null || code.isEmpty) ? null : code;
  }

  ShowroomStoreRef withCityName(String? name) => ShowroomStoreRef(
        id: id,
        name: this.name,
        logoUrl: logoUrl,
        cityCode: cityCode,
        cityName: name ?? cityName,
      );

  static ShowroomStoreRef? fromMap(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id'] as String?;
    if (id == null) return null;
    return ShowroomStoreRef(
      id: id,
      name: (raw['name'] as String?) ?? '',
      logoUrl: raw['logo_url'] as String?,
      cityCode: raw['city_code'] as String?,
    );
  }
}

class ShowroomUploaderRef {
  const ShowroomUploaderRef({required this.name, this.avatarUrl});

  final String name;
  final String? avatarUrl;

  static ShowroomUploaderRef? fromMap(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final name =
        (raw['display_name'] as String?) ?? (raw['username'] as String?);
    if (name == null || name.isEmpty) return null;
    return ShowroomUploaderRef(
      name: name,
      avatarUrl: raw['avatar_url'] as String?,
    );
  }
}

class ShowroomProductRef {
  const ShowroomProductRef({
    required this.id,
    required this.title,
    required this.price,
  });

  final String id;
  final String title;
  final double price;

  static ShowroomProductRef? fromMap(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id'] as String?;
    final price = num.tryParse('${raw['price']}');
    if (id == null || price == null) return null;
    return ShowroomProductRef(
      id: id,
      title: (raw['title'] as String?) ?? '',
      price: price.toDouble(),
    );
  }
}

class ShowroomVideo {
  const ShowroomVideo({
    required this.id,
    required this.uploaderId,
    required this.streamUrl,
    required this.likeCount,
    this.kind,
    this.title = '',
    this.caption = '',
    this.tags = const [],
    this.thumbnailUrl,
    this.isLiked = false,
    this.store,
    this.uploader,
    this.product,
  });

  final String id;
  final String uploaderId;
  final String streamUrl; // full HLS .m3u8 URL
  final String? kind; // 'store' | 'service' (null on old rows)
  final String title;
  final String caption;
  final List<String> tags;
  final String? thumbnailUrl;
  final int likeCount;
  final bool isLiked;
  final ShowroomStoreRef? store;
  final ShowroomUploaderRef? uploader;
  final ShowroomProductRef? product;

  bool get isService => kind == 'service';
  String? get storeId => store?.id;

  /// Store name wins; service-provider videos fall back to the uploader.
  String get authorName => store?.name.isNotEmpty == true
      ? store!.name
      : (uploader?.name ?? 'Pixel Mall');

  String? get authorAvatarUrl => store?.logoUrl ?? uploader?.avatarUrl;

  String? get locationLabel => store?.locationLabel;

  factory ShowroomVideo.fromMap(Map<String, dynamic> map) {
    return ShowroomVideo(
      id: map['id'] as String,
      uploaderId: map['uploader_id'] as String,
      streamUrl: map['stream_url'] as String,
      kind: map['kind'] as String?,
      title: ((map['title'] as String?) ?? '').trim(),
      caption: ((map['caption'] as String?) ?? '').trim(),
      tags: (map['tags'] as List?)?.whereType<String>().toList() ?? const [],
      thumbnailUrl: map['thumbnail_url'] as String?,
      likeCount: (map['like_count'] as num?)?.toInt() ?? 0,
      store: ShowroomStoreRef.fromMap(map['store']),
      uploader: ShowroomUploaderRef.fromMap(map['uploader']),
      product: ShowroomProductRef.fromMap(map['product']),
    );
  }

  ShowroomVideo copyWith({
    bool? isLiked,
    int? likeCount,
    ShowroomStoreRef? store,
  }) {
    return ShowroomVideo(
      id: id,
      uploaderId: uploaderId,
      streamUrl: streamUrl,
      kind: kind,
      title: title,
      caption: caption,
      tags: tags,
      thumbnailUrl: thumbnailUrl,
      likeCount: likeCount ?? this.likeCount,
      isLiked: isLiked ?? this.isLiked,
      store: store ?? this.store,
      uploader: uploader,
      product: product,
    );
  }
}

/// Everything the Showroom landing page shows, loaded in one pass.
class ShowroomLanding {
  const ShowroomLanding({
    required this.followedStores,
    required this.explore,
    required this.services,
  });

  final List<ShowroomStoreRef> followedStores;
  final List<ShowroomVideo> explore;
  final List<ShowroomVideo> services;

  bool get isEmpty =>
      followedStores.isEmpty && explore.isEmpty && services.isEmpty;

  /// Swaps in an updated video (for example after a like in the player).
  ShowroomLanding replaceVideo(ShowroomVideo updated) {
    List<ShowroomVideo> swap(List<ShowroomVideo> list) =>
        list.map((v) => v.id == updated.id ? updated : v).toList();
    return ShowroomLanding(
      followedStores: followedStores,
      explore: swap(explore),
      services: swap(services),
    );
  }
}
