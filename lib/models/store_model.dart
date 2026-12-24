// lib/models/store_model.dart
//
// Maps exactly to the public.stores table in Supabase.
//
// Confirmed column names from schema inspection:
//   id, owner_id, name, slug, description, logo_url, cover_url,
//   location, phone, whatsapp, is_active, is_featured, total_sales,
//   rating, review_count, created_at, updated_at, store_number,
//   registration_id, store_slug, city_code, whatsapp_number,
//   cover_image_url, category_id, follower_count
//
// We use: cover_url, logo_url, whatsapp, location, category_id,
//         store_number, store_slug, city_code, follower_count,
//         total_sales, rating, review_count, is_active

class StoreModel {
  final String  id;
  final String  ownerId;
  final String  name;
  final String  description;
  final String? categoryId;    // UUID FK → categories.id
  final String  storeType;     // 'product' | 'service'
  final String  providerType;  // 'individual' | 'organization' (service centres)
  final String  categoryName;  // Resolved via join: categories!category_id(name)
  final String? coverUrl;      // cover_url column
  final String? logoUrl;       // logo_url column
  final String  cityCode;      // city_code column e.g. 'KLA'
  final String  cityName;      // Resolved from join or passed explicitly
  final String? whatsapp;      // whatsapp column
  final String? address;       // location column: street or landmark
  final String? storeNumber;   // store_number e.g. 'KLA-00001'
  final String? storeSlug;     // store_slug e.g. 'kibanda-collections-kla'
  final int     followerCount;
  final int     totalSales;
  final double  rating;
  final double? lat;           // nullable: most stores won't have GPS set initially
  final double? lng;
  final int     reviewCount;
  final bool    isActive;
  final DateTime createdAt;

  const StoreModel({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.description,
    this.categoryId,
    this.storeType = 'product',
    this.providerType = 'organization',
    required this.categoryName,
    this.coverUrl,
    this.logoUrl,
    required this.cityCode,
    required this.cityName,
    this.whatsapp,
    this.address,
    this.storeNumber,
    this.storeSlug,
    required this.followerCount,
    required this.totalSales,
    required this.rating,
    this.lat,
    this.lng,
    required this.reviewCount,
    required this.isActive,
    required this.createdAt,
  });

  // ── Computed helpers ──────────────────────────────────────────

  bool get hasLogo     => logoUrl  != null && logoUrl!.isNotEmpty;
  bool get hasCover    => coverUrl != null && coverUrl!.isNotEmpty;
  bool get hasLocation => lat != null && lng != null;
  bool get isServiceCentre => storeType == 'service';
  bool get isIndividual    => providerType == 'individual';

  // Products and revenue are placeholders until the products sprint.
  // They live here so the dashboard compiles without a second data fetch.
  int    get totalProducts  => 0;
  int    get activeProducts => 0;
  double get totalRevenue   => 0.0;

  String get formattedRevenue {
    if (totalRevenue >= 1000000) {
      return 'UGX ${(totalRevenue / 1000000).toStringAsFixed(1)}M';
    }
    if (totalRevenue >= 1000) {
      return 'UGX ${(totalRevenue / 1000).toStringAsFixed(0)}K';
    }
    return 'UGX 0';
  }

  // ── fromMap ───────────────────────────────────────────────────
  //
  // Handles two query shapes:
  //
  // Shape A — with join (fetchMyStore, fetchStoreByOwnerId):
  //   .select('*, categories!category_id(name)')
  //   map['categories'] = { 'name': 'Fashion' }
  //
  // Shape B — without join (legacy / simple selects):
  //   map['category_name'] may be present as a string
  //
  // City name is resolved from a joined cities table if present,
  // otherwise falls back to city_code (which is still readable).

  factory StoreModel.fromMap(Map<String, dynamic> map) {
    // Resolve category name from join result or fallback
    final catJoin = map['categories'];
    final categoryName = catJoin is Map
        ? (catJoin['name'] as String? ?? 'General')
        : (map['category_name'] as String? ?? 'General');

    // Resolve city name from join result or fallback to city_code
    final cityJoin = map['cities'];
    final cityCode = map['city_code'] as String?
        ?? map['location'] as String?
        ?? '';
    final cityName = cityJoin is Map
        ? (cityJoin['name'] as String? ?? cityCode)
        : (map['city_name'] as String? ?? cityCode);

    return StoreModel(
      id:            map['id']            as String,
      ownerId:       map['owner_id']      as String,
      name:          map['name']          as String,
      description:   map['description']  as String? ?? '',
      categoryId:    map['category_id']  as String?,
      storeType:     map['store_type']   as String? ?? 'product',
      providerType:  map['provider_type'] as String? ?? 'organization',
      categoryName:  categoryName,
      coverUrl:      map['cover_url']    as String?,
      logoUrl:       map['logo_url']     as String?,
      cityCode:      cityCode,
      cityName:      cityName,
      whatsapp:      map['whatsapp']     as String?,
      address:       map['location']     as String?,
      storeNumber:   map['store_number'] as String?,
      storeSlug:     map['store_slug']   as String?,
      followerCount: map['follower_count'] as int? ?? 0,
      totalSales:    map['total_sales']    as int? ?? 0,
      rating:       (map['rating']         as num?)?.toDouble() ?? 0.0,
      lat:          (map['lat']            as num?)?.toDouble(),
      lng:          (map['lng']            as num?)?.toDouble(),
      reviewCount:   map['review_count']   as int? ?? 0,
      isActive:      map['is_active']      as bool? ?? true,
      createdAt:     DateTime.parse(map['created_at'] as String),
    );
  }

  // ── copyWith ──────────────────────────────────────────────────
  // address/lat/lng are not overridable here: they are saved through
  // StoreService.updateStore, which returns a freshly loaded model.

  StoreModel copyWith({
    String?  name,
    String?  description,
    String?  categoryId,
    String?  categoryName,
    String?  coverUrl,
    String?  logoUrl,
    String?  cityCode,
    String?  cityName,
    String?  whatsapp,
    bool?    isActive,
    int?     followerCount,
  }) {
    return StoreModel(
      id:            id,
      ownerId:       ownerId,
      name:          name          ?? this.name,
      description:   description   ?? this.description,
      categoryId:    categoryId    ?? this.categoryId,
      storeType:     storeType,
      providerType:  providerType,
      categoryName:  categoryName  ?? this.categoryName,
      coverUrl:      coverUrl      ?? this.coverUrl,
      logoUrl:       logoUrl       ?? this.logoUrl,
      cityCode:      cityCode      ?? this.cityCode,
      cityName:      cityName      ?? this.cityName,
      whatsapp:      whatsapp      ?? this.whatsapp,
      address:       address,
      storeNumber:   storeNumber,
      storeSlug:     storeSlug,
      followerCount: followerCount ?? this.followerCount,
      totalSales:    totalSales,
      rating:        rating,
      lat:           lat,
      lng:           lng,
      reviewCount:   reviewCount,
      isActive:      isActive      ?? this.isActive,
      createdAt:     createdAt,
    );
  }
}