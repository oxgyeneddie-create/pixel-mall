// lib/view/stays/stay_listing_card.dart
//
// The stay card used on Explore all: the stay's profile photo fills the top
// and turns to frosted glass at the bottom, carrying the name and place (the
// same look as the Market store cards). Below it, the details a guest scans
// first: rating, a few amenities, how they pay, and the lowest price a night.
//
// Photo height is fixed (190); the details block grows with its content.

import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import 'stay_widgets.dart';
import '../../utils/photo_shape.dart';

class StayListingCard extends StatelessWidget {
  const StayListingCard({
    super.key,
    required this.listing,
    required this.onTap,
  });

  final StayListing listing;
  final VoidCallback onTap;

  static const double _photoHeight = 190;
  static const int _amenitiesShown = 3;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rated = listing.rating > 0;
    final amenities = listing.details.amenities;
    final extra = amenities.length - _amenitiesShown;
    final type = listing.details.type;
    final good = isDark ? const Color(0xFF8FD9A4) : const Color(0xFF1E5B2C);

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
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: _photoHeight,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    StayFrostedPhoto(
                      url: listing.photoUrl,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (type != null)
                              Text(
                                type.label.toUpperCase(),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white70,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              listing.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                color: Colors.white,
                              ),
                            ),
                            if (listing.businessName.isNotEmpty)
                              Text(
                                'Part of ${listing.businessName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                              ),
                            if (listing.location.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.place_outlined,
                                      size: 15,
                                      color: Colors.white70,
                                    ),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        listing.location,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 13,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SheetLip(color: p.surface),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (rated || listing.isNew) ...[
                          Icon(Icons.star_rounded, size: 18, color: p.accent),
                          const SizedBox(width: 4),
                          Text(
                            rated ? listing.rating.toStringAsFixed(1) : 'New',
                            style: p.bodyBold.copyWith(fontSize: 14),
                          ),
                        ],
                        if (listing.reviewCount > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            '${listing.reviewCount} '
                            '${listing.reviewCount == 1 ? 'review' : 'reviews'}',
                            style: p.meta,
                          ),
                        ],
                      ],
                    ),
                    if (amenities.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final a in amenities.take(_amenitiesShown))
                            _AmenityTag(label: a),
                          if (extra > 0) _AmenityTag(label: '+$extra'),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(Icons.check_rounded, size: 16, color: good),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'No prepayment needed',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: p.meta.copyWith(color: good),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              listing.fromPrice == null
                                  ? 'Ask for price'
                                  : formatUgx(listing.fromPrice!),
                              style: p.h2.copyWith(fontSize: 18),
                            ),
                            if (listing.fromPrice != null) Text(
                              listing.fromMonthly ? 'per month' : 'per night',
                              style: p.meta,
                            ),
                          ],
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

class _AmenityTag extends StatelessWidget {
  const _AmenityTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border),
      ),
      child: Text(label, style: p.meta.copyWith(fontSize: 12, color: p.text)),
    );
  }
}
