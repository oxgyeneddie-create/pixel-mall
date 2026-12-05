// lib/models/menu_item.dart
//
// Maps to public.menu_items (sql/fnb_menu.sql, fnb_ingredients.sql,
// fnb_menu_photos_spice.sql) plus the F&B options kept in
// stores.service_details -> "fnb".

/// How hot a dish can be ordered. The key is what the database stores.
enum SpiceLevel {
  mild('mild', 'Mild'),
  medium('medium', 'Medium'),
  hot('hot', 'Hot');

  const SpiceLevel(this.key, this.label);

  final String key;
  final String label;

  static SpiceLevel? fromKey(String? key) {
    for (final level in values) {
      if (level.key == key) return level;
    }
    return null;
  }
}

/// Reads menu_items.spice_levels. Unknown keys are dropped; the result is
/// de-duplicated and always in mild -> hot order.
List<SpiceLevel> parseSpiceLevels(dynamic raw) {
  if (raw is! List) return const [];
  final found = <SpiceLevel>{
    for (final key in raw)
      if (SpiceLevel.fromKey(key is String ? key : null) case final level?)
        level,
  };
  return [for (final level in SpiceLevel.values) if (found.contains(level)) level];
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.storeId,
    required this.name,
    required this.description,
    required this.price,
    required this.section,
    required this.isAvailable,
    this.imageUrls = const [],
    this.ingredients = const [],
    this.spiceLevels = const [],
    this.discountPercent,
    this.discountEndsAt,
    this.avgRating = 0,
    this.reviewCount = 0,
  });

  final String id;
  final String storeId;
  final String name;
  final String description;
  final num price;
  final String section;
  final bool isAvailable;

  /// Every photo of the dish, in the order the owner added them. At most
  /// [kMaxMenuPhotos].
  final List<String> imageUrls;

  /// What the dish is made of; shown when a customer opens the dish.
  final List<String> ingredients;

  /// Spice levels a customer may choose from. Empty = no choice to make.
  final List<SpiceLevel> spiceLevels;

  /// Percent off while a deal runs (kMinDealPercent..kMaxDealPercent), or
  /// null when the dish has no deal. See sql/fnb_deals.sql.
  final int? discountPercent;

  /// When the deal stops. Null with a percent = runs until the owner ends it.
  final DateTime? discountEndsAt;

  /// Average of the dish's reviews, 0 when there are none (kept in sync by
  /// sql/fnb_meal_reviews.sql).
  final double avgRating;
  final int reviewCount;

  /// True while the deal is running. A deal whose end time has passed no
  /// longer counts, whatever the row still says.
  bool get hasDeal =>
      discountPercent != null &&
      (discountEndsAt == null || discountEndsAt!.isAfter(DateTime.now()));

  /// What the customer pays. Same rounding as menu_item_effective_price() in
  /// the database (whole shillings); the database is the one that charges.
  num get effectivePrice => hasDeal
      ? (price * (100 - discountPercent!) / 100).round()
      : price;

  /// Time left on a deal that has an end, or null.
  Duration? get dealTimeLeft =>
      hasDeal && discountEndsAt != null
          ? discountEndsAt!.difference(DateTime.now())
          : null;

  bool get hasReviews => reviewCount > 0;

  /// The first photo: the small picture on the menu card and in the owner's
  /// list. The dish page shows all of them.
  String? get imageUrl => imageUrls.isEmpty ? null : imageUrls.first;

  bool get hasImage => imageUrls.isNotEmpty;
  bool get hasSpiceChoice => spiceLevels.isNotEmpty;

  factory MenuItem.fromMap(Map<String, dynamic> map) {
    final urls = <String>[
      for (final u in (map['image_urls'] as List?) ?? const [])
        if (u is String && u.trim().isNotEmpty) u.trim(),
    ];
    // Rows saved before the photo list existed only have image_url.
    final legacy = (map['image_url'] as String?)?.trim() ?? '';
    if (urls.isEmpty && legacy.isNotEmpty) urls.add(legacy);

    return MenuItem(
      id: map['id'] as String,
      storeId: map['store_id'] as String,
      name: map['name'] as String,
      description: map['description'] as String? ?? '',
      price: map['price'] as num? ?? 0,
      section: map['section'] as String? ?? 'Mains',
      isAvailable: map['is_available'] as bool? ?? true,
      imageUrls: urls,
      ingredients: [
        for (final i in (map['ingredients'] as List?) ?? const [])
          if (i is String && i.trim().isNotEmpty) i.trim(),
      ],
      spiceLevels: parseSpiceLevels(map['spice_levels']),
      discountPercent: (map['discount_percent'] as num?)?.toInt(),
      discountEndsAt: map['discount_ends_at'] == null
          ? null
          : DateTime.tryParse(map['discount_ends_at'] as String)?.toLocal(),
      avgRating: (map['avg_rating'] as num?)?.toDouble() ?? 0,
      reviewCount: (map['review_count'] as num?)?.toInt() ?? 0,
    );
  }

  MenuItem copyWith({bool? isAvailable}) {
    return MenuItem(
      id: id,
      storeId: storeId,
      name: name,
      description: description,
      price: price,
      section: section,
      isAvailable: isAvailable ?? this.isAvailable,
      imageUrls: imageUrls,
      ingredients: ingredients,
      spiceLevels: spiceLevels,
      discountPercent: discountPercent,
      discountEndsAt: discountEndsAt,
      avgRating: avgRating,
      reviewCount: reviewCount,
    );
  }
}

/// Limits shared by the form and the database checks.
const int kMaxIngredients = 30;
const int kMaxIngredientLength = 40;
const int kMaxMenuPhotos = 5;

/// Deal limits, same as the check constraint in sql/fnb_deals.sql.
const int kMinDealPercent = 5;
const int kMaxDealPercent = 90;

/// "Chicken, tomato; onion\nrice" -> [Chicken, tomato, onion, rice].
/// Splits on commas, semicolons and new lines, trims, drops blanks and
/// repeats (ignoring case), and cuts each entry to [kMaxIngredientLength].
List<String> parseIngredients(String raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in raw.split(RegExp(r'[,;\n]'))) {
    var item = part.trim();
    if (item.isEmpty) continue;
    if (item.length > kMaxIngredientLength) {
      item = item.substring(0, kMaxIngredientLength).trim();
    }
    if (seen.add(item.toLowerCase())) out.add(item);
  }
  return out;
}

/// Section labels offered as quick picks, in the order a menu reads.
/// Owners can type their own; those sort after these, A to Z.
const List<String> kMenuSections = [
  'Starters',
  'Mains',
  'Sides',
  'Drinks',
  'Desserts',
];

/// A menu split into its sections, in reading order.
class MenuSection {
  const MenuSection(this.title, this.items);
  final String title;
  final List<MenuItem> items;
}

List<MenuSection> groupBySection(List<MenuItem> items) {
  final byTitle = <String, List<MenuItem>>{};
  for (final item in items) {
    byTitle.putIfAbsent(item.section, () => []).add(item);
  }

  int rank(String title) {
    final i = kMenuSections.indexWhere(
      (s) => s.toLowerCase() == title.toLowerCase(),
    );
    return i == -1 ? kMenuSections.length : i;
  }

  final titles = byTitle.keys.toList()
    ..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0
          ? byRank
          : a.toLowerCase().compareTo(b.toLowerCase());
    });

  return [for (final t in titles) MenuSection(t, byTitle[t]!)];
}

/// How the place serves customers.
class FnbOptions {
  const FnbOptions({
    this.dineIn = true,
    this.takeaway = true,
    this.delivery = false,
  });

  final bool dineIn;
  final bool takeaway;
  final bool delivery;

  static const defaults = FnbOptions();

  bool get hasAny => dineIn || takeaway || delivery;

  /// Reads stores.service_details. Anything missing or malformed falls back
  /// to the defaults rather than throwing.
  factory FnbOptions.fromDetails(dynamic details) {
    if (details is! Map) return defaults;
    final fnb = details['fnb'];
    if (fnb is! Map) return defaults;
    return FnbOptions(
      dineIn: fnb['dine_in'] as bool? ?? defaults.dineIn,
      takeaway: fnb['takeaway'] as bool? ?? defaults.takeaway,
      delivery: fnb['delivery'] as bool? ?? defaults.delivery,
    );
  }

  Map<String, dynamic> toJson() => {
        'dine_in': dineIn,
        'takeaway': takeaway,
        'delivery': delivery,
      };

  FnbOptions copyWith({bool? dineIn, bool? takeaway, bool? delivery}) {
    return FnbOptions(
      dineIn: dineIn ?? this.dineIn,
      takeaway: takeaway ?? this.takeaway,
      delivery: delivery ?? this.delivery,
    );
  }
}