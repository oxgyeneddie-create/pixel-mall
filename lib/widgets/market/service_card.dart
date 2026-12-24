// lib/widgets/market/service_card.dart
//
// The one wide card every service uses, wherever it appears (Market,
// Talent, lists): the cover photo fills the card behind a blur, a
// square DP sits on the left and the details sit on the right.
// Compact on purpose: four short lines (title, meta, rating, price).
//
// It takes plain strings, so a service centre and a posted service can
// both feed it without it knowing about either data shape. Text is
// always white because it sits on a dark scrim, so the card reads the
// same in light and dark mode.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.title,
    required this.ratingText,
    required this.onTap,
    this.subtitle,
    this.location,
    this.priceText,
    this.coverUrl,
    this.dpUrl,
  });

  final String title;

  /// Optional line under the title, e.g. who offers the service.
  final String? subtitle;
  final String ratingText;
  final String? location;
  final String? priceText;
  final String? coverUrl;
  final String? dpUrl;
  final VoidCallback onTap;

  static const double height = 104;
  static const double _dpSize = 72;

  @override
  Widget build(BuildContext context) {
    final cover = coverUrl;
    // One meta line: "by Name · Place", or whichever half exists.
    final meta = [subtitle, location]
        .map((e) => e?.trim() ?? '')
        .where((e) => e.isNotEmpty)
        .join(' · ');

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFF14213D),
            borderRadius: BorderRadius.circular(18),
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
                    _Dp(url: dpUrl, name: title),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded,
                                  size: 15, color: Color(0xFFFFC107)),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  ratingText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (priceText != null && priceText!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              priceText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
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
  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first;

    Widget initial() => Center(
          child: Text(
            letter.toUpperCase(),
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        );

    return Container(
      width: ServiceCard._dpSize,
      height: ServiceCard._dpSize,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF6B4226),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: (url != null && url!.isNotEmpty)
          ? CachedNetworkImage(
              imageUrl: url!,
              fit: BoxFit.cover,
              memCacheWidth: 240,
              fadeInDuration: Duration.zero,
              errorWidget: (_, __, ___) => initial(),
            )
          : initial(),
    );
  }
}
