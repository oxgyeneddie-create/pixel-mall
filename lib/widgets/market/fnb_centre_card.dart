// lib/widgets/market/fnb_centre_card.dart
//
// Card for one Food & Beverages centre, shown two to a row: the cover photo
// softly blurred behind, the centre's picture in a white frame, then name,
// rating, location and starting price.
//
// Takes the raw row from serviceCentresProvider. With no cover the DP is
// used for the blurred background, and the other way round.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';

import '../../utils/currency_format.dart';
import '../../utils/photo_shape.dart';

class FnbCentreCard extends StatelessWidget {
  /// The inner photo: the card's curve, less the 10px padding around it.
  static const _frame =
      BorderRadius.vertical(top: Radius.circular(kPhotoRadius - 10));

  const FnbCentreCard({super.key, required this.centre, required this.onTap});

  final Map<String, dynamic> centre;
  final VoidCallback onTap;

  static const Color _walnut = Color(0xFF6B4226);

  static String? _url(Object? value) {
    final s = (value as String?)?.trim() ?? '';
    return s.isEmpty ? null : s;
  }

  Widget _photo(String? url, {required int cacheWidth}) {
    const empty = ColoredBox(
      color: _walnut,
      child: Center(
        child: Icon(Icons.restaurant_outlined, color: Colors.white38),
      ),
    );
    if (url == null) return empty;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      fadeInDuration: Duration.zero,
      errorWidget: (_, url, error) {
        debugPrint('FnbCentreCard image failed: $url: $error');
        return empty;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final raw = (centre['name'] as String?)?.trim() ?? '';
    final name = raw.isEmpty ? 'Service centre' : raw;
    final logo = _url(centre['logo_url']);
    final cover = _url(centre['cover_url']);
    final location = (centre['location'] as String?)?.trim() ?? '';
    final rating = (centre['rating'] as num?)?.toDouble() ?? 0;
    final reviews = (centre['review_count'] as num?)?.toInt() ?? 0;
    final price = centre['starting_price'] as num?;
    final stars = reviews == 0
        ? 'No reviews yet'
        : '${rating.toStringAsFixed(1)} ($reviews)';
    final from =
        price != null && price > 0 ? 'From ${formatUgx(price)}' : null;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Semantics(
        button: true,
        label: [
          name,
          stars,
          if (location.isNotEmpty) location,
          if (from != null) from,
        ].join(', '),
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kPhotoRadius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: 2.5,
                      sigmaY: 2.5,
                      tileMode: TileMode.clamp,
                    ),
                    child: _photo(cover ?? logo, cacheWidth: 360),
                  ),
                  // Keeps the white text readable on a bright photo.
                  const ColoredBox(color: Color(0x73000000)),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white, width: 2),
                              borderRadius: _frame,
                            ),
                            child: ClipRRect(
                              borderRadius: _frame,
                              child: _photo(logo ?? cover, cacheWidth: 400),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _line(name, size: 15, weight: FontWeight.w800),
                        const SizedBox(height: 3),
                        _line(
                          stars,
                          icon: Icons.star_rounded,
                          iconColor: const Color(0xFFFFC107),
                        ),
                        if (location.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          _line(location, icon: Icons.location_on_outlined),
                        ],
                        if (from != null) ...[
                          const SizedBox(height: 4),
                          _line(from, size: 13, weight: FontWeight.w800),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One line of white text, with an optional small icon in front.
  Widget _line(
    String text, {
    IconData? icon,
    Color iconColor = Colors.white70,
    double size = 12,
    FontWeight weight = FontWeight.w600,
  }) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 3),
        ],
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size,
              height: 1.2,
              fontWeight: weight,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}