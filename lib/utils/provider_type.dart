// lib/utils/provider_type.dart
//
// Whether a service centre is run by one person (individual) or by a
// business, clinic, school or office (organization). A person can open one
// of each per kind of service.
//
// Food & Beverages (Kulya) and Real Estate & Accommodation (Stays) are
// organization only. Matching is by category NAME, the same way
// service_kind.dart does it. The database enforces the same rule in
// create_store_with_id, so keep the two lists in step.

enum ProviderType { individual, organization }

extension ProviderTypeX on ProviderType {
  /// The value stored in stores.provider_type.
  String get value => name;

  String get label =>
      this == ProviderType.individual ? 'Individual' : 'Organization';
}

ProviderType providerTypeFrom(String? value) =>
    value == 'individual' ? ProviderType.individual : ProviderType.organization;

/// True when this kind of service cannot be opened as an individual.
bool organizationOnly(String? categoryName) {
  final name = categoryName?.trim().toLowerCase() ?? '';
  // Education is organization only in the app (schools). The database rule
  // in create_store_with_id was not extended, so it stays the looser side.
  return name.startsWith('food') ||
      name.startsWith('real estate') ||
      name.startsWith('educat');
}
