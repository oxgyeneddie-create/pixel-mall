// lib/utils/workshop_kind.dart
//
// Workshops (carpenters, mechanics, builders, art and craft makers) are
// service centres in the category that used to be called Engineering. The
// row kept its slug ('engineering') when it was renamed, so the name is
// matched both ways: a database that has not been renamed yet still works.
//
// Matching is by category NAME (case-insensitive), the same way
// service_kind.dart and directory_kind.dart do it.
//
// Kept as a plain check instead of a value on ServiceKind: ServiceKind is
// switched over exhaustively in talent_view.dart, and a new value there would
// break that switch for no gain.

bool isWorkshopCategory(String? categoryName) {
  final name = categoryName?.trim().toLowerCase() ?? '';
  return name.startsWith('workshop') || name == 'engineering';
}
