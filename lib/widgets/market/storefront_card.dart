// lib/widgets/market/storefront_card.dart
//
// Market tab store card drawn as a shopfront: sign band, striped awning and an
// arched glass window. The window's "interior" is the store's own cover photo,
// dimmed and warmed, with flat reflection streaks and a dark frame on top.
//
// Everything is plain Flutter shapes. No image layers, no BackdropFilter, no
// blur and no gradients, so it stays cheap in a scrolling row on a low-end
// phone. The only network image per card is the cover (plus the logo), decoded
// at a capped width.
//
// Each card draws its own wall and a pillar either side, so cards placed
// next to each other in a row join up as one terrace of shops. Do not add a
// margin between them.
//
// Same inputs as StoreCard: a raw Supabase map (name, logo_url, cover_url,
// rating, review_count, id), the dark flag and an onTap.
//
// The accent colour is derived from the store id, so it is stable between
// launches and needs no database column.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class StorefrontCard extends StatelessWidget {
  const StorefrontCard({
    super.key,
    required this.shop,
    required this.isDark,
    this.onTap,
  });

  static const double width = 160;
  static const double height = 200;

  static const double _pillar = 5;
  static const double _topGap = 6;
  static const double _signHeight = 28;
  static const double _awningHeight = 14;
  static const double _pavementHeight = 8;
  static const double _windowInset = 6;
  static const double _archRadius = 40;
  static const double _logoSize = 38;
  static const double _logoRing = 2.5;

  static const Color _cream = Color(0xFFF2EDE4);
  static const Color _warmLight = Color(0xFFFFD9A0);

  static const List<Color> _palette = [
    Color(0xFF5E3A5A), // plum
    Color(0xFF6B4226), // walnut
    Color(0xFF14532D), // forest
    Color(0xFFB4532A), // terracotta
    Color(0xFF334155), // slate
    Color(0xFF0F766E), // teal
    Color(0xFF6D28D9), // violet
    Color(0xFF7F1D1D), // maroon
  ];

  final Map<String, dynamic> shop;
  final bool isDark;
  final VoidCallback? onTap;

  /// Stable accent per store. Summing code units keeps the result identical
  /// on every launch, which String.hashCode does not promise.
  static Color accentFor(String id) {
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum = (sum + unit) & 0x7fffffff;
    }
    return _palette[sum % _palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final id = shop['id'] as String? ?? '';
    final name = shop['name'] as String? ?? '';
    final logoUrl = shop['logo_url'] as String?;
    final coverUrl = shop['cover_url'] as String?;
    final rating = (shop['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = (shop['review_count'] as num?)?.toInt() ?? 0;

    final accent = accentFor(id);
    final signColor = Color.alphaBlend(
      Colors.black.withValues(alpha: 0.35),
      accent,
    );
    final wall = isDark ? const Color(0xFF2A2622) : const Color(0xFFD8CDBB);
    final pavement = isDark ? const Color(0xFF3A3835) : const Color(0xFF8C8680);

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
              child: ColoredBox(
                color: wall,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _pillar),
                  child: Column(
                    children: [
                      const SizedBox(height: _topGap),
                      _Sign(name: name, color: signColor),
                      SizedBox(
                        height: _awningHeight,
                        width: double.infinity,
                        child: CustomPaint(
                          painter:
                              _AwningPainter(accent: accent, cream: _cream),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _windowInset,
                          ),
                          child: _Window(
                            coverUrl: coverUrl,
                            logoUrl: logoUrl,
                            name: name,
                            accent: accent,
                            ratingLabel: reviewCount > 0
                                ? '${rating.toStringAsFixed(1)} ($reviewCount)'
                                : 'New',
                          ),
                        ),
                      ),
                      SizedBox(
                        height: _pavementHeight,
                        width: double.infinity,
                        child: ColoredBox(color: pavement),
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
//  SIGN
// ─────────────────────────────────────────

/// Dark sign band with the store name and a thin warm strip along the bottom
/// edge, like a lit fascia.
class _Sign extends StatelessWidget {
  const _Sign({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: StorefrontCard._signHeight,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: color)),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
              child: Center(
                child: Text(
                  name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2,
            child: ColoredBox(
              color: StorefrontCard._warmLight.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  AWNING
// ─────────────────────────────────────────

/// Six stripes alternating accent and cream, each ending in a half-ellipse
/// scallop. The rect part overlaps its neighbour by half a pixel so no
/// hairline shows between stripes.
class _AwningPainter extends CustomPainter {
  const _AwningPainter({required this.accent, required this.cream});

  final Color accent;
  final Color cream;

  static const int _stripes = 6;
  static const double _scallop = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final stripeWidth = size.width / _stripes;
    final straight = size.height - _scallop;
    final paint = Paint()..isAntiAlias = true;

    for (var i = 0; i < _stripes; i++) {
      final x = i * stripeWidth;
      paint.color = i.isEven ? accent : cream;
      canvas.drawRect(
        Rect.fromLTWH(x, 0, stripeWidth + 0.5, straight),
        paint,
      );
      canvas.drawArc(
        Rect.fromLTWH(x, straight - _scallop, stripeWidth, _scallop * 2),
        0,
        3.1415926535897932,
        true,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_AwningPainter old) =>
      old.accent != accent || old.cream != cream;
}

// ─────────────────────────────────────────
//  WINDOW
// ─────────────────────────────────────────

class _Window extends StatelessWidget {
  const _Window({
    required this.coverUrl,
    required this.logoUrl,
    required this.name,
    required this.accent,
    required this.ratingLabel,
  });

  final String? coverUrl;
  final String? logoUrl;
  final String name;
  final Color accent;
  final String ratingLabel;

  @override
  Widget build(BuildContext context) {
    // Shown while the cover loads, or when the store has none.
    final interior = ColoredBox(
      color: Color.alphaBlend(Colors.black.withValues(alpha: 0.55), accent),
    );

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(StorefrontCard._archRadius),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Photo(url: coverUrl, fallback: interior, memCacheWidth: 320),
          // Dim so the logo and rating stay readable on bright photos.
          ColoredBox(color: Colors.black.withValues(alpha: 0.22)),
          // Warm shop lighting.
          ColoredBox(
            color: StorefrontCard._warmLight.withValues(alpha: 0.10),
          ),
          const CustomPaint(painter: _GlassPainter()),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _Logo(name: name, url: logoUrl, accent: accent),
                const SizedBox(height: 6),
                _RatingPill(label: ratingLabel),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Frame, reflections and the base panel of the window. Flat shapes only.
class _GlassPainter extends CustomPainter {
  const _GlassPainter();

  static const double _frame = 3;
  static const double _basePanel = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Two diagonal reflection streaks.
    final streak = Paint()
      ..isAntiAlias = true
      ..color = Colors.white.withValues(alpha: 0.12);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.55, 0)
        ..lineTo(w * 0.72, 0)
        ..lineTo(w * 0.40, h)
        ..lineTo(w * 0.23, h)
        ..close(),
      streak,
    );
    streak.color = Colors.white.withValues(alpha: 0.07);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.78, 0)
        ..lineTo(w * 0.84, 0)
        ..lineTo(w * 0.52, h)
        ..lineTo(w * 0.46, h)
        ..close(),
      streak,
    );

    // Dark base panel under the glass.
    canvas.drawRect(
      Rect.fromLTWH(0, h - _basePanel, w, _basePanel),
      Paint()..color = const Color(0xFF1F1F1F).withValues(alpha: 0.85),
    );

    // Frame, following the arch.
    const radius = Radius.circular(StorefrontCard._archRadius - _frame / 2);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, w, h).deflate(_frame / 2),
        topLeft: radius,
        topRight: radius,
      ),
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = _frame
        ..color = const Color(0xFF1F1F1F).withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_GlassPainter old) => false;
}

// ─────────────────────────────────────────
//  SMALL PIECES
// ─────────────────────────────────────────

/// Network image that fills its parent, decoded at a capped width so a full
/// resolution upload is not held in memory for a 160px tile.
class _Photo extends StatelessWidget {
  const _Photo({
    required this.url,
    required this.fallback,
    required this.memCacheWidth,
  });

  final String? url;
  final Widget fallback;
  final int memCacheWidth;

  @override
  Widget build(BuildContext context) {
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
  const _Logo({required this.name, required this.url, required this.accent});

  final String name;
  final String? url;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    final fallback = ColoredBox(
      color: accent,
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );

    return Container(
      width: StorefrontCard._logoSize,
      height: StorefrontCard._logoSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: StorefrontCard._cream,
        border: Border.all(
          color: StorefrontCard._cream,
          width: StorefrontCard._logoRing,
        ),
      ),
      child: ClipOval(
        child: _Photo(url: url, fallback: fallback, memCacheWidth: 160),
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star, size: 11, color: Color(0xFFFFC244)),
            const SizedBox(width: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ROW
// ─────────────────────────────────────────

/// Horizontal terrace of storefronts for the Market tab. Same inputs as the
/// old ShopFacadeRow (shops, onOpen); it reads the theme itself.
///
/// No separator between cards: each card draws its own wall and pillars, so
/// neighbours join up.
class StorefrontRow extends StatelessWidget {
  const StorefrontRow({
    super.key,
    required this.shops,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> shops;
  final ValueChanged<String> onOpen;

  /// Card height plus the list's 4px vertical padding top and bottom.
  static const double height = StorefrontCard.height + 8;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: height,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: shops.length,
        itemBuilder: (context, i) => StorefrontCard(
          shop: shops[i],
          isDark: isDark,
          onTap: () => onOpen(shops[i]['id'] as String),
        ),
      ),
    );
  }
}
