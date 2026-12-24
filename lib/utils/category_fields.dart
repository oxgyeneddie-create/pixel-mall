// lib/utils/category_fields.dart
//
// Decides which extra detail fields Add Product shows for a category.
// Matching is by category NAME (case-insensitive), because names are
// stable while the categories table currently holds a duplicate
// "Agriculture" row with two different ids.
//
// To give another category extra fields, add its lowercase name to the
// map below — no screen changes needed.

class CategoryFieldConfig {
  final bool condition;
  final bool colors;
  final bool specs;

  /// Quick-add spec labels shown as tappable chips. The seller can
  /// always add custom rows too.
  final List<String> specSuggestions;

  const CategoryFieldConfig({
    this.condition = false,
    this.colors = false,
    this.specs = false,
    this.specSuggestions = const [],
  });

  bool get hasAny => condition || colors || specs;
}

const _electronics = CategoryFieldConfig(
  condition: true,
  colors: true,
  specs: true,
  specSuggestions: [
    'Brand',
    'Model',
    'RAM',
    'Storage',
    'Processor',
    'Screen size',
    'Battery',
    'Warranty',
  ],
);

const _fashion = CategoryFieldConfig(
  condition: true,
  colors: true,
  specs: true,
  specSuggestions: ['Brand', 'Size', 'Material'],
);

const _autoParts = CategoryFieldConfig(
  condition: true,
  specs: true,
  specSuggestions: ['Brand', 'Compatible with', 'Part number'],
);

const _conditionAndColors = CategoryFieldConfig(condition: true, colors: true);

const _none = CategoryFieldConfig();

const Map<String, CategoryFieldConfig> _byCategoryName = {
  'electronics': _electronics,
  'phones': _electronics,
  'technology': _electronics,
  'fashion': _fashion,
  'auto parts': _autoParts,
  'home & living': _conditionAndColors,
  'sports': _conditionAndColors,
};

CategoryFieldConfig fieldsForCategory(String? categoryName) {
  if (categoryName == null) return _none;
  return _byCategoryName[categoryName.trim().toLowerCase()] ?? _none;
}

const productConditions = <String, String>{
  'new': 'New',
  'used': 'Used',
  'refurbished': 'Refurbished',
};
