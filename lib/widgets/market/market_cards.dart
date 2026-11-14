// lib/widgets/market/market_cards.dart
//
// Market tab card widgets: ProductCard and StoreCard.
//
// ProductCard is photo-led: the product photo fills the whole card with no
// divider. The lower part of the photo turns into frosted glass (the photo
// blurred and dimmed, faded in from the top) and the title, price and rating
// sit on it in white. This is the same blur-fade treatment as the Profile
// store card.
//
// The frosted layer is a blurred copy of the same image, masked with an alpha
// ramp. It does not use BackdropFilter, because a BackdropFilter inside a
// ShaderMask does not reliably see the content behind it, and a blurred copy
// is cheaper to composite on low-end phones. Both copies share one image
// cache entry, so the photo is downloaded and decoded once.
//
// Sizing:
//   ProductCard (grid)  170 x 220 reference -> aspectRatio 170/220, width
//                       capped by the grid's maxCrossAxisExtent.
//   ProductCard (row)   fixed rowWidth, height derived from the same ratio.
//   StoreCard           160 x 200 (4:5), horizontal rows.
//
// Both cards read raw Supabase maps (join results / RPC rows).

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../utils/currency_format.dart';

// ─────────────────────────────────────────
//  SHARED HELPERS
// ─────────────────────────────────────────

/// Resolves the light/dark token set once per card instead of repeating the
/// ternary on every widget.
class _Tone {
  const _Tone(this.isDark);

  final bool isDark;

  Color get surface =>
      isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
  Color get border =>
      isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
  Color get textPrimary =>
      isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
  Color get textSecondary =>
      isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
}

BoxDecoration _cardDecoration(_Tone tone) => BoxDecoration(
      color: tone.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: tone.border, width: 1),
    );

/// Both cards have a fixed height, so large system font sizes would overflow
/// the text block. Capping the scale keeps the layout intact.
Widget _withClampedText(BuildContext context, Widget child) =>
    MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child);

/// Network image that fills its parent. Decodes at a capped width so a full
/// resolution upload is not held in memory for a ~170px tile.
class _CardImage extends StatelessWidget {
  const _CardImage({
    required this.url,
    required this.tone,
    required this.fallback,
    this.memCacheWidth = 400,
    this.placeholderColor,
  });

  final String? url;
  final _Tone tone;
  final Widget fallback;
  final int memCacheWidth;

  /// Shown while loading. Defaults to the theme border colour; the product
  /// card passes a dark colour so white text stays readable before the photo
  /// arrives.
  final Color? placeholderColor;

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
      placeholder: (_, __) => ColoredBox(color: placeholderColor ?? tone.border),
      errorWidget: (_, __, ___) => fallback,
    );
  }
}

// ─────────────────────────────────────────
//  FROSTED FADE
// ─────────────────────────────────────────

/// Blurred, dimmed copy of the card photo that fades in from the top of the
/// card. Place it directly above the sharp photo in a Stack, sized to the
/// whole card (Positioned.fill).
class _FrostedFade extends StatelessWidget {
  const _FrostedFade({
    required this.url,
    required this.tone,
    required this.fallback,
  });

  final String url;
  final _Tone tone;
  final Widget fallback;

  /// Blur radius. The design system caps glass blur at 20.
  static const double _sigma = 12;

  /// Black dimming under the text. Product photos often have white
  /// backgrounds, and white text needs this to stay readable. Raise it if
  /// text still washes out on very bright photos.
  static const double _tintOpacity = 0.40;

  /// Fraction of card height where the frost starts and where it is fully
  /// opaque. The text block is ~80px tall: 41% of a 194px row card, 36% of a
  /// 220px grid card, so it begins below _fadeEnd (0.56) on both.
  static const double _fadeStart = 0.28;
  static const double _fadeEnd = 0.56;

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
          // card edges.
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
                tone: tone,
                fallback: fallback,
                placeholderColor: _ProductCardColors.photoBase,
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

class _ProductCardColors {
  _ProductCardColors._();

  /// Backdrop behind the photo while loading, and when a product has no
  /// photo. Dark in both themes because the text on top is always white.
  static const photoBase = Color(0xFF2C2C2E);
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

  /// Width / height of the 170 x 220 reference card. Pass to the grid's
  /// childAspectRatio.
  static const double aspectRatio = 170 / 220;

  /// Widest a product tile may get. Pass to the grid's maxCrossAxisExtent.
  static const double maxWidth = 190;

  /// Card size inside a horizontal row (category rows on the Market tab).
  static const double rowWidth = 150;
  static const double rowHeight = rowWidth / aspectRatio;

  static const double _radius = 12;

  // Two title lines at 12.5px * 1.25 line height, rounded up.
  static const double _titleHeight = 32;

  static const List<Shadow> _textShadow = [
    Shadow(color: Color(0x66000000), blurRadius: 4),
  ];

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

    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    const imageFallback = ColoredBox(
      color: _ProductCardColors.photoBase,
      child: Align(
        alignment: Alignment(0, -0.35),
        child: Icon(Icons.image_outlined, color: Colors.white38, size: 28),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: _withClampedText(
        context,
        ClipRRect(
          borderRadius: BorderRadius.circular(_radius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Sharp photo, edge to edge.
              _CardImage(
                url: imageUrl,
                tone: tone,
                fallback: imageFallback,
                placeholderColor: _ProductCardColors.photoBase,
              ),

              // 2. Frosted copy of the photo, fading in towards the bottom.
              //    Skipped when there is no photo: the fallback is already a
              //    solid dark surface.
              if (hasImage)
                Positioned.fill(
                  child: _FrostedFade(
                    url: imageUrl,
                    tone: tone,
                    fallback: imageFallback,
                  ),
                ),

              // 3. Text on the frosted area.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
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
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            shadows: _textShadow,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatUgx(price),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          shadows: _textShadow,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            rating > 0 ? rating.toStringAsFixed(1) : 'New',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              shadows: _textShadow,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              storeName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                                shadows: _textShadow,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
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
//  STORE CARD
// ─────────────────────────────────────────

class StoreCard extends StatelessWidget {
  const StoreCard({
    super.key,
    required this.shop,
    required this.isDark,
    this.onTap,
  });

  static const double width = 160;
  static const double height = 200;

  static const double _coverHeight = 92;
  static const double _logoSize = 44;
  static const double _logoRing = 3;

  final Map<String, dynamic> shop;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tone = _Tone(isDark);

    final name = shop['name'] as String? ?? '';
    final logoUrl = shop['logo_url'] as String?;
    final coverUrl = shop['cover_url'] as String?;
    final rating = (shop['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = (shop['review_count'] as num?)?.toInt() ?? 0;

    // stores has no is_verified column yet. The badge stays hidden until the
    // column exists and the query that feeds this card selects it.
    final isVerified = shop['is_verified'] == true;

    // Logo is centred on the cover's bottom edge, so the header block is the
    // cover plus the lower half of the logo.
    const headerHeight = _coverHeight + _logoSize / 2;

    return GestureDetector(
      onTap: onTap,
      child: _withClampedText(
        context,
        Container(
          width: width,
          height: height,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          clipBehavior: Clip.antiAlias,
          decoration: _cardDecoration(tone),
          child: Column(
            children: [
              SizedBox(
                height: headerHeight,
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: _coverHeight,
                      child: _CardImage(
                        url: coverUrl,
                        tone: tone,
                        fallback: ColoredBox(
                          color: PixelColors.primary.withValues(alpha: 0.15),
                        ),
                      ),
                    ),
                    Positioned(
                      top: _coverHeight - _logoSize / 2,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _StoreLogo(
                          name: name,
                          url: logoUrl,
                          tone: tone,
                          size: _logoSize,
                          ring: _logoRing,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: Column(
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tone.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.star,
                          size: 12,
                          color: PixelColors.primary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          reviewCount > 0
                              ? '${rating.toStringAsFixed(1)} ($reviewCount)'
                              : 'New',
                          style: TextStyle(
                            fontSize: 11,
                            color: tone.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (isVerified) ...[
                      const SizedBox(height: 6),
                      const _VerifiedBadge(),
                    ],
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

class _StoreLogo extends StatelessWidget {
  const _StoreLogo({
    required this.name,
    required this.url,
    required this.tone,
    required this.size,
    required this.ring,
  });

  final String name;
  final String? url;
  final _Tone tone;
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
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );

    // The ring matches the card surface so the logo reads as cut into the
    // cover edge. Container pads its child by the border width.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tone.surface,
        border: Border.all(color: tone.surface, width: ring),
      ),
      child: ClipOval(
        child: _CardImage(
          url: url,
          tone: tone,
          fallback: fallback,
          memCacheWidth: 160,
        ),
      ),
    );
  }
}

class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified, size: 13, color: PixelColors.success),
        SizedBox(width: 3),
        Text(
          'Verified',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: PixelColors.success,
          ),
        ),
      ],
    );
  }
}