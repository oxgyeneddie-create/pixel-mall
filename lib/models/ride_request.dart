// lib/models/ride_request.dart
//
// Maps to public.ride_requests (sql/ride_requests.sql).
//
// No price is stored: fares are agreed between the rider and the passenger.

enum RideRequestStatus {
  sent,
  reviewing,
  confirmed,
  declined,
  cancelled,
  completed,
}

RideRequestStatus rideRequestStatusFrom(Object? value) {
  for (final s in RideRequestStatus.values) {
    if (s.name == value) return s;
  }
  return RideRequestStatus.sent;
}

extension RideRequestStatusX on RideRequestStatus {
  /// Still waiting on the rider.
  bool get isOpen =>
      this == RideRequestStatus.sent || this == RideRequestStatus.reviewing;

  /// What the passenger reads.
  String get passengerLabel => switch (this) {
        RideRequestStatus.sent => 'Request sent',
        RideRequestStatus.reviewing => 'Request under review',
        RideRequestStatus.confirmed => 'Request confirmed',
        RideRequestStatus.declined => 'Request declined',
        RideRequestStatus.cancelled => 'Request cancelled',
        RideRequestStatus.completed => 'Ride completed',
      };

  /// What the rider reads.
  String get riderLabel => switch (this) {
        RideRequestStatus.sent => 'New',
        RideRequestStatus.reviewing => 'Under review',
        RideRequestStatus.confirmed => 'Confirmed',
        RideRequestStatus.declined => 'Declined',
        RideRequestStatus.cancelled => 'Cancelled',
        RideRequestStatus.completed => 'Completed',
      };
}

class RideRequest {
  const RideRequest({
    required this.id,
    required this.storeId,
    required this.passengerName,
    required this.pickup,
    required this.destination,
    required this.status,
    required this.createdAt,
    this.passengerPhone,
    this.note,
  });

  final String id;
  final String storeId;
  final String passengerName;
  final String? passengerPhone;
  final String pickup;
  final String destination;
  final String? note;
  final RideRequestStatus status;
  final DateTime createdAt;

  factory RideRequest.fromMap(Map<String, dynamic> m) {
    String? text(String key) {
      final v = m[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return RideRequest(
      id: m['id'] as String,
      storeId: m['store_id'] as String,
      passengerName: text('passenger_name') ?? 'Passenger',
      passengerPhone: text('passenger_phone'),
      pickup: text('pickup') ?? '',
      destination: text('destination') ?? '',
      note: text('note'),
      status: rideRequestStatusFrom(m['status']),
      createdAt:
          DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
    );
  }
}
