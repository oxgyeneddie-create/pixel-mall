// lib/widgets/market/market_cards.dart
//
// Market tab card widgets: ProductCard, StoreCard and ShopFacadeRow.
//
// ProductCard: photo on top, details below on an oat card, with only a very
// faint line between the two. Photo-fill + blur is reserved for stores.
//
// StoreCard + ShopFacadeRow: a row of stores drawn as one mall building.
// Each store is a shopfront: a dark frame holding the store's cover photo,
// which fills the whole window. The lower part of the photo turns to frosted
// glass (blurred, dimmed, faded in from the top) and carries the logo, name
// and rating. Between the windows is a brick wall with a roof cap above and a
// pavement strip below, and the wall runs unbroken across the whole row.
//
// The frosted layer is a blurred copy of the same image, masked with an alpha
// ramp. It does not use BackdropFilter, because a BackdropFilter inside a
// ShaderMask does not reliably see the content behind it, and a blurred copy
// is cheaper to composite on low-end phones. Both copies share one image
// cache entry, so the photo is downloaded and decoded once.
//
// Brick seam: every bay is a whole number of brick widths wide and every
// brick area is a whole number of courses tall, and each bay paints its own
// brick from its own top-left corner. The joints therefore line up across bay
// boundaries and the wall reads as one surface while the list scrolls.
//
// Sizing:
//   ProductCard (row)   fixed rowWidth, height derived from aspectRatio.
//   StoreCard           150 x 220 window. Bay = 18px pilaster + window.
//   ShopFacadeRow       roof 10 + brick 252 + pavement 10, plus list padding.
//
// Cards read raw Supabase maps (join results / RPC rows).

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../utils/currency_format.dart';

// ─────────────────────────────────────────
//  SHARED HELPERS
// ─────────────────────────────────────────

/// Oat card colours shared by the product card and the Deals card, so the
/// Market tab's cards read as one set.
abstract final class MarketCardColors {
  /// Slightly deeper than the page background (lightBackground) so a card
  /// reads as a card without needing a visible border.
  static const Color oat = Color(0xFFEDE6D6);

  static Color fill(bool isDark) =>
      isDark ? PixelColors.darkSurface : oat;

  /// The faint outline and the photo/details divider.
  static Color line(bool isDark) =>
      isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
}

/// Resolves the light/dark token set once per card instead of repeating the
/// ternary on every widget.
class _Tone {
  const _Tone(this.isDark);

  final bool isDark;

  Color get fill => MarketCardColors.fill(isDark);
  Color get line => MarketCardColors.line(isDark);
  Color get textPrimary =>
      isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
  Color get textSecondary =>
      isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
}

/// Cards have a fixed height, so large system font sizes would overflow the
/// text block. Capping the scale keeps the layout intact.
Widget _withClampedText(BuildContext context, Widget child) =>
    MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child);

/// Network image that fills its parent. Decodes at a capped width so a full
/// resolution upload is not held in memory for a ~150px tile.
class _CardImage extends StatelessWidget {
  const _CardImage({
    required this.url,
    required this.placeholderColor,
    required this.fallback,
    this.memCacheWidth = 400,
  });

  final String? url;
  final Color placeholderColor;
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
      placeholder: (_, __) => ColoredBox(color: placeholderColor),
      errorWidget: (_, __, ___) => fallback,
    );
  }
}

// ─────────────────────────────────────────
//  FROSTED FADE
// ─────────────────────────────────────────

/// Blurred, dimmed copy of a shopfront photo that fades in from the top.
/// Place it directly above the sharp photo in a Stack, sized to the whole
/// window (Positioned.fill).
class _FrostedFade extends StatelessWidget {
  const _FrostedFade({required this.url, required this.fallback});

  final String url;
  final Widget fallback;

  /// Blur radius. The design system caps glass blur at 20.
  static const double _sigma = 12;

  /// Black dimming under the text. White text needs this to stay readable on
  /// bright cover photos.
  static const double _tintOpacity = 0.45;

  /// Fraction of window height where the frost starts and where it is fully
  /// opaque. The logo/name block is about 42px of a 210px pane (20%), so it
  /// sits entirely below _fadeEnd.
  static const double _fadeStart = 0.45;
  static const double _fadeEnd = 0.74;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
          stops: [_fadeStart, _fadeEnd],
        ).createShader(bounds),
        child: ImageFiltered(
          // Clamp stops the blur from pulling transparent pixels in at the
          // window edges.
          imageFilter: ImageFilter.blur(
            sigmaX: _sigma,
            sigmaY: _sigma,
            tileMode: TileMode.clamp,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _CardImage(
                url: url,
                placeholderColor: _Facade.window,
                fallback: fallback,
              ),
              ColoredBox(
                color: Colors.black.withValues(alpha: _tintOpacity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  PRODUCT CARD
// ─────────────────────────────────────────

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.isDark,
    this.onTap,
  });

  /// Width / height of the reference card. Pass to a grid's childAspectRatio.
  static const double aspectRatio = 170 / 250;

  /// Widest a product tile may get. Pass to a grid's maxCrossAxisExtent.
  static const double maxWidth = 190;

  /// Card size inside a horizontal row (category rows on the Market tab).
  static const double rowWidth = 150;
  static const double rowHeight = rowWidth / aspectRatio;

  static const double _radius = 12;

  // Two title lines at 12.5px * 1.25 line height, allowing for the 1.15 text
  // scale cap, rounded up.
  static const double _titleHeight = 36;

  final Map<String, dynamic> product;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tone = _Tone(isDark);

    final title = product['title'] as String? ?? '';
    final price = (product['price'] as num?)?.toDouble() ?? 0;
    final images = product['images'] as List<dynamic>? ?? const [];
    final imageUrl = images.isNotEmpty ? images.first as String? : null;
    final rating = (product['rating'] as num?)?.toDouble() ?? 0.0;
    final store = product['store'] as Map<String, dynamic>?;
    final storeName = store?['name'] as String? ?? '';

    final imageFallback = ColoredBox(
      color: tone.line,
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: tone.textSecondary.withValues(alpha: 0.6),
          size: 28,
        ),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: _withClampedText(
        context,
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: tone.fill,
            borderRadius: BorderRadius.circular(_radius),
            border: Border.all(color: tone.line, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: _CardImage(
                    url: imageUrl,
                    placeholderColor: tone.line,
                    fallback: imageFallback,
                  ),
                ),
              ),
              // Barely-there divider: the border colour at low opacity.
              ColoredBox(
                color: tone.line.withValues(alpha: 0.5),
                child: const SizedBox(height: 1, width: double.infinity),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: _titleHeight,
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: tone.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formatUgx(price),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: tone.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: PixelColors.primary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          rating > 0 ? rating.toStringAsFixed(1) : 'New',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: tone.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: tone.textSecondary,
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

// ─────────────────────────────────────────
//  SHOP FACADE (brick building)
// ─────────────────────────────────────────

/// Fixed palette and measurements for the building. The colours are the same
/// in light and dark mode: it is a physical building, and the text on the
/// windows is always white on dimmed photo.
abstract final class _Facade {
  static const Color brick = Color(0xFFD8B896);
  static const Color mortar = Color(0xFFC09B76);
  static const Color roof = Color(0xFF4A4039);
  static const Color pavement = Color(0xFF8A857C);
  static const Color frame = Color(0xFF2E2A27);

  /// Behind the cover photo while it loads, and when a store has no cover.
  static const Color window = Color(0xFF2C2C2E);

  /// Light blue star, readable on the dimmed photo.
  static const Color star = Color(0xFF9CC3FF);

  static const double brickWidth = 24;
  static const double courseHeight = 12;

  static const double roofHeight = 10;
  static const double pavementHeight = 10;

  /// Brick on the left of every window. A whole number of brick widths
  /// wide together with the window: 18 + 150 = 168 = 7 bricks.
  static const double pilasterWidth = 18;

  /// Brick above and below the window. 16 + 220 + 16 = 252 = 21 courses.
  static const double windowInset = 16;

  static const double bayWidth = pilasterWidth + StoreCard.width;
  static const double brickAreaHeight =
      windowInset * 2 + StoreCard.height;
  static const double buildingHeight =
      roofHeight + brickAreaHeight + pavementHeight;
}

class _BrickPainter extends CustomPainter {
  const _BrickPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _Facade.brick);

    final joints = Path();
    var course = 0;
    for (double y = 0; y < size.height; y += _Facade.courseHeight) {
      joints
        ..moveTo(0, y + 0.5)
        ..lineTo(size.width, y + 0.5);

      // Every other course is shifted by half a brick.
      final shift = course.isEven ? 0.0 : _Facade.brickWidth / 2;
      for (double x = shift; x < size.width; x += _Facade.brickWidth) {
        joints
          ..moveTo(x + 0.5, y)
          ..lineTo(x + 0.5, y + _Facade.courseHeight);
      }
      course++;
    }

    canvas.drawPath(
      joints,
      Paint()
        ..color = _Facade.mortar
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// One horizontal slice of the building: roof cap, brick wall, pavement.
/// [child] sits inside the brick area.
class _FacadeSegment extends StatelessWidget {
  const _FacadeSegment({required this.width, this.child});

  final double width;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        children: [
          const SizedBox(
            height: _Facade.roofHeight,
            width: double.infinity,
            child: ColoredBox(color: _Facade.roof),
          ),
          SizedBox(
            height: _Facade.brickAreaHeight,
            width: double.infinity,
            child: CustomPaint(
              painter: const _BrickPainter(),
              child: child,
            ),
          ),
          const SizedBox(
            height: _Facade.pavementHeight,
            width: double.infinity,
            child: ColoredBox(color: _Facade.pavement),
          ),
        ],
      ),
    );
  }
}

/// Horizontally scrolling row of stores, drawn as one brick building.
/// Used for both "Popular Shops" and "Shops Near You".
class ShopFacadeRow extends StatelessWidget {
  const ShopFacadeRow({
    super.key,
    required this.shops,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> shops;
  final ValueChanged<String> onOpen;

  static const double _listPaddingV = 4;

  /// Total height of the row, including the list's vertical padding.
  static const double height = _Facade.buildingHeight + _listPaddingV * 2;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: _listPaddingV,
        ),
        // One extra item closes the building with a brick end wall.
        itemCount: shops.length + 1,
        itemBuilder: (context, i) {
          if (i == shops.length) {
            return const _FacadeSegment(width: _Facade.pilasterWidth);
          }
          final shop = shops[i];
          return _FacadeSegment(
            width: _Facade.bayWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _Facade.pilasterWidth,
                _Facade.windowInset,
                0,
                _Facade.windowInset,
              ),
              child: StoreCard(
                shop: shop,
                onTap: () => onOpen(shop['id'] as String),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────
//  STORE CARD (one shopfront)
// ─────────────────────────────────────────

class StoreCard extends StatelessWidget {
  const StoreCard({
    super.key,
    required this.shop,
    this.onTap,
  });

  /// Size of the whole window including its dark frame.
  static const double width = 150;
  static const double height = 220;

  static const double _frameWidth = 5;
  static const double _logoSize = 32;
  static const double _logoRing = 1.5;

  static const List<Shadow> _textShadow = [
    Shadow(color: Color(0x66000000), blurRadius: 4),
  ];

  final Map<String, dynamic> shop;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = shop['name'] as String? ?? '';
    final logoUrl = shop['logo_url'] as String?;
    final coverUrl = shop['cover_url'] as String?;
    final rating = (shop['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = (shop['review_count'] as num?)?.toInt() ?? 0;

    // stores has no is_verified column yet. The tick stays hidden until the
    // column exists and the query that feeds this card selects it.
    final isVerified = shop['is_verified'] == true;

    final hasCover = coverUrl != null && coverUrl.isNotEmpty;

    const coverFallback = ColoredBox(
      color: _Facade.window,
      child: Align(
        alignment: Alignment(0, -0.35),
        child: Icon(Icons.storefront_outlined, color: Colors.white38, size: 36),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: _withClampedText(
        context,
        Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(_frameWidth),
          decoration: BoxDecoration(
            color: _Facade.frame,
            borderRadius: BorderRadius.circular(2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(1),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Sharp cover photo filling the whole window.
                _CardImage(
                  url: coverUrl,
                  placeholderColor: _Facade.window,
                  fallback: coverFallback,
                ),

                // 2. Frosted copy fading in towards the bottom. Skipped with
                //    no cover: the fallback is already a solid dark surface.
                if (hasCover)
                  Positioned.fill(
                    child: _FrostedFade(
                      url: coverUrl,
                      fallback: coverFallback,
                    ),
                  ),

                // 3. Logo, name and rating on the frosted area.
                Positioned(
                  left: 9,
                  right: 9,
                  bottom: 10,
                  child: Row(
                    children: [
                      _StoreLogo(
                        name: name,
                        url: logoUrl,
                        size: _logoSize,
                        ring: _logoRing,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      shadows: _textShadow,
                                    ),
                                  ),
                                ),
                                if (isVerified) ...[
                                  const SizedBox(width: 3),
                                  const Icon(
                                    Icons.verified,
                                    size: 12,
                                    color: PixelColors.success,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 12,
                                  color: _Facade.star,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    reviewCount > 0
                                        ? '${rating.toStringAsFixed(1)} ($reviewCount)'
                                        : 'New',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFE4DDCF),
                                      shadows: _textShadow,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreLogo extends StatelessWidget {
  const _StoreLogo({
    required this.name,
    required this.url,
    required this.size,
    required this.ring,
  });

  final String name;
  final String? url;
  final double size;
  final double ring;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    final fallback = ColoredBox(
      color: PixelColors.primary,
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );

    // Oat ring so the logo reads as a small sign set into the glass.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: PixelColors.lightBackground,
        border: Border.all(color: PixelColors.lightBackground, width: ring),
      ),
      child: ClipOval(
        child: _CardImage(
          url: url,
          placeholderColor: PixelColors.primary,
          fallback: fallback,
          memCacheWidth: 160,
        ),
      ),
    );
  }
}