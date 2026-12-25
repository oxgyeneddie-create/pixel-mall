// lib/models/directory_models.dart
//
// Models for Rides and Education.
//
// Both are service centres (rows of `stores` with store_type = 'service'),
// so they need no new tables. Their extra details live in the existing
// stores.service_details jsonb, one key per kind, the same way Kulya uses
// "fnb" and Stays uses "stay":
//
//   service_details -> "ride"       { type, vehicle, plate, area, available,
//                                     delivery }
//   service_details -> "education"  { levels: ["primary", "secondary"] }
//
// Every reader here tolerates a missing or malformed block and falls back to
// an empty one, so a centre opened before this feature still loads.

import '../utils/new_badge.dart';
import 'package:flutter/material.dart';

// ── Rides ───────────────────────────────────────────────────────

enum RideType { boda, taxi, delivery }

extension RideTypeX on RideType {
  /// The value stored in service_details.
  String get value => name;

  String get label => switch (this) {
        RideType.boda => 'Boda',
        RideType.taxi => 'Taxi',
        RideType.delivery => 'Delivery',
      };

  IconData get icon => switch (this) {
        RideType.boda => Icons.two_wheeler_outlined,
        RideType.taxi => Icons.local_taxi_outlined,
        RideType.delivery => Icons.inventory_2_outlined,
      };
}

RideType? rideTypeFrom(Object? value) {
  for (final t in RideType.values) {
    if (t.value == value) return t;
  }
  return null;
}

class RideDetails {
  const RideDetails({
    this.type,
    this.vehicle = '',
    this.plate = '',
    this.area = '',
    this.available = true,
    this.delivery = false,
  });

  final RideType? type;

  /// Free text, e.g. "Bajaj Boxer" or "Toyota Premio".
  final String vehicle;
  final String plate;

  /// Where the rider works, e.g. "Ntinda and Kisaasi".
  final String area;

  /// The owner's "Available now" switch.
  final bool available;

  /// The owner's "I also do deliveries" switch. Only an explicit true counts,
  /// so riders saved before this existed stay off until they turn it on.
  final bool delivery;

  /// True for delivery-only riders and for boda or taxi riders who also
  /// carry parcels. The Delivery chip filters on this.
  bool get doesDelivery => delivery || type == RideType.delivery;

  bool get isEmpty =>
      type == null && vehicle.isEmpty && plate.isEmpty && area.isEmpty;

  /// Reads a whole stores.service_details value.
  factory RideDetails.fromServiceDetails(Object? raw) {
    if (raw is! Map) return const RideDetails();
    final block = raw['ride'];
    if (block is! Map) return const RideDetails();
    String text(String key) {
      final v = block[key];
      return v is String ? v.trim() : '';
    }

    return RideDetails(
      type: rideTypeFrom(block['type']),
      vehicle: text('vehicle'),
      plate: text('plate'),
      area: text('area'),
      // Anything but an explicit false counts as available.
      available: block['available'] != false,
      delivery: block['delivery'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        if (type != null) 'type': type!.value,
        'vehicle': vehicle,
        'plate': plate,
        'area': area,
        'available': available,
        'delivery': delivery,
      };

  RideDetails copyWith({bool? available, bool? delivery}) => RideDetails(
        type: type,
        vehicle: vehicle,
        plate: plate,
        area: area,
        available: available ?? this.available,
        delivery: delivery ?? this.delivery,
      );
}

// ── Education ───────────────────────────────────────────────────

enum SchoolLevel { nursery, primary, secondary, tertiary, vocational }

extension SchoolLevelX on SchoolLevel {
  String get value => name;

  String get label => switch (this) {
        SchoolLevel.nursery => 'Nursery',
        SchoolLevel.primary => 'Primary',
        SchoolLevel.secondary => 'Secondary',
        SchoolLevel.tertiary => 'Tertiary',
        SchoolLevel.vocational => 'Vocational',
      };
}

class EducationDetails {
  const EducationDetails({
    this.levels = const {},
    this.feeMin,
    this.feeMax,
  });

  final Set<SchoolLevel> levels;

  /// Fees per term in UGX. Both optional; a school may give one number
  /// (feeMin only) or a range.
  final int? feeMin;
  final int? feeMax;

  bool get isEmpty => levels.isEmpty && !hasFees;

  bool get hasFees => feeMin != null || feeMax != null;

  /// Levels in teaching order (nursery first), whatever order they were
  /// ticked in.
  List<SchoolLevel> get ordered => [
        for (final l in SchoolLevel.values)
          if (levels.contains(l)) l,
      ];

  factory EducationDetails.fromServiceDetails(Object? raw) {
    if (raw is! Map) return const EducationDetails();
    final block = raw['education'];
    if (block is! Map) return const EducationDetails();
    final list = block['levels'];
    final levels = <SchoolLevel>{};
    if (list is List) {
      for (final item in list) {
        for (final l in SchoolLevel.values) {
          if (l.value == item) levels.add(l);
        }
      }
    }
    int? fee(Object? v) => v is num && v > 0 ? v.round() : null;
    return EducationDetails(
      levels: levels,
      feeMin: fee(block['fee_min']),
      feeMax: fee(block['fee_max']),
    );
  }

  Map<String, dynamic> toJson() => {
        'levels': [for (final l in ordered) l.value],
        if (feeMin != null) 'fee_min': feeMin,
        if (feeMax != null) 'fee_max': feeMax,
      };
}

// ── Directory listing (one row of a Rides or Education list) ────

class DirectoryListing {
  const DirectoryListing({
    this.createdAt,
    required this.storeId,
    required this.name,
    required this.location,
    required this.rating,
    required this.reviewCount,
    required this.providerType,
    required this.ride,
    required this.education,
    this.coverUrl,
    this.logoUrl,
    this.lat,
    this.lng,
  });

  final String storeId;
  final String name;
  final String location;
  final DateTime? createdAt;

  bool get isNew => isStillNew(createdAt);
  final double rating;
  final int reviewCount;

  /// 'individual' or 'organization'.
  final String providerType;
  final RideDetails ride;
  final EducationDetails education;
  final String? coverUrl;
  final String? logoUrl;

  /// The centre's saved location (null for centres opened without GPS).
  final double? lat;
  final double? lng;

  bool get hasLocation => lat != null && lng != null;

  bool get isIndividual => providerType == 'individual';

  /// The photo a card shows: the profile photo, or the cover for centres
  /// that have not set one (same rule as the Stays cards).
  String? get photoUrl {
    final logo = logoUrl;
    if (logo != null && logo.isNotEmpty) return logo;
    final cover = coverUrl;
    return cover != null && cover.isNotEmpty ? cover : null;
  }

  /// Row of `stores` as selected by DirectoryService.
  factory DirectoryListing.fromMap(Map<String, dynamic> m) {
    final loc = m['location'];
    final city = m['city_code'];
    final details = m['service_details'];
    return DirectoryListing(
      createdAt: DateTime.tryParse(m['created_at'] as String? ?? ''),
      storeId: m['id'] as String,
      name: (m['name'] as String?)?.trim() ?? 'Service centre',
      location: loc is String && loc.trim().isNotEmpty
          ? loc.trim()
          : (city is String ? city : ''),
      rating: (m['rating'] as num?)?.toDouble() ?? 0,
      reviewCount: (m['review_count'] as num?)?.toInt() ?? 0,
      providerType: m['provider_type'] as String? ?? 'organization',
      ride: RideDetails.fromServiceDetails(details),
      education: EducationDetails.fromServiceDetails(details),
      coverUrl: m['cover_url'] as String?,
      logoUrl: m['logo_url'] as String?,
      lat: (m['lat'] as num?)?.toDouble(),
      lng: (m['lng'] as num?)?.toDouble(),
    );
  }
}

/// The one place that decides whether a listing matches a search and a chip,
/// so each home screen only has to hold the selection.
abstract final class DirectoryFilter {
  static bool _matchesText(String query, Iterable<String> fields) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return fields.any((f) => f.toLowerCase().contains(q));
  }

  /// [distancesKm] maps a store id to its distance from the person; when it
  /// is given, nearer riders come first within each availability group.
  static List<DirectoryListing> rides(
    List<DirectoryListing> all, {
    RideType? type,
    bool availableOnly = false,
    String query = '',
    Map<String, double>? distancesKm,
  }) {
    bool matchesType(DirectoryListing l) => switch (type) {
          null => true,
          RideType.delivery => l.ride.doesDelivery,
          _ => l.ride.type == type,
        };

    final out = [
      for (final l in all)
        if (matchesType(l) &&
            (!availableOnly || l.ride.available) &&
            _matchesText(query, [
              l.name,
              l.location,
              l.ride.area,
              l.ride.vehicle,
            ]))
          l,
    ];
    // Available riders first, then nearest (when the distance is known),
    // then the order the list came in (best rated first). List.sort is not
    // stable, so ties are broken by index.
    final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
    indexed.sort((a, b) {
      final byAvailability =
          (b.$2.ride.available ? 1 : 0) - (a.$2.ride.available ? 1 : 0);
      if (byAvailability != 0) return byAvailability;
      if (distancesKm != null) {
        final da = distancesKm[a.$2.storeId];
        final db = distancesKm[b.$2.storeId];
        if (da != null && db != null && da != db) return da.compareTo(db);
        if (da != null && db == null) return -1;
        if (da == null && db != null) return 1;
      }
      return a.$1 - b.$1;
    });
    return [for (final e in indexed) e.$2];
  }

  static List<DirectoryListing> schools(
    List<DirectoryListing> all, {
    SchoolLevel? level,
    String query = '',
  }) =>
      [
        for (final l in all)
          if ((level == null || l.education.levels.contains(level)) &&
              _matchesText(query, [l.name, l.location]))
            l,
      ];
}
