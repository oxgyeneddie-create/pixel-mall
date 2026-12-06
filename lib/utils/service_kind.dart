// lib/utils/service_kind.dart
//
// Which page design a service centre gets. Matching is by category NAME
// (case-insensitive), the same way category_fields.dart does it, because
// names are stable and the picker already treats them that way.
//
// Add a kind here when its page exists (school, hospital ...);
// everything else keeps the standard store page.

enum ServiceKind { fnb, stays, generic }

ServiceKind serviceKindFor(String? categoryName) {
  final name = categoryName?.trim().toLowerCase() ?? '';
  if (name.startsWith('food')) return ServiceKind.fnb;
  if (name.startsWith('real estate')) return ServiceKind.stays;
  return ServiceKind.generic;
}
