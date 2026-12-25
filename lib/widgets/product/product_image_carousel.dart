// lib/widgets/product/product_image_carousel.dart
//
// Photo carousel for the top of the product details page.
//
// Each photo is shown whole (BoxFit.contain, never cropped). The space left
// around it is filled with a blurred, dimmed copy of the same photo instead
// of a plain background, so portrait and landscape uploads both sit in a
// full-width hero without bars.
//
// The backdrop is decoded at a small width: it is blurred anyway, so
// full resolution would cost memory for nothing.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class ProductImageCarousel extends StatefulWidget {
  const ProductImageCarousel({
    super.key,
    required this.images,
    required this.isDark,
    this.fill = false,
    this.dotsBottom = 12,
  });

  final List<String> images;
  final bool isDark;

  /// Crop each photo to fill the frame instead of showing it whole.
  final bool fill;

  /// Lifts the page dots clear of anything laid over the bottom.
  final double dotsBottom;

  @override
  State<ProductImageCarousel> createState() => _ProductImageCarouselState();
}

class _ProductImageCarouselState extends State<ProductImageCarousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) {
      return ColoredBox(
        color: widget.isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
        child: const Center(
          child: Icon(Icons.image_outlined, size: 48, color: Colors.white54),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.images.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => widget.fill
              ? CachedNetworkImage(
                  imageUrl: widget.images[i],
                  fit: BoxFit.cover,
                  memCacheWidth: 1080,
                  errorWidget: (_, __, ___) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                )
              : _BlurBackedPhoto(url: widget.images[i]),
        ),
        if (widget.images.length > 1)
          Positioned(
            bottom: widget.dotsBottom,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.images.length, (i) {
                final active = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? Colors.white : Colors.white54,
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

class _BlurBackedPhoto extends StatelessWidget {
  const _BlurBackedPhoto({required this.url});

  final String url;

  /// Blur radius. The design system caps glass blur at 20.
  static const double _sigma = 20;

  /// Dimming over the backdrop so the white status bar icons and the page
  /// dots stay readable on bright photos.
  static const double _dimOpacity = 0.25;

  @override
  Widget build(BuildContext context) {
    final placeholder =
        ColoredBox(color: PixelColors.primary.withValues(alpha: 0.12));

    return Stack(
      fit: StackFit.expand,
      children: [
        // Backdrop: the same photo, cropped to fill, blurred and dimmed.
        RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: _sigma,
              sigmaY: _sigma,
              tileMode: TileMode.clamp,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  memCacheWidth: 240,
                  placeholder: (_, __) => placeholder,
                  errorWidget: (_, __, ___) => placeholder,
                ),
                ColoredBox(
                  color: Colors.black.withValues(alpha: _dimOpacity),
                ),
              ],
            ),
          ),
        ),

        // Foreground: the whole photo, uncropped.
        CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.contain,
          placeholder: (_, __) => const SizedBox.shrink(),
          errorWidget: (_, __, ___) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              size: 40,
              color: Colors.white54,
            ),
          ),
        ),
      ],
    );
  }
}
