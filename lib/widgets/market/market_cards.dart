// lib/widgets/market/market_cards.dart
//
// Market tab card widgets: ProductCard and StoreCard.
//
// Sizing (from the "Size" spec):
//   ProductCard  170 x 220 reference            -> aspectRatio 170/220
//   StoreCard    160 x 200 (4:5), horizontal    -> fixed size
//
// ProductCard is not a fixed size. The grid caps each tile at maxWidth and
// derives the height from aspectRatio, so the column count adapts to the
// screen instead of the cards stretching: 2 columns on a ~360-410dp phone,
// 3 on a ~550dp logical width (large Display size setting, small tablets).
// A plain 2-column grid made cards ~260dp wide on that last case.
// The image takes whatever height is left after the fixed text block, which
// keeps it around 125-140px across those widths (spec range: 120-140px).
//
// Both cards read raw Supabase Maps (join results / RPC rows), same as the
// old private cards in market_view.dart.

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
  });

  final String? url;
  final _Tone tone;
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
      placeholder: (_, __) => ColoredBox(color: tone.border),
      errorWidget: (_, __, ___) => fallback,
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

  /// Width / height of the 170 x 220 reference card. Pass to the grid's
  /// childAspectRatio.
  static const double aspectRatio = 170 / 220;

  /// Widest a product tile may get. Pass to the grid's maxCrossAxisExtent.
  static const double maxWidth = 190;

  // Two title lines at 12.5px * 1.25 line height, rounded up.
  static const double _titleHeight = 32;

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
      color: tone.border,
      child: Center(
        child: Icon(Icons.image_outlined, color: tone.textSecondary),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: _withClampedText(
        context,
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: _cardDecoration(tone),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _CardImage(
                  url: imageUrl,
                  tone: tone,
                  fallback: imageFallback,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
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
                          fontWeight: FontWeight.w500,
                          color: tone.textPrimary,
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
                        fontWeight: FontWeight.w700,
                        color: PixelColors.orange,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.star,
                          size: 12,
                          color: PixelColors.orange,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          rating > 0 ? rating.toStringAsFixed(1) : 'New',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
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
                          color: PixelColors.orange.withOpacity(0.15),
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
                          color: PixelColors.orange,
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
      color: PixelColors.orange,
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