// lib/models/stay_models.dart
//
// Maps to sql/stays.sql (stay_room_types, stay_bookings) plus the Stays
// details kept in stores.service_details -> "stay" (property type and
// amenities).

import '../utils/new_badge.dart';

int _asInt(dynamic v) {
  if (v is num) return v.toInt();
  if (v is String) return num.tryParse(v)?.toInt() ?? 0;
  return 0;
}

double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

List<String> _asStrings(dynamic v) => v is List
    ? [
        for (final e in v)
          if (e is String) e
      ]
    : const [];

/// A Postgres `date` ("2026-12-12") as a local midnight.
DateTime _asDate(dynamic v) {
  final p = DateTime.parse(v as String);
  return DateTime(p.year, p.month, p.day);
}

/// Today at midnight, local time.
DateTime stayToday() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// The value the database expects for a `date` parameter.
String stayDateKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

// ── Property type and amenities ───────────────────────────────────

/// Tour places and venues: photos, dates, inquiry and booking, no rooms.
/// Tour places and beaches list places, each with its own price and gallery.
bool usesPlaces(StayType? t) => t == StayType.tour || t == StayType.beach;

bool isVisitType(StayType? t) => usesPlaces(t) || t == StayType.club;

/// What the owner picks when registering a property. Required.
enum StayType {
  hotel('hotel', 'Hotel', StayGroup.hotels),
  lodge('lodge', 'Lodge or guesthouse', StayGroup.hotels),
  motel('motel', 'Motel', StayGroup.hotels),
  rental('rental', 'Rental or Airbnb', StayGroup.rentals),
  beach('beach', 'Beach resort', StayGroup.beaches),
  // Camps are accommodation, so they are listed under the Hotels chip.
  camp('camp', 'Camp', StayGroup.hotels),
  spa('spa', 'Spa', StayGroup.spas),
  club('club', 'Venue or bar', StayGroup.clubs),
  tour('tour', 'Tour place', StayGroup.tours);

  const StayType(this.key, this.label, this.group);

  final String key;
  final String label;

  /// The Discovery chip this type is listed under.
  final StayGroup group;

  static StayType? fromKey(String? key) {
    for (final t in values) {
      if (t.key == key) return t;
    }
    return null;
  }
}

/// The Discovery chips on Stays home and the filter chips on Explore all.
/// Hotels, lodges and motels share one chip.
enum StayGroup {
  hotels('hotels', 'Hotels'),
  beaches('beaches', 'Beaches'),
  spas('spa', 'Spa'),
  rentals('rentals', 'Rentals'),
  clubs('clubs', 'Venues'),
  tours('tours', 'Tour places');

  const StayGroup(this.key, this.label);

  final String key;
  final String label;
}

/// The fixed amenity list. Keys are stored; labels are shown. New entries
/// are safe to add: saved lists are filtered against this list when read.
const List<String> kStayAmenities = [
  'Wi-Fi',
  'Parking',
  'Restaurant',
  'Bar',
  'Pool',
  'Gym',
  'Spa & wellness',
  'Hot tub',
  'Steam room',
  'Breakfast',
  'Room service',
  'Air conditioning',
  'Airport shuttle',
  'Laundry',
  'Security',
  'Garden',
  'Beach access',
  'Lake view',
];

class StayDetails {
  const StayDetails({this.type, this.amenities = const [], this.video = ''});

  final StayType? type;
  final List<String> amenities;

  /// Link to a video tour hosted elsewhere, so it costs no storage.
  final String video;

  static const empty = StayDetails();

  factory StayDetails.fromServiceDetails(dynamic raw) {
    final stay = raw is Map ? raw['stay'] : null;
    if (stay is! Map) return empty;
    final known =
        _asStrings(stay['amenities']).where(kStayAmenities.contains).toList();
    return StayDetails(
      type: StayType.fromKey(stay['type'] as String?),
      amenities: known,
      video: stay['video'] is String ? stay['video'] as String : '',
    );
  }

  Map<String, dynamic> toJson() => {
        if (type != null) 'type': type!.key,
        'amenities': amenities,
        if (video.isNotEmpty) 'video': video,
      };
}

// ── Directory card ────────────────────────────────────────────────

class StayListing {
  const StayListing({
    this.createdAt,
    this.businessName = '',
    required this.storeId,
    required this.name,
    required this.location,
    required this.rating,
    required this.reviewCount,
    required this.details,
    this.cityCode = '',
    this.coverUrl,
    this.logoUrl,
    this.fromPrice,
    this.fromMonthly = false,
  });

  final String storeId;
  final String name;
  final String location;
  final DateTime? createdAt;

  /// The business this property belongs to, or empty.
  final String businessName;

  bool get isNew => isStillNew(createdAt);
  final double rating;
  final int reviewCount;
  final StayDetails details;
  final String cityCode;
  final String? coverUrl;
  final String? logoUrl;

  /// Lowest active room price per night, or null when no room is listed.
  final int? fromPrice;

  /// True when the centre only has monthly rooms.
  final bool fromMonthly;

  /// The photo a card shows: the profile photo, or the cover for centres
  /// that have not set one.
  String? get photoUrl {
    final logo = logoUrl;
    if (logo != null && logo.isNotEmpty) return logo;
    final cover = coverUrl;
    return cover != null && cover.isNotEmpty ? cover : null;
  }

  /// Row of `stores` with `stay_room_types(price_per_night, is_active)`
  /// nested (see StayService.fetchListings).
  factory StayListing.fromMap(Map<String, dynamic> m) {
    int? lowest;
    int? lowestMonthly;
    final rooms = m['stay_room_types'];
    if (rooms is List) {
      for (final r in rooms) {
        if (r is! Map || r['is_active'] != true) continue;
        final price = _asInt(r['price_per_night']);
        if (price <= 0) continue;
        if (r['price_period'] == 'month') {
          if (lowestMonthly == null || price < lowestMonthly) {
            lowestMonthly = price;
          }
        } else if (lowest == null || price < lowest) {
          lowest = price;
        }
      }
    }
    final loc = m['location'];
    final city = m['city_code'];
    return StayListing(
      businessName: (m['business_name'] as String?) ?? '',
      createdAt: DateTime.tryParse(m['created_at'] as String? ?? ''),
      storeId: m['id'] as String,
      name: (m['name'] as String?)?.trim() ?? 'Stay',
      location: loc is String && loc.trim().isNotEmpty
          ? loc.trim()
          : (city is String ? city : ''),
      rating: _asDouble(m['rating']),
      reviewCount: _asInt(m['review_count']),
      details: StayDetails.fromServiceDetails(m['service_details']),
      cityCode: city is String ? city : '',
      coverUrl: m['cover_url'] as String?,
      logoUrl: m['logo_url'] as String?,
      fromPrice: lowest ?? lowestMonthly,
      fromMonthly: lowest == null && lowestMonthly != null,
    );
  }
}

/// The one place that decides whether a listing matches a search, a chip and
/// a destination, so Stays home and Explore all cannot disagree.
abstract final class StayFilter {
  /// [town] is a destination name such as "Jinja"; it matches the address
  /// text or the centre's city (resolved through [cityNames], code -> name).
  static bool matches(
    StayListing l, {
    StayGroup? group,
    String? town,
    String query = '',
    Map<String, String> cityNames = const {},
  }) {
    if (group != null && l.details.type?.group != group) return false;
    if (town != null && town.isNotEmpty) {
      final t = town.toLowerCase();
      final city = (cityNames[l.cityCode] ?? '').toLowerCase();
      if (!l.location.toLowerCase().contains(t) && city != t) return false;
    }
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return l.name.toLowerCase().contains(q) ||
        l.location.toLowerCase().contains(q) ||
        l.businessName.toLowerCase().contains(q) ||
        (l.details.type?.label.toLowerCase().contains(q) ?? false);
  }
}

// ── Room types ────────────────────────────────────────────────────

class StayRoomType {
  const StayRoomType({
    required this.id,
    required this.storeId,
    required this.name,
    required this.description,
    required this.pricePerNight,
    required this.roomsTotal,
    required this.maxGuests,
    required this.imageUrls,
    required this.isActive,
    this.isMonthly = false,
    this.deposit,
  });

  final String id;
  final String storeId;
  final String name;
  final String description;
  final int pricePerNight;
  final int roomsTotal;
  final int maxGuests;
  final List<String> imageUrls;
  final bool isActive;

  /// Monthly rentals keep their rent in [pricePerNight].
  final bool isMonthly;
  final int? deposit;

  String get unit => isMonthly ? '/ month' : '/ night';

  String? get coverUrl => imageUrls.isEmpty ? null : imageUrls.first;

  factory StayRoomType.fromMap(Map<String, dynamic> m) => StayRoomType(
        id: m['id'] as String,
        storeId: m['store_id'] as String,
        name: (m['name'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        pricePerNight: _asInt(m['price_per_night']),
        roomsTotal: _asInt(m['rooms_total']),
        maxGuests: _asInt(m['max_guests']),
        imageUrls: _asStrings(m['image_urls']),
        isActive: m['is_active'] == true,
        isMonthly: m['price_period'] == 'month',
        deposit: m['deposit'] == null ? null : _asInt(m['deposit']),
      );
}

// ── Bookings ──────────────────────────────────────────────────────

enum StayBookingStatus {
  pending('pending', 'Waiting for owner'),
  confirmed('confirmed', 'Confirmed'),
  declined('declined', 'Declined'),
  cancelled('cancelled', 'Cancelled'),
  expired('expired', 'Expired');

  const StayBookingStatus(this.key, this.label);

  final String key;
  final String label;

  static StayBookingStatus fromKey(String? key) {
    for (final s in values) {
      if (s.key == key) return s;
    }
    return StayBookingStatus.pending;
  }
}

class StayBooking {
  const StayBooking({
    required this.id,
    required this.bookingNo,
    required this.storeId,
    required this.roomTypeId,
    required this.guestName,
    required this.checkIn,
    required this.checkOut,
    required this.nights,
    required this.rooms,
    required this.adults,
    required this.total,
    required this.paymentMethod,
    required this.storedStatus,
    required this.expiresAt,
    required this.createdAt,
    this.guestPhone,
    this.roomTypeName = '',
    this.storeName = '',
    this.storeLogoUrl,
    this.storeCoverUrl,
    this.storeWhatsapp,
  });

  final String id;
  final int bookingNo;
  final String storeId;
  final String roomTypeId;
  final String guestName;
  final String? guestPhone;
  final DateTime checkIn;
  final DateTime checkOut;
  final int nights;
  final int rooms;
  final int adults;
  final int total;
  final String paymentMethod;
  final StayBookingStatus storedStatus;
  final DateTime expiresAt;
  final DateTime createdAt;
  final String roomTypeName;
  final String storeName;
  final String? storeLogoUrl;
  final String? storeCoverUrl;
  final String? storeWhatsapp;

  /// A pending request past its deadline reads as expired. The database
  /// refuses to confirm it as well, so no scheduled clean-up is needed.
  StayBookingStatus get status => storedStatus == StayBookingStatus.pending &&
          expiresAt.isBefore(DateTime.now())
      ? StayBookingStatus.expired
      : storedStatus;

  bool get isPayAtHotel => paymentMethod == 'pay_at_hotel';

  /// Still ahead of the guest: waiting, or confirmed and not yet over.
  bool get isUpcoming {
    final s = status;
    if (s == StayBookingStatus.pending) return true;
    return s == StayBookingStatus.confirmed && !checkOut.isBefore(stayToday());
  }

  bool get isPast =>
      status == StayBookingStatus.confirmed && checkOut.isBefore(stayToday());

  /// Declined, cancelled or expired.
  bool get isClosed =>
      status == StayBookingStatus.declined ||
      status == StayBookingStatus.cancelled ||
      status == StayBookingStatus.expired;

  /// Guest can cancel a waiting request, or a confirmed stay not yet begun.
  bool get canCancel =>
      status == StayBookingStatus.pending ||
      (status == StayBookingStatus.confirmed && checkIn.isAfter(stayToday()));

  factory StayBooking.fromMap(Map<String, dynamic> m) {
    final room = m['stay_room_types'];
    final store = m['stores'];
    return StayBooking(
      id: m['id'] as String,
      bookingNo: _asInt(m['booking_no']),
      storeId: m['store_id'] as String,
      roomTypeId: (m['room_type_id'] as String?) ?? '',
      guestName: (m['guest_name'] as String?) ?? 'Guest',
      guestPhone: m['guest_phone'] as String?,
      checkIn: _asDate(m['check_in']),
      checkOut: _asDate(m['check_out']),
      nights: _asInt(m['nights']),
      rooms: _asInt(m['rooms']),
      adults: _asInt(m['adults']),
      total: _asInt(m['total']),
      paymentMethod: (m['payment_method'] as String?) ?? 'pay_at_hotel',
      storedStatus: StayBookingStatus.fromKey(m['status'] as String?),
      expiresAt: DateTime.parse(m['expires_at'] as String).toLocal(),
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      roomTypeName: room is Map
          ? (room['name'] as String? ?? '')
          : ((m['tour_places'] as Map?)?['name'] as String? ?? ''),
      storeName: store is Map ? (store['name'] as String? ?? '') : '',
      storeLogoUrl: store is Map ? store['logo_url'] as String? : null,
      storeCoverUrl: store is Map ? store['cover_url'] as String? : null,
      storeWhatsapp: store is Map ? store['whatsapp'] as String? : null,
    );
  }
}

/// What the guest gets back after sending a request.
class StayRequested {
  const StayRequested({
    required this.id,
    required this.bookingNo,
    required this.total,
  });

  final String id;
  final int bookingNo;
  final int total;
}
