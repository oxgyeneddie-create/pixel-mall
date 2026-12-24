// lib/widgets/service/ride_card.dart
//
// The rider card on the Rides list.
//
// People pick a rider by the face and the vehicle before anything else, so
// the card leads with both: the cover is the vehicle photo, and the profile
// photo is the rider's face, a circle sitting on the bottom edge of the
// cover (the same look as the store cards). A centre with only one photo
// shows it big and skips the circle.
//
// Fares are negotiated, so the card says "Negotiable" instead of a price.
// Tapping anywhere on the card, or the View profile button, opens the
// rider's page.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../models/directory_models.dart';
import '../../utils/stay_theme.dart';
import '../../utils/photo_shape.dart';

class RideCard extends StatelessWidget {
  const RideCard({
    super.key,
    required this.listing,
    required this.onOpen,
    this.distanceKm,
  });

  final DirectoryListing listing;
  final VoidCallback onOpen;

  /// Straight-line distance from the person, when their location is known.
  final double? distanceKm;

  static const double _coverHeight = 190;
  static const double _faceSize = 68;

  static String distanceLabel(double km) {
    if (km < 1) return '${(km * 1000).round()} m away';
    if (km < 10) return '${km.toStringAsFixed(1)} km away';
    return '${km.round()} km away';
  }

  bool _has(String? url) => url != null && url.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ride = listing.ride;

    // Vehicle photo first; the profile photo fills in when there is no cover.
    final big = _has(listing.coverUrl) ? listing.coverUrl : listing.logoUrl;
    final showFace = _has(listing.coverUrl) && _has(listing.logoUrl);

    final tags = <String>[
      if (ride.type != null) ride.type!.label,
      if (ride.vehicle.isNotEmpty) ride.vehicle,
      if (ride.plate.isNotEmpty) ride.plate,
      if (ride.delivery && ride.type != RideType.delivery) 'Does deliveries',
    ];
    final place = ride.area.isNotEmpty ? ride.area : listing.location;
    final rated = listing.rating > 0;

    final good = isDark ? const Color(0xFF8FD9A4) : const Color(0xFF1E5B2C);
    final goodBg = isDark ? const Color(0xFF173222) : const Color(0xFFDDF0DF);
    final quiet = isDark ? const Color(0xFFC9BDB1) : const Color(0xFF4A4036);
    final quietBg = isDark ? const Color(0xFF2E2622) : const Color(0xFFE6E0D7);

    Widget pill({
      required String text,
      required Color fg,
      required Color bg,
      bool dot = false,
    }) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                text,
                style: p.meta.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Material(
        color: p.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border),
        ),
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cover, with the face circle hanging over its bottom edge.
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    height: _coverHeight,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_has(big))
                          CachedNetworkImage(
                            imageUrl: big!,
                            fit: BoxFit.cover,
                            memCacheWidth: 800,
                            placeholder: (_, __) =>
                                const ColoredBox(color: Color(0xFF3B2A1E)),
                            errorWidget: (_, __, ___) =>
                                const ColoredBox(color: Color(0xFF3B2A1E)),
                          )
                        else
                          ColoredBox(
                            color: const Color(0xFF3B2A1E),
                            child: Center(
                              child: Icon(
                                ride.type?.icon ?? Icons.local_taxi_outlined,
                                size: 44,
                                color: Colors.white30,
                              ),
                            ),
                          ),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: pill(
                            text: ride.available ? 'Available' : 'Offline',
                            fg: ride.available ? good : quiet,
                            bg: ride.available ? goodBg : quietBg,
                            dot: true,
                          ),
                        ),
                        if (distanceKm != null)
                          Positioned(
                            top: 12,
                            left: 12,
                            child: pill(
                              text: distanceLabel(distanceKm!),
                              fg: p.text,
                              bg: p.surface,
                            ),
                          ),
                      ],
                    ),
                  ),
                  SheetLip(color: p.surface),
                  if (showFace)
                    Positioned(
                      left: 16,
                      bottom: -_faceSize / 2,
                      child: Container(
                        width: _faceSize,
                        height: _faceSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.chip,
                          border: Border.all(color: p.surface, width: 3),
                        ),
                        child: ClipOval(
                          child: CachedNetworkImage(
                            imageUrl: listing.logoUrl!,
                            fit: BoxFit.cover,
                            memCacheWidth: 200,
                            errorWidget: (_, __, ___) =>
                                Icon(Icons.person_outline, color: p.muted),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  showFace ? _faceSize / 2 + 10 : 14,
                  16,
                  14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                listing.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: p.h2,
                              ),
                              if (place.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Row(
                                    children: [
                                      Icon(Icons.place_outlined,
                                          size: 15, color: p.muted),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          place,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: p.meta,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (rated || listing.isNew) ...[
                              Icon(Icons.star_rounded,
                                  size: 18, color: p.accent),
                              const SizedBox(width: 3),
                              Text(
                                rated
                                    ? listing.rating.toStringAsFixed(1)
                                    : 'New',
                                style: p.bodyBold.copyWith(fontSize: 14),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [for (final t in tags) _Tag(label: t)],
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(Icons.payments_outlined, size: 18, color: p.muted),
                        const SizedBox(width: 6),
                        Text(
                          'Negotiable',
                          style: p.bodyBold.copyWith(fontSize: 14),
                        ),
                        const Spacer(),
                        FilledButton(
                          onPressed: onOpen,
                          style: FilledButton.styleFrom(
                            backgroundColor: p.accent,
                            foregroundColor: p.onAccent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'View profile',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.chip,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: p.meta.copyWith(fontSize: 12, color: p.text),
      ),
    );
  }
}
