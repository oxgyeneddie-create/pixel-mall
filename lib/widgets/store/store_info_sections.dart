// lib/widgets/store/store_info_sections.dart
//
// Info blocks shared by the product store page and the service centre page:
//   - StoreExpandableText   description clamped to 3 lines, More / Less
//   - StoreSocialLinks      round social icons (https + host checked)
//   - StoreLocationSection  map preview + Get Directions, or city text
//
// Moved out of store_public_page.dart unchanged apart from being public.

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../models/store_model.dart';
import '../../utils/directions_launcher.dart';
import '../../utils/map_style.dart';

/// Description clamped to 3 lines, with More / Less only when it overflows.
class StoreExpandableText extends StatefulWidget {
  const StoreExpandableText({required this.text, required this.isDark});

  final String text;
  final bool isDark;

  @override
  State<StoreExpandableText> createState() => StoreExpandableTextState();
}

class StoreExpandableTextState extends State<StoreExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.isDark
        ? PixelColors.darkTextSecond
        : PixelColors.lightTextSecond;
    final style = TextStyle(fontSize: 13.5, height: 1.4, color: color);

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _expanded ? null : 3,
              overflow:
                  _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (overflows)
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    _expanded ? 'Less' : 'More',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: PixelColors.orange,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────
//  SOCIAL LINKS
// ─────────────────────────────────────────

class StoreSocialLinks extends StatelessWidget {
  const StoreSocialLinks({required this.links, required this.isDark});

  final Map<String, String> links;
  final bool isDark;

  // Platform key -> (label, icon, hosts the link must belong to).
  // The database only checks that a link is https; the host check lives here
  // so a link can never open a site other than the platform it claims to be.
  static const Map<String, ({String label, IconData icon, List<String> hosts})>
      _platforms = {
    'youtube': (
      label: 'YouTube',
      icon: Icons.smart_display_outlined,
      hosts: ['youtube.com', 'youtu.be'],
    ),
    'tiktok': (
      label: 'TikTok',
      icon: Icons.music_note,
      hosts: ['tiktok.com'],
    ),
    'instagram': (
      label: 'Instagram',
      icon: Icons.camera_alt_outlined,
      hosts: ['instagram.com'],
    ),
    'facebook': (
      label: 'Facebook',
      icon: Icons.facebook,
      hosts: ['facebook.com', 'fb.com', 'fb.watch'],
    ),
    'x': (
      label: 'X',
      icon: Icons.alternate_email,
      hosts: ['x.com', 'twitter.com'],
    ),
    'website': (
      label: 'Website',
      icon: Icons.language,
      hosts: [], // any https site
    ),
  };

  static bool _hostAllowed(Uri uri, List<String> hosts) {
    if (uri.scheme != 'https') return false;
    if (hosts.isEmpty) return uri.host.isNotEmpty;
    final host = uri.host.toLowerCase();
    return hosts.any((h) => host == h || host.endsWith('.$h'));
  }

  Future<void> _open(BuildContext context, String key, String url) async {
    final platform = _platforms[key];
    final uri = Uri.tryParse(url);
    final messenger = ScaffoldMessenger.of(context);

    if (platform == null || uri == null || !_hostAllowed(uri, platform.hosts)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('This link is not valid.')),
      );
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final iconColor =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    final entries = _platforms.keys
        .where((key) => links.containsKey(key))
        .toList(growable: false);

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final key in entries)
          Semantics(
            button: true,
            label: _platforms[key]!.label,
            child: GestureDetector(
              onTap: () => _open(context, key, links[key]!),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: border),
                ),
                child: Icon(_platforms[key]!.icon, size: 20, color: iconColor),
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  LOCATION SECTION
// ─────────────────────────────────────────

class StoreLocationSection extends StatelessWidget {
  const StoreLocationSection({
    super.key,
    required this.store,
    required this.cityName,
    required this.isDark,
    this.title = 'Location',
    this.showMap = true,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;

  /// Section heading. Service centres that travel to the customer use
  /// "Service area" instead.
  final String title;

  /// False shows the city as text even when a pin exists.
  final bool showMap;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (showMap && store.hasLocation)
            _MapPreview(lat: store.lat!, lng: store.lng!, isDark: isDark)
          else
            // Seller hasn't set a pin — show city text instead of
            // a blank or broken map widget.
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color:
                    isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.location_on_outlined, size: 18, color: textSecond),
                  const SizedBox(width: 8),
                  Text(
                    cityName,
                    style: TextStyle(fontSize: 14, color: textSecond),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  MAP PREVIEW (unchanged)
// ─────────────────────────────────────────

class _MapPreview extends StatefulWidget {
  const _MapPreview({
    required this.lat,
    required this.lng,
    required this.isDark,
  });

  final double lat;
  final double lng;
  final bool isDark;

  @override
  State<_MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<_MapPreview> {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 180,
            child: Stack(
              fit: StackFit.expand,
              children: [
                IgnorePointer(
                  // Preview-only: suppresses pan/zoom gestures so
                  // scrolling the page doesn't accidentally move the map.
                  child: MapLibreMap(
                    styleString: kMapStyle,
                    initialCameraPosition: CameraPosition(
                      target: LatLng(widget.lat, widget.lng),
                      zoom: 16,
                    ),
                    zoomGesturesEnabled: false,
                    rotateGesturesEnabled: false,
                    scrollGesturesEnabled: false,
                    tiltGesturesEnabled: false,
                  ),
                ),
                // Map data credit. The licence requires it, and the built-in
                // info button cannot be tapped under IgnorePointer.
                const Positioned(
                  left: 6,
                  bottom: 4,
                  child: Text(
                    '© OpenStreetMap · OpenMapTiles',
                    style: TextStyle(fontSize: 9, color: Color(0xFF3C3C43)),
                  ),
                ),
                // The camera is centred on the pin and cannot move, so a
                // Flutter icon in the middle sits exactly on the spot. The
                // icon's tip is its bottom edge, hence the lift.
                Center(
                  child: IgnorePointer(
                    child: Transform.translate(
                      offset: const Offset(0, -18),
                      child: const Icon(
                        Icons.location_on,
                        size: 44,
                        color: PixelColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: ElevatedButton.icon(
            onPressed: () => DirectionsLauncher.openDirections(
              lat: widget.lat,
              lng: widget.lng,
            ),
            icon: const Icon(Icons.directions_outlined, size: 18),
            label: const Text(
              'Get Directions',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: PixelColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}