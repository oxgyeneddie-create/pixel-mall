// lib/models/product_model.dart
//
// Maps 1:1 to the `products` table (19 verified columns plus condition,
// colors, specs from sql/004_product_details.sql — id, store_id, category_id, title,
// description, price, compare_price, images, video_url, stock,
// is_active, is_featured, view_count, order_count, rating,
// review_count, tags, created_at, updated_at, condition, colors, specs).
//
// No `currency` column exists — Pixel Mall is UGX-only, formatted
// client-side. Do not add fields that aren't in the live schema.

/// One row of the Specifications table, e.g. RAM → 16GB.
class ProductSpec {
  final String label;
  final String value;
  const ProductSpec({required this.label, required this.value});

  factory ProductSpec.fromMap(Map<String, dynamic> m) => ProductSpec(
        label: (m['label'] ?? '').toString(),
        value: (m['value'] ?? '').toString(),
      );

  Map<String, dynamic> toMap() => {'label': label, 'value': value};
}

class ProductModel {
  final String id;
  final String storeId;
  final String? categoryId;
  final String title;
  final String? description;
  final double price;
  final double? comparePrice;
  final List<String> images;
  final String? videoUrl;
  final int? stock; // DB column is nullable with NO default — app layer
                     // always writes 0 on create so this stays meaningful.
  final bool isActive;
  final bool isFeatured;
  final int viewCount;
  final int orderCount;
  final double rating;
  final int reviewCount;
  final List<String> tags;
  final String? condition; // 'new' | 'used' | 'refurbished'
  final List<String> colors;
  final List<ProductSpec> specs;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ProductModel({
    required this.id,
    required this.storeId,
    this.categoryId,
    required this.title,
    this.description,
    required this.price,
    this.comparePrice,
    this.images = const [],
    this.videoUrl,
    this.stock,
    this.isActive = true,
    this.isFeatured = false,
    this.viewCount = 0,
    this.orderCount = 0,
    this.rating = 0,
    this.reviewCount = 0,
    this.tags = const [],
    this.condition,
    this.colors = const [],
    this.specs = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProductModel.fromMap(Map<String, dynamic> map) {
    return ProductModel(
      id: map['id'] as String,
      storeId: map['store_id'] as String,
      categoryId: map['category_id'] as String?,
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      price: _toDouble(map['price']),
      comparePrice:
          map['compare_price'] == null ? null : _toDouble(map['compare_price']),
      images: _toStringList(map['images']),
      videoUrl: map['video_url'] as String?,
      stock: map['stock'] as int?,
      isActive: map['is_active'] as bool? ?? true,
      isFeatured: map['is_featured'] as bool? ?? false,
      viewCount: map['view_count'] as int? ?? 0,
      orderCount: map['order_count'] as int? ?? 0,
      rating: map['rating'] == null ? 0 : _toDouble(map['rating']),
      reviewCount: map['review_count'] as int? ?? 0,
      tags: _toStringList(map['tags']),
      condition: map['condition'] as String?,
      colors: _toStringList(map['colors']),
      specs: _toSpecs(map['specs']),
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  // Postgres `numeric` columns can come back as num or String depending
  // on client config — handle both rather than assuming.
  static double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  static List<String> _toStringList(dynamic v) {
    if (v == null) return [];
    return List<String>.from(v as List);
  }

  static List<ProductSpec> _toSpecs(dynamic v) {
    if (v is! List) return [];
    return v
        .whereType<Map>()
        .map((m) => ProductSpec.fromMap(Map<String, dynamic>.from(m)))
        .where((s) => s.label.isNotEmpty && s.value.isNotEmpty)
        .toList();
  }

  ProductModel copyWith({
    String? categoryId,
    String? title,
    String? description,
    double? price,
    double? comparePrice,
    List<String>? images,
    String? videoUrl,
    int? stock,
    bool? isActive,
    bool? isFeatured,
  }) {
    return ProductModel(
      id: id,
      storeId: storeId,
      categoryId: categoryId ?? this.categoryId,
      title: title ?? this.title,
      description: description ?? this.description,
      price: price ?? this.price,
      comparePrice: comparePrice ?? this.comparePrice,
      images: images ?? this.images,
      videoUrl: videoUrl ?? this.videoUrl,
      stock: stock ?? this.stock,
      isActive: isActive ?? this.isActive,
      isFeatured: isFeatured ?? this.isFeatured,
      viewCount: viewCount,
      orderCount: orderCount,
      rating: rating,
      reviewCount: reviewCount,
      tags: tags,
      condition: condition,
      colors: colors,
      specs: specs,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  // ── UI convenience getters ──────────────────────────────────
  bool get hasImages => images.isNotEmpty;
  String get primaryImage => hasImages ? images.first : '';

  /// Photos 1–3 form the swipe gallery at the top of the product page;
  /// photos 4+ show lower down the page (Amazon/Noon style).
  static const int galleryCount = 3;
  List<String> get galleryImages => images.take(galleryCount).toList();
  List<String> get moreImages => images.skip(galleryCount).toList();
  String? get conditionLabel => switch (condition) {
        'new' => 'New',
        'used' => 'Used',
        'refurbished' => 'Refurbished',
        _ => null,
      };
  bool get inStock => (stock ?? 0) > 0;
  bool get hasDiscount => comparePrice != null && comparePrice! > price;
  int get discountPercent => hasDiscount
      ? (((comparePrice! - price) / comparePrice!) * 100).round()
      : 0;

  String get formattedPrice => 'UGX ${_thousands(price)}';
  String get formattedComparePrice =>
      comparePrice == null ? '' : 'UGX ${_thousands(comparePrice!)}';

  static String _thousands(double v) {
    final digits = v.toStringAsFixed(0).split('').reversed.toList();
    final out = <String>[];
    for (var i = 0; i < digits.length; i++) {
      if (i != 0 && i % 3 == 0) out.add(',');
      out.add(digits[i]);
    }
    return out.reversed.join();
  }
}