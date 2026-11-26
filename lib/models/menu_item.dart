// lib/models/menu_item.dart
//
// Maps to public.menu_items (sql/fnb_menu.sql) plus the F&B options kept in
// stores.service_details -> "fnb".

class MenuItem {
  const MenuItem({
    required this.id,
    required this.storeId,
    required this.name,
    required this.description,
    required this.price,
    required this.section,
    required this.isAvailable,
    this.imageUrl,
    this.ingredients = const [],
  });

  final String id;
  final String storeId;
  final String name;
  final String description;
  final num price;
  final String section;
  final bool isAvailable;
  final String? imageUrl;

  /// What the dish is made of; shown when a customer opens the dish.
  final List<String> ingredients;

  bool get hasImage => imageUrl != null && imageUrl!.isNotEmpty;

  factory MenuItem.fromMap(Map<String, dynamic> map) {
    return MenuItem(
      id: map['id'] as String,
      storeId: map['store_id'] as String,
      name: map['name'] as String,
      description: map['description'] as String? ?? '',
      price: map['price'] as num? ?? 0,
      section: map['section'] as String? ?? 'Mains',
      isAvailable: map['is_available'] as bool? ?? true,
      imageUrl: map['image_url'] as String?,
      ingredients: [
        for (final i in (map['ingredients'] as List?) ?? const [])
          if (i is String && i.trim().isNotEmpty) i.trim(),
      ],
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
      imageUrl: imageUrl,
      ingredients: ingredients,
    );
  }
}

/// Limits shared by the form and the database check.
const int kMaxIngredients = 30;
const int kMaxIngredientLength = 40;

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
