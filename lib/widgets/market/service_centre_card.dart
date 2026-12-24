// lib/widgets/market/service_centre_card.dart
//
// Wide card for one service centre: the cover photo fills the card
// behind a blur, the square DP sits on the left and the details
// (name, rating, location, starting price) sit on the right.
//
// Takes the raw row from serviceCentresProvider. Text is always white
// because it sits on a dark scrim, so the card reads the same in light
// and dark mode.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../utils/currency_format.dart';
import '../../utils/photo_shape.dart';

class ServiceCentreCard extends StatelessWidget {
  const ServiceCentreCard({
    super.key,
    required this.centre,
    required this.onTap,
  });

  final Map<String, dynamic> centre;
  final VoidCallback onTap;

  static const double height = 128;
  static const double _dpSize = 88;

  @override
  Widget build(BuildContext context) {
    final name = (centre['name'] as String?)?.trim();
    final logo = centre['logo_url'] as String?;
    final cover = centre['cover_url'] as String?;
    final location = (centre['location'] as String?)?.trim();
    final rating = (centre['rating'] as num?)?.toDouble() ?? 0;
    final reviews = (centre['review_count'] as num?)?.toInt() ?? 0;
    final price = centre['starting_price'] as num?;

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFF14213D),
            borderRadius: BorderRadius.circular(kPhotoRadius),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover != null && cover.isNotEmpty)
                ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 10,
                    sigmaY: 10,
                    tileMode: TileMode.clamp,
                  ),
                  child: CachedNetworkImage(
                    imageUrl: cover,
                    fit: BoxFit.cover,
                    memCacheWidth: 600,
                    fadeInDuration: Duration.zero,
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              // Scrim keeps the text readable on any photo.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0x99000000), Color(0x59000000)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    _Dp(url: logo, name: name),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name == null || name.isEmpty
                                ? 'Service centre'
                                : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded,
                                  size: 16, color: Color(0xFFFFC107)),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  reviews == 0
                                      ? 'No reviews yet'
                                      : '${rating.toStringAsFixed(1)} ($reviews)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (location != null && location.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined,
                                    size: 15, color: Colors.white70),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    location,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (price != null && price > 0) ...[
                            const SizedBox(height: 5),
                            Text(
                              'From ${formatUgx(price)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ],
                      ),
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

class _Dp extends StatelessWidget {
  const _Dp({required this.url, required this.name});

  final String? url;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final initial = (name != null && name!.isNotEmpty)
        ? name!.characters.first.toUpperCase()
        : '?';

    return Container(
      width: ServiceCentreCard._dpSize,
      height: ServiceCentreCard._dpSize,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF6B4226),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: (url != null && url!.isNotEmpty)
          ? CachedNetworkImage(
              imageUrl: url!,
              fit: BoxFit.cover,
              memCacheWidth: 240,
              fadeInDuration: Duration.zero,
              errorWidget: (_, __, ___) => _Initial(initial),
            )
          : _Initial(initial),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial(this.letter);

  final String letter;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        letter,
        style: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}