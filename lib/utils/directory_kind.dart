// lib/utils/directory_kind.dart
//
// The two service kinds that have their own home screen and their own extra
// details: Rides (Transport & Delivery) and Education.
//
// Matching is by category NAME (case-insensitive), the same way
// service_kind.dart does it. This enum is kept apart from ServiceKind on
// purpose: ServiceKind is switched over in several places, and adding values
// to it would break each of those switches until they were all edited.
//
// Add a kind here only when it has a home screen and a details block in
// stores.service_details (see directory_models.dart).

enum DirectoryKind { rides, education }

DirectoryKind? directoryKindFor(String? categoryName) {
  final name = categoryName?.trim().toLowerCase() ?? '';
  if (name.startsWith('transport')) return DirectoryKind.rides;
  if (name.startsWith('educat')) return DirectoryKind.education;
  return null;
}
