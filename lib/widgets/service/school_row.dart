// lib/widgets/service/school_row.dart
//
// One school in the Education list. A flat row on the page background (the
// same rule as the Profile menu: no white card boxes on lists), with the
// picture on the left and the details on the right:
//
//   ┌────────┐  School name (up to two lines)
//   │ photo  │  Place · 2.3 km away
//   └────────┘  Nursery · Primary
//               UGX 300,000 – 450,000 per term
//               ★ 4.6 (12)  /  New
//
// The picture is never stretched into a tall banner. A school logo or crest
// is shown whole (BoxFit.contain on a light tile), because cropping a crest
// cuts the school's own name in half. A building photo fills the small tile
// (BoxFit.cover); the tile is a little wider than tall so little is lost, and
// the full photo is one tap away on the school page.
//
// Rides keeps using DirectoryCard; nothing shared was changed.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../models/directory_models.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';

class SchoolRow extends StatelessWidget {
  const SchoolRow({
    super.key,
    required this.listing,
    required this.onTap,
    this.distanceKm,
  });

  final DirectoryListing listing;
  final VoidCallback onTap;

  /// Straight-line distance from the person, when their location is known.
  final double? distanceKm;

  /// "850 m away", "2.3 km away", "14 km away".
  static String distanceLabel(double km) {
    if (km < 1) return '${(km * 1000).round()} m away';
    if (km < 10) return '${km.toStringAsFixed(1)} km away';
    return '${km.round()} km away';
  }

  /// "UGX 300,000 – 450,000 per term", "UGX 300,000 per term", or null when
  /// the school has not given fees.
  static String? feeLine(EducationDetails e) {
    final a = e.feeMin;
    final b = e.feeMax;
    if (a == null && b == null) return null;
    if (a == null || b == null || a == b) {
      return '${formatUgx((a ?? b)!)} per term';
    }
    final lo = a < b ? a : b;
    final hi = a < b ? b : a;
    final hiDigits = formatUgx(hi).replaceFirst('UGX ', '');
    return '${formatUgx(lo)} – $hiDigits per term';
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final levels = [for (final l in listing.education.ordered) l.label];
    final fees = feeLine(listing.education);
    final km = distanceKm;

    final place = [
      if (listing.location.isNotEmpty) listing.location,
      if (km != null) distanceLabel(km),
    ].join(' · ');

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumb(listing: listing),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: p.h2.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        height: 1.25,
                      ),
                    ),
                    if (place.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.place_outlined, size: 14, color: p.muted),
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
                    ],
                    if (levels.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        levels.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: p.meta.copyWith(
                          color: p.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (fees != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        fees,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: p.meta,
                      ),
                    ],
                    const SizedBox(height: 8),
                    _RatingLine(listing: listing),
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

/// "★ 4.6 (12)" once a school has reviews; a plain "New" pill before that.
/// No star on "New", so it cannot be read as a rating.
class _RatingLine extends StatelessWidget {
  const _RatingLine({required this.listing});

  final DirectoryListing listing;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);

    if (listing.rating <= 0 && !listing.isNew) {
      return const SizedBox.shrink();
    }

    if (listing.rating <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: p.chip,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'New',
          style: p.meta.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: p.text,
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 16, color: p.accent),
        const SizedBox(width: 3),
        Text(
          listing.rating.toStringAsFixed(1),
          style: p.bodyBold.copyWith(fontSize: 13),
        ),
        if (listing.reviewCount > 0) ...[
          const SizedBox(width: 4),
          Text('(${listing.reviewCount})',
              style: p.meta.copyWith(fontSize: 12)),
        ],
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.listing});

  final DirectoryListing listing;

  static const double _width = 104;
  static const double _height = 92;
  static const double _radius = 14;

  /// Logos are drawn for a white background, so they sit on a light tile in
  /// both light and dark mode instead of vanishing into the dark page.
  static const Color _logoTile = Color(0xFFFFFCF7);

  bool _has(String? url) => url != null && url.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final logo = listing.logoUrl;
    final cover = listing.coverUrl;

    Widget empty() => ColoredBox(
          color: p.chip,
          child: Center(
            child: Icon(Icons.school_outlined, size: 30, color: p.muted),
          ),
        );

    final Widget content;
    if (_has(logo)) {
      content = ColoredBox(
        color: _logoTile,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: CachedNetworkImage(
            imageUrl: logo!,
            fit: BoxFit.contain,
            memCacheWidth: 320,
            placeholder: (_, __) => const SizedBox.shrink(),
            errorWidget: (_, __, ___) => empty(),
          ),
        ),
      );
    } else if (_has(cover)) {
      content = CachedNetworkImage(
        imageUrl: cover!,
        fit: BoxFit.cover,
        memCacheWidth: 320,
        placeholder: (_, __) => ColoredBox(color: p.chip),
        errorWidget: (_, __, ___) => empty(),
      );
    } else {
      content = empty();
    }

    return ExcludeSemantics(
      child: Container(
        width: _width,
        height: _height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}
