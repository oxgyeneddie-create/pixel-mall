// lib/widgets/market/store_cards.dart
//
// Store cards in three sizes. Photo on top, plain details below it:
// name, rating with review count, location and (for nearby stores) distance.
//
//   StorePopularCard   big      Market "Popular Shops", Explore popular
//   StoreNearbyCard    small    Explore "Shops in your area"
//   StoreCategoryCard  medium   Explore category rows
//
// Cards read a raw Supabase map: id, name, logo_url, cover_url, rating,
// review_count, city_code and, for nearby stores, distance_km.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'market_cards.dart' show MarketCardColors;

enum StoreCardKind { popular, nearby, category }

/// Small formatters shared by the cards.
class StoreCardText {
  StoreCardText._();

  static const Color star = Color(0xFFFFC244);

  static const List<Color> _palette = [
    Color(0xFF2563EB),
    Color(0xFF6B4226),
    Color(0xFF14532D),
    Color(0xFFB4532A),
    Color(0xFF334155),
    Color(0xFF0F766E),
    Color(0xFF6D28D9),
    Color(0xFF7F1D1D),
  ];

  /// Soft colour shown when a store has no photo. Stable per store id.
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

  /// "3.5 (2)", or "New" for a store with no reviews yet.
  static String ratingLabel(Map<String, dynamic> shop) {
    final reviews = (shop['review_count'] as num?)?.toInt() ?? 0;
    final rating = (shop['rating'] as num?)?.toDouble() ?? 0.0;
    return reviews > 0 ? '${rating.toStringAsFixed(1)} ($reviews)' : 'New';
  }

  static String cityLabel(
    Map<String, dynamic> shop,
    Map<String, String> cityNames,
  ) {
    final code = shop['city_code'] as String?;
    if (code == null) return '';
    return cityNames[code] ?? code;
  }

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
    required this.isDark,
    this.onTap,
  });

  static const double width = 150;
  static const double height = 200;

  static const double _photoHeight = 126;

  final Map<String, dynamic> shop;
  final String cityName;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';

    return _CardShell(
      width: width,
      height: height,
      isDark: isDark,
      name: name,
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
                _Photo(
                  url: shop['cover_url'] as String?,
                  tint: StoreCardText.tintFor(id),
                ),
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: _Logo(
                    url: shop['logo_url'] as String?,
                    name: name,
                    id: id,
                    size: 30,
                    radius: 15,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Name(name: name, isDark: isDark, fontSize: 13),
                  _Rating(label: StoreCardText.ratingLabel(shop), isDark: isDark),
                  _Place(city: cityName, isDark: isDark),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  NEARBY (small)
// ─────────────────────────────────────────

class StoreNearbyCard extends StatelessWidget {
  const StoreNearbyCard({
    super.key,
    required this.shop,
    required this.cityName,
    required this.isDark,
    this.onTap,
  });

  static const double width = 220;
  static const double height = 84;

  final Map<String, dynamic> shop;
  final String cityName;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';
    final km = shop['distance_km'] as num?;

    return _CardShell(
      width: width,
      height: height,
      isDark: isDark,
      name: name,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            _Logo(
              url: shop['logo_url'] as String?,
              name: name,
              id: id,
              size: 64,
              radius: 12,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Name(name: name, isDark: isDark, fontSize: 13),
                  _Rating(label: StoreCardText.ratingLabel(shop), isDark: isDark),
                  _Place(
                    city: cityName,
                    distance: km == null ? null : StoreCardText.distanceLabel(km),
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ],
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
    required this.isDark,
    this.onTap,
  });

  static const double width = 112;
  static const double height = 132;

  static const double _photoHeight = 70;

  final Map<String, dynamic> shop;
  final String cityName;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';

    return _CardShell(
      width: width,
      height: height,
      isDark: isDark,
      name: name,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _photoHeight,
            width: double.infinity,
            child: _Photo(
              url: shop['cover_url'] as String?,
              tint: StoreCardText.tintFor(id),
              memCacheWidth: 300,
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Name(name: name, isDark: isDark, fontSize: 12),
                  _Rating(label: StoreCardText.ratingLabel(shop), isDark: isDark),
                  _Place(city: cityName, isDark: isDark),
                ],
              ),
            ),
          ),
        ],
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: heightFor(kind),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: stores.length,
        itemBuilder: (context, i) {
          final shop = stores[i];
          final city = StoreCardText.cityLabel(shop, cityNames);
          void open() => onOpen(shop['id'] as String);

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: switch (kind) {
              StoreCardKind.popular => StorePopularCard(
                  shop: shop, cityName: city, isDark: isDark, onTap: open),
              StoreCardKind.nearby => StoreNearbyCard(
                  shop: shop, cityName: city, isDark: isDark, onTap: open),
              StoreCardKind.category => StoreCategoryCard(
                  shop: shop, cityName: city, isDark: isDark, onTap: open),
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

/// Card frame: fill, border, rounded corners, tap, and a text-scale cap so a
/// large system font cannot overflow the fixed card size.
class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.width,
    required this.height,
    required this.isDark,
    required this.name,
    required this.child,
    this.onTap,
  });

  final double width;
  final double height;
  final bool isDark;
  final String name;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: RepaintBoundary(
            child: Container(
              width: width,
              height: height,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: MarketCardColors.fill(isDark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: MarketCardColors.line(isDark)),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Network image that fills its parent, decoded at a capped width so a full
/// resolution upload is not held in memory for a small tile.
class _Photo extends StatelessWidget {
  const _Photo({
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
      color: StoreCardText.tintFor(id),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1F1F1F),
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

class _Name extends StatelessWidget {
  const _Name({
    required this.name,
    required this.isDark,
    required this.fontSize,
  });

  final String name;
  final bool isDark;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: isDark
            ? PixelColors.darkTextPrimary
            : PixelColors.lightTextPrimary,
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.label, required this.isDark});

  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.star, size: 13, color: StoreCardText.star),
        const SizedBox(width: 3),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: isDark
                  ? PixelColors.darkTextSecond
                  : PixelColors.lightTextSecond,
            ),
          ),
        ),
      ],
    );
  }
}

/// Location pin with the city, and the distance after it when there is one.
class _Place extends StatelessWidget {
  const _Place({required this.city, required this.isDark, this.distance});

  final String city;
  final String? distance;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final parts = [
      if (city.isNotEmpty) city,
      if (distance != null) distance!,
    ];
    if (parts.isEmpty) return const SizedBox.shrink();

    return Row(
      children: [
        Icon(Icons.location_on_outlined, size: 13, color: muted),
        const SizedBox(width: 2),
        Expanded(
          child: Text(
            parts.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
      ],
    );
  }
}