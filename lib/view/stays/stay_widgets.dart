// lib/view/stays/stay_widgets.dart
//
// Small pieces shared by the Stays screens: photo, frosted photo (the stay
// card look), swipeable gallery, full-screen viewer, status pill, button.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../utils/stay_theme.dart';

/// A photo with a quiet placeholder. Decoded at display size so a big
/// upload never costs big memory.
class StayPhoto extends StatelessWidget {
  const StayPhoto({
    super.key,
    this.url,
    this.width,
    this.height,
    this.radius = 14,
    this.icon = Icons.hotel_outlined,
  });

  final String? url;
  final double? width;
  final double? height;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final placeholder = ColoredBox(
      color: p.chip,
      child: Center(child: Icon(icon, color: p.muted)),
    );
    final src = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: (src == null || src.isEmpty)
            ? placeholder
            : CachedNetworkImage(
                imageUrl: src,
                fit: BoxFit.cover,
                memCacheWidth: width == null ? 900 : (width! * dpr).round(),
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

class StayStatusPill extends StatelessWidget {
  const StayStatusPill(this.status, {super.key});

  final StayBookingStatus status;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = p.statusColors(status, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: p.meta.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// The main button of the Stays screens: Walnut, full width, pill.
class StayButton extends StatelessWidget {
  const StayButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.quiet = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  /// True draws the secondary look: soft fill, normal text colour.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: quiet ? p.chip : p.accent,
          foregroundColor: quiet ? p.text : p.onAccent,
          disabledBackgroundColor: p.chip,
          disabledForegroundColor: p.muted,
          shape: const StadiumBorder(),
          textStyle: p.bodyBold.copyWith(fontSize: 16),
        ),
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: p.onAccent,
                ),
              )
            : Text(label),
      ),
    );
  }
}

/// A bordered surface, the card of the Stays screens.
class StayCard extends StatelessWidget {
  const StayCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

void showStaySnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// A photo that turns to frosted glass towards the bottom, with [child]
/// (name, place ...) sitting on the frost. This is the stay card look and
/// matches the store cards on the Market tab: a blurred, dimmed copy of the
/// same photo, masked with an alpha ramp. No BackdropFilter, so it is cheap
/// on low-end phones, and both copies share one image cache entry.
class StayFrostedPhoto extends StatelessWidget {
  const StayFrostedPhoto({
    super.key,
    required this.url,
    required this.child,
    this.radius = 0,
  });

  final String? url;
  final Widget child;
  final double radius;

  /// Same values as the Market store card, so both read as one family.
  static const double _sigma = 12;
  static const double _tintOpacity = 0.45;
  static const double _fadeStart = 0.45;
  static const double _fadeEnd = 0.78;
  static const Color _fallback = Color(0xFF3B2A1E);

  Widget _photo() => CachedNetworkImage(
        imageUrl: url!,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        memCacheWidth: 700,
        placeholder: (_, __) => const ColoredBox(color: _fallback),
        errorWidget: (_, __, ___) => const ColoredBox(color: _fallback),
      );

  @override
  Widget build(BuildContext context) {
    final src = url;
    final hasPhoto = src != null && src.isNotEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasPhoto) ...[
            _photo(),
            RepaintBoundary(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black],
                  stops: [_fadeStart, _fadeEnd],
                ).createShader(bounds),
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: _sigma,
                    sigmaY: _sigma,
                    tileMode: TileMode.clamp,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _photo(),
                      ColoredBox(
                        color: Colors.black.withValues(alpha: _tintOpacity),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else
            const ColoredBox(
              color: _fallback,
              child: Center(
                child:
                    Icon(Icons.hotel_outlined, color: Colors.white30, size: 36),
              ),
            ),
          Align(alignment: Alignment.bottomLeft, child: child),
        ],
      ),
    );
  }
}

/// Swipeable photos with page dots. Tapping a photo opens the full-screen
/// viewer. Shows a quiet placeholder when there are no photos.
class StayGallery extends StatefulWidget {
  const StayGallery({super.key, required this.urls, required this.height});

  final List<String> urls;
  final double height;

  @override
  State<StayGallery> createState() => _StayGalleryState();
}

class _StayGalleryState extends State<StayGallery> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final urls = widget.urls;
    if (urls.isEmpty) {
      return SizedBox(
        height: widget.height,
        width: double.infinity,
        child: ColoredBox(
          color: p.chip,
          child: Center(
            child: Icon(Icons.hotel_outlined, size: 48, color: p.muted),
          ),
        ),
      );
    }
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => openStayPhotoViewer(context, urls, i),
              child: CachedNetworkImage(
                imageUrl: urls[i],
                fit: BoxFit.cover,
                memCacheWidth: 1000,
                placeholder: (_, __) => ColoredBox(color: p.chip),
                errorWidget: (_, __, ___) => ColoredBox(color: p.chip),
              ),
            ),
          ),
          if (urls.length > 1)
            Positioned(
              bottom: 44,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < urls.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _index ? 16 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _index ? Colors.white : Colors.white60,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Full-screen, swipeable, pinch-to-zoom photo viewer.
void openStayPhotoViewer(BuildContext context, List<String> urls, int initial) {
  if (urls.isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _StayPhotoViewer(urls: urls, initial: initial),
    ),
  );
}

class _StayPhotoViewer extends StatefulWidget {
  const _StayPhotoViewer({required this.urls, required this.initial});

  final List<String> urls;
  final int initial;

  @override
  State<_StayPhotoViewer> createState() => _StayPhotoViewerState();
}

class _StayPhotoViewerState extends State<_StayPhotoViewer> {
  late final _controller = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          '${_index + 1} / ${widget.urls.length}',
          style: const TextStyle(fontSize: 15),
        ),
        centerTitle: true,
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.urls.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Center(
            child: CachedNetworkImage(
              imageUrl: widget.urls[i],
              fit: BoxFit.contain,
              memCacheWidth: 1600,
              placeholder: (_, __) => const Center(
                child: CircularProgressIndicator(color: Colors.white54),
              ),
              errorWidget: (_, __, ___) => const Icon(
                Icons.broken_image_outlined,
                color: Colors.white54,
                size: 40,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
