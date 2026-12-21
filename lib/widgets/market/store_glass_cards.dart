// lib/widgets/market/store_glass_cards.dart
//
// Glass store cards, in three sizes:
//
//   StorePopularCard   big portrait   Market "Popular Shops", Explore popular
//   StoreNearbyCard    small wide     Explore "Shops in your area"
//   StoreCategoryCard  medium         Explore category rows
//
// All three put the seller's cover photo behind a frosted panel. The glass is
// a flat translucent white fill with a thin light border. There is no
// BackdropFilter, so a screen full of cards scrolls smoothly on a low-end
// phone. Panel opacity is higher than a blurred glass would need because
// the text on it is dark and must stay readable on any photo.
//
// Cards read a raw Supabase map: id, name, logo_url, cover_url, rating,
// review_count, description (the about line), city_code and, for nearby
// stores, distance_km.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

enum StoreCardKind { popular, nearby, category }

/// Shared look and small formatters.
class StoreGlass {
  StoreGlass._();

  static const Color fill = Color(0x73FFFFFF); // white, about 45%
  static const Color strongFill = Color(0x8CFFFFFF); // white, about 55%
  static const Color line = Color(0x99FFFFFF);
  static const Color ink = Color(0xFF1F1F1F);
  static const Color star = Color(0xFFFFC244);

  static const List<Color> _palette = [
    Color(0xFF5E3A5A),
    Color(0xFF6B4226),
    Color(0xFF14532D),
    Color(0xFFB4532A),
    Color(0xFF334155),
    Color(0xFF0F766E),
    Color(0xFF6D28D9),
    Color(0xFF7F1D1D),
  ];

  /// Soft colour shown when a store has no cover. Stable per store id.
  static Color tintFor(String id) {
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum = (sum + unit) & 0x7fffffff;
    }
    return Color.alphaBlend(
      Colors.white.withValues(alpha: 0.45),
      _palette[sum % _palette.length],
    );
  }

  static String ratingLabel(Map<String, dynamic> shop) {
    final reviews = (shop['review_count'] as num?)?.toInt() ?? 0;
    final rating = (shop['rating'] as num?)?.toDouble() ?? 0.0;
    return reviews > 0 ? rating.toStringAsFixed(1) : 'New';
  }

  static String cityLabel(
    Map<String, dynamic> shop,
    Map<String, String> cityNames,
  ) {
    final code = shop['city_code'] as String?;
    if (code == null) return '';
    return cityNames[code] ?? code;
  }

  static String aboutLabel(Map<String, dynamic> shop) =>
      (shop['description'] as String?)?.trim().replaceAll('\n', ' ') ?? '';

  /// "850 m away" under a kilometre, "1.2 km away" above it.
  static String distanceLabel(num km) {
    if (km < 1) {
      final metres = ((km * 1000) / 10).round() * 10;
      return '${metres < 10 ? 10 : metres} m away';
    }
    return '${km.toStringAsFixed(1)} km away';
  }
}

// ─────────────────────────────────────────
//  POPULAR (big)
// ─────────────────────────────────────────

class StorePopularCard extends StatelessWidget {
  const StorePopularCard({
    super.key,
    required this.shop,
    required this.cityName,
    this.onTap,
  });

  static const double width = 150;
  static const double height = 210;

  static const double _radius = 16;
  static const double _bandHeight = 34;
  static const double _panelHeight = 62;

  final Map<String, dynamic> shop;
  final String cityName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';
    final about = StoreGlass.aboutLabel(shop);
    const corners = BorderRadius.vertical(top: Radius.circular(_radius));

    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: RepaintBoundary(
            child: SizedBox(
              width: width,
              height: height,
              child: ClipRRect(
                borderRadius: corners,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: StoreGlass.line),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _Cover(
                        url: shop['cover_url'] as String?,
                        tint: StoreGlass.tintFor(id),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: _bandHeight,
                        child: _GlassBand(
                          borderOnBottom: true,
                          child: Center(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: StoreGlass.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: _panelHeight,
                        child: _GlassBand(
                          borderOnBottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                            child: Column(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _Logo(
                                      url: shop['logo_url'] as String?,
                                      name: name,
                                      id: id,
                                      size: 28,
                                      radius: 14,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        cityName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: StoreGlass.ink,
                                        ),
                                      ),
                                    ),
                                    _Rating(label: StoreGlass.ratingLabel(shop)),
                                  ],
                                ),
                                if (about.isNotEmpty)
                                  Text(
                                    about,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: PixelColors.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  NEARBY (small, wide)
// ─────────────────────────────────────────

class StoreNearbyCard extends StatelessWidget {
  const StoreNearbyCard({
    super.key,
    required this.shop,
    required this.cityName,
    this.onTap,
  });

  static const double width = 190;
  static const double height = 104;

  static const double _radius = 14;

  final Map<String, dynamic> shop;
  final String cityName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';
    final about = StoreGlass.aboutLabel(shop);
    final km = shop['distance_km'] as num?;
    final corners = BorderRadius.circular(_radius);

    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: RepaintBoundary(
            child: SizedBox(
              width: width,
              height: height,
              child: ClipRRect(
                borderRadius: corners,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: StoreGlass.line),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _Cover(
                        url: shop['cover_url'] as String?,
                        tint: StoreGlass.tintFor(id),
                        memCacheWidth: 300,
                      ),
                      const ColoredBox(color: StoreGlass.strongFill),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 62,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _Logo(
                                    url: shop['logo_url'] as String?,
                                    name: name,
                                    id: id,
                                    size: 62,
                                    radius: 12,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: StoreGlass.ink,
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            _Rating(
                                              label:
                                                  StoreGlass.ratingLabel(shop),
                                            ),
                                            if (km != null) ...[
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  StoreGlass.distanceLabel(km),
                                                  maxLines: 1,
                                                  textAlign: TextAlign.end,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight:
                                                        FontWeight.w500,
                                                    color: PixelColors.primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          cityName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: StoreGlass.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(
                              height: 1,
                              width: double.infinity,
                              child: ColoredBox(color: StoreGlass.line),
                            ),
                            SizedBox(
                              height: 15,
                              child: about.isEmpty
                                  ? null
                                  : Text(
                                      about,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: PixelColors.primary,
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
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  CATEGORY (medium)
// ─────────────────────────────────────────

class StoreCategoryCard extends StatelessWidget {
  const StoreCategoryCard({
    super.key,
    required this.shop,
    required this.cityName,
    this.onTap,
  });

  static const double width = 112;
  static const double height = 128;

  static const double _radius = 14;
  static const double _bandHeight = 26;
  static const double _panelHeight = 38;

  final Map<String, dynamic> shop;
  final String cityName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';
    const corners = BorderRadius.vertical(top: Radius.circular(_radius));

    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: RepaintBoundary(
            child: SizedBox(
              width: width,
              height: height,
              child: ClipRRect(
                borderRadius: corners,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    border: Border.all(color: StoreGlass.line),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _Cover(
                        url: shop['cover_url'] as String?,
                        tint: StoreGlass.tintFor(id),
                        memCacheWidth: 300,
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: _bandHeight,
                        child: _GlassBand(
                          borderOnBottom: true,
                          child: Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: StoreGlass.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: _panelHeight,
                        child: _GlassBand(
                          borderOnBottom: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Column(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceEvenly,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cityName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: StoreGlass.ink,
                                  ),
                                ),
                                _Rating(label: StoreGlass.ratingLabel(shop)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ROW
// ─────────────────────────────────────────

/// Horizontal row of one card size. [cityNames] maps city code to name; pass
/// an empty map while it loads and the code is shown instead.
class StoreCardRow extends StatelessWidget {
  const StoreCardRow({
    super.key,
    required this.stores,
    required this.kind,
    required this.cityNames,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> stores;
  final StoreCardKind kind;
  final Map<String, String> cityNames;
  final ValueChanged<String> onOpen;

  /// Card height plus the list's 4px vertical padding top and bottom. Used
  /// by loading placeholders so a section does not jump.
  static double heightFor(StoreCardKind kind) {
    final card = switch (kind) {
      StoreCardKind.popular => StorePopularCard.height,
      StoreCardKind.nearby => StoreNearbyCard.height,
      StoreCardKind.category => StoreCategoryCard.height,
    };
    return card + 8;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: heightFor(kind),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: stores.length,
        itemBuilder: (context, i) {
          final shop = stores[i];
          final city = StoreGlass.cityLabel(shop, cityNames);
          void open() => onOpen(shop['id'] as String);

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: switch (kind) {
              StoreCardKind.popular =>
                StorePopularCard(shop: shop, cityName: city, onTap: open),
              StoreCardKind.nearby =>
                StoreNearbyCard(shop: shop, cityName: city, onTap: open),
              StoreCardKind.category =>
                StoreCategoryCard(shop: shop, cityName: city, onTap: open),
            },
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SHARED PIECES
// ─────────────────────────────────────────

/// Translucent white panel with a light edge on the side facing the photo.
class _GlassBand extends StatelessWidget {
  const _GlassBand({required this.child, required this.borderOnBottom});

  final Widget child;
  final bool borderOnBottom;

  @override
  Widget build(BuildContext context) {
    const edge = BorderSide(color: StoreGlass.line);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: StoreGlass.fill,
        border: borderOnBottom
            ? const Border(bottom: edge)
            : const Border(top: edge),
      ),
      child: child,
    );
  }
}

/// Cover photo filling its parent, decoded at a capped width so a full
/// resolution upload is not held in memory for a small tile.
class _Cover extends StatelessWidget {
  const _Cover({
    required this.url,
    required this.tint,
    this.memCacheWidth = 400,
  });

  final String? url;
  final Color tint;
  final int memCacheWidth;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(color: tint);
    final imageUrl = url;
    if (imageUrl == null || imageUrl.isEmpty) return fallback;

    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.cover,
      memCacheWidth: memCacheWidth,
      placeholder: (_, __) => fallback,
      errorWidget: (_, __, ___) => fallback,
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({
    required this.url,
    required this.name,
    required this.id,
    required this.size,
    required this.radius,
  });

  final String? url;
  final String name;
  final String id;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final fallback = ColoredBox(
      color: StoreGlass.tintFor(id),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
            color: StoreGlass.ink,
          ),
        ),
      ),
    );

    final imageUrl = url;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: imageUrl == null || imageUrl.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                memCacheWidth: 160,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star, size: 13, color: StoreGlass.star),
        const SizedBox(width: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: StoreGlass.ink,
          ),
        ),
      ],
    );
  }
}