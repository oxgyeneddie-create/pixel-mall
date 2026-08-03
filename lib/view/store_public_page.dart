// lib/view/store_public_page.dart
//
// Buyer-facing store page — opened via Navigator.push from Market tab.
// NOT a 5th bottom-nav tab. Back gesture returns to the tab it came from.
//
// Layout (top → bottom, map intentionally below the fold):
//   1. Collapsing cover image + back button
//   2. Overlapping circular logo
//   3. Name, category · city, rating, follower count
//   4. Follow + WhatsApp action buttons
//   5. Divider
//   6. Location section — map preview + Get Directions (if store.hasLocation)
//      or city-text fallback (if no pin set yet)
//
// Out of scope for this sprint: products grid, reviews, in-app chat,
// owner edit controls, reported content. Those belong to separate sprints.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../models/store_model.dart';
import '../services/store_service.dart';
import '../utils/directions_launcher.dart';

// ─────────────────────────────────────────
//  PROVIDERS
// ─────────────────────────────────────────

/// Fetches one store's public data. Family-keyed on storeId so
/// navigating between two different stores never shares stale cache.
final storePublicPageProvider =
    FutureProvider.family<StoreModel, String>((ref, storeId) {
  return StoreService.instance.fetchStoreById(storeId);
});

/// Optimistic follow-state override. Keyed by storeId.
/// Null = use whatever the fetched store reports (we don't
/// fetch follow-state separately — this sprint uses a simple
/// boolean toggle, real count lives in the store row).
final _followOverrideProvider =
    StateProvider.family<bool?, String>((ref, storeId) => null);

// ─────────────────────────────────────────
//  ROOT WIDGET
// ─────────────────────────────────────────

class StorePublicPage extends ConsumerWidget {
  const StorePublicPage({super.key, required this.storeId});

  final String storeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark    = Theme.of(context).brightness == Brightness.dark;
    final storeAsync = ref.watch(storePublicPageProvider(storeId));

    return Scaffold(
      backgroundColor:
          isDark ? PixelColors.darkBackground : PixelColors.lightBackground,
      body: storeAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: PixelColors.orange),
        ),
        error: (e, _) => _ErrorBody(message: e.toString()),
        data:  (store) => _StoreBody(store: store, isDark: isDark),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ERROR STATE
// ─────────────────────────────────────────

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          // Still show a back button so the user isn't trapped
          Align(
            alignment: Alignment.topLeft,
            child: BackButton(
              color: Theme.of(context).brightness == Brightness.dark
                  ? PixelColors.darkTextPrimary
                  : PixelColors.lightTextPrimary,
            ),
          ),
          const Spacer(),
          const Icon(Icons.store_outlined, size: 48, color: PixelColors.lightTextSecond),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'Could not load this store.',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).brightness == Brightness.dark
                    ? PixelColors.darkTextPrimary
                    : PixelColors.lightTextPrimary,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  MAIN CONTENT BODY
// ─────────────────────────────────────────

class _StoreBody extends ConsumerWidget {
  const _StoreBody({required this.store, required this.isDark});

  final StoreModel store;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followOverride = ref.watch(_followOverrideProvider(store.id));

    return CustomScrollView(
      slivers: [
        // 1. Collapsing cover image with back button
        SliverAppBar(
          expandedHeight: 200,
          pinned:         true,
          backgroundColor: isDark
              ? PixelColors.darkBackground
              : PixelColors.lightBackground,
          // Back button always white — it sits over the cover image
          iconTheme: const IconThemeData(color: Colors.white),
          flexibleSpace: FlexibleSpaceBar(
            background: store.hasCover
                ? CachedNetworkImage(
                    imageUrl: store.coverUrl!,
                    fit:      BoxFit.cover,
                    errorWidget: (_, __, ___) => ColoredBox(
                      color: PixelColors.orange.withOpacity(0.12),
                    ),
                  )
                : ColoredBox(color: PixelColors.orange.withOpacity(0.12)),
          ),
        ),

        // 2. Overlapping logo — negative top offset pulls it over the cover
        SliverToBoxAdapter(
          child: Transform.translate(
            offset: const Offset(0, -34),
            child: Center(
              child: _StoreLogo(
                logoUrl:  store.logoUrl,
                name:     store.name,
                isDark:   isDark,
                size:     68,
                border:   3,
              ),
            ),
          ),
        ),

        // 3. Name / meta row
        SliverToBoxAdapter(
          child: Transform.translate(
            offset: const Offset(0, -18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _StoreMeta(store: store, isDark: isDark),
            ),
          ),
        ),

        // 4. Action buttons
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: _ActionRow(
              storeId:     store.id,
              whatsapp:    store.whatsapp,
              storeName:   store.name,
              isFollowing: followOverride ?? false,
              isDark:      isDark,
            ),
          ),
        ),

        // Divider
        const SliverToBoxAdapter(
          child: Divider(height: 1, thickness: 0.5),
        ),

        // 5. Location section — scrolled to by the buyer
        SliverToBoxAdapter(
          child: _LocationSection(store: store, isDark: isDark),
        ),

        const SliverPadding(padding: EdgeInsets.only(bottom: 48)),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  STORE LOGO
// ─────────────────────────────────────────

class _StoreLogo extends StatelessWidget {
  const _StoreLogo({
    required this.logoUrl,
    required this.name,
    required this.isDark,
    required this.size,
    required this.border,
  });

  final String? logoUrl;
  final String  name;
  final bool    isDark;
  final double  size;
  final double  border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width:  size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark
              ? PixelColors.darkBackground
              : PixelColors.lightBackground,
          width: border,
        ),
        boxShadow: [
          BoxShadow(
            color:      Colors.black.withOpacity(0.10),
            blurRadius: 12,
            offset:     const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: logoUrl != null && logoUrl!.isNotEmpty
            ? CachedNetworkImage(
                imageUrl:    logoUrl!,
                fit:         BoxFit.cover,
                errorWidget: (_, __, ___) => _Initials(name: name),
              )
            : _Initials(name: name),
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: PixelColors.orange,
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: const TextStyle(
            color:      Colors.white,
            fontWeight: FontWeight.w700,
            fontSize:   26,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  STORE META
// ─────────────────────────────────────────

class _StoreMeta extends StatelessWidget {
  const _StoreMeta({required this.store, required this.isDark});

  final StoreModel store;
  final bool       isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark
        ? PixelColors.darkTextPrimary
        : PixelColors.lightTextPrimary;
    final textSecond = isDark
        ? PixelColors.darkTextSecond
        : PixelColors.lightTextSecond;

    return Column(
      children: [
        Text(
          store.name,
          style: TextStyle(
            fontSize:   20,
            fontWeight: FontWeight.w800,
            color:      textPrimary,
            letterSpacing: -0.3,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          '${store.categoryName} · ${store.cityName}',
          style: TextStyle(fontSize: 13, color: textSecond),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.star_rounded, size: 15, color: PixelColors.orange),
            const SizedBox(width: 4),
            Text(
              store.reviewCount > 0
                  ? '${store.rating.toStringAsFixed(1)} (${store.reviewCount})'
                  : 'New',
              style: TextStyle(
                fontSize:   13,
                fontWeight: FontWeight.w600,
                color:      textPrimary,
              ),
            ),
            const SizedBox(width: 14),
            Icon(Icons.people_outline, size: 15, color: textSecond),
            const SizedBox(width: 4),
            Text(
              '${store.followerCount}',
              style: TextStyle(fontSize: 13, color: textSecond),
            ),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  ACTION ROW — Follow + WhatsApp
// ─────────────────────────────────────────

class _ActionRow extends ConsumerStatefulWidget {
  const _ActionRow({
    required this.storeId,
    required this.whatsapp,
    required this.storeName,
    required this.isFollowing,
    required this.isDark,
  });

  final String  storeId;
  final String? whatsapp;
  final String  storeName;
  final bool    isFollowing;
  final bool    isDark;

  @override
  ConsumerState<_ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends ConsumerState<_ActionRow> {
  bool _followLoading = false;

  Future<void> _toggleFollow() async {
    if (_followLoading) return;
    setState(() => _followLoading = true);

    final notifier = ref.read(_followOverrideProvider(widget.storeId).notifier);
    final next = !widget.isFollowing;
    notifier.state = next; // optimistic

    try {
      await StoreService.instance.toggleFollow(widget.storeId);
    } catch (_) {
      notifier.state = !next; // revert on failure
    } finally {
      if (mounted) setState(() => _followLoading = false);
    }
  }

  Future<void> _openWhatsApp() async {
    if (widget.whatsapp == null || widget.whatsapp!.isEmpty) return;
    final clean   = widget.whatsapp!.replaceAll(RegExp(r'[^\d+]'), '');
    final message = Uri.encodeComponent(
      'Hi, I found ${widget.storeName} on Pixel Mall!',
    );
    final uri = Uri.parse('https://wa.me/$clean?text=$message');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final hasWhatsApp =
        widget.whatsapp != null && widget.whatsapp!.isNotEmpty;

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: ElevatedButton(
              onPressed: _toggleFollow,
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.isFollowing
                    ? (widget.isDark
                        ? PixelColors.darkSurface
                        : PixelColors.lightSurface)
                    : PixelColors.orange,
                foregroundColor: widget.isFollowing
                    ? (widget.isDark
                        ? PixelColors.darkTextPrimary
                        : PixelColors.lightTextPrimary)
                    : Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: widget.isFollowing
                      ? BorderSide(
                          color: widget.isDark
                              ? PixelColors.darkBorder
                              : PixelColors.lightBorder,
                        )
                      : BorderSide.none,
                ),
              ),
              child: _followLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color:       Colors.white,
                      ),
                    )
                  : Text(
                      widget.isFollowing ? 'Following' : 'Follow',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
            ),
          ),
        ),
        if (hasWhatsApp) ...[
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 44,
              child: OutlinedButton.icon(
                onPressed: _openWhatsApp,
                icon: const Icon(
                  Icons.chat_outlined,
                  size:  18,
                  color: PixelColors.success,
                ),
                label: const Text(
                  'WhatsApp',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color:      PixelColors.success,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: PixelColors.success),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────
//  LOCATION SECTION
// ─────────────────────────────────────────

class _LocationSection extends StatelessWidget {
  const _LocationSection({required this.store, required this.isDark});

  final StoreModel store;
  final bool       isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark
        ? PixelColors.darkTextPrimary
        : PixelColors.lightTextPrimary;
    final textSecond = isDark
        ? PixelColors.darkTextSecond
        : PixelColors.lightTextSecond;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Location',
            style: TextStyle(
              fontSize:   16,
              fontWeight: FontWeight.w700,
              color:      textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (store.hasLocation)
            _MapPreview(lat: store.lat!, lng: store.lng!, isDark: isDark)
          else
            // Seller hasn't set a pin — show city text instead of
            // a blank or broken map widget.
            Container(
              padding:    const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color:        isDark
                    ? PixelColors.darkSurface
                    : PixelColors.lightSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? PixelColors.darkBorder
                      : PixelColors.lightBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 18, color: textSecond),
                  const SizedBox(width: 8),
                  Text(
                    store.cityName,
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
//  MAP PREVIEW
// ─────────────────────────────────────────

class _MapPreview extends StatefulWidget {
  const _MapPreview({
    required this.lat,
    required this.lng,
    required this.isDark,
  });

  final double lat;
  final double lng;
  final bool   isDark;

  @override
  State<_MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<_MapPreview> {
  MapLibreMapController? _controller;

  // addSymbol must be called AFTER onStyleLoadedCallback fires —
  // NOT in onMapCreated. Calling it before style loads throws in
  // maplibre_gl v0.26+. We use a Completer to bridge the two
  // callbacks safely regardless of which fires first.
  final _styleReady = Completer<void>();

  void _onMapCreated(MapLibreMapController controller) {
    _controller = controller;
    // Style may already be loaded by the time this fires.
    // The completer handles both orderings.
  }

  void _onStyleLoaded() {
    if (!_styleReady.isCompleted) _styleReady.complete();
    _addPin();
  }

  Future<void> _addPin() async {
    await _styleReady.future;
    final ctrl = _controller;
    if (ctrl == null || !mounted) return;
    await ctrl.addSymbol(
      SymbolOptions(
        geometry:  LatLng(widget.lat, widget.lng),
        iconImage: 'marker-15',
        // 'marker-15' ships with the MapLibre demo sprite sheet.
        // Swap for a custom branded pin before production by
        // calling ctrl.addImage() first, then referencing it here.
        iconSize:  1.5,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 160,
            child: IgnorePointer(
              // Preview-only: suppresses pan/zoom gestures so
              // scrolling the page doesn't accidentally move the map.
              // Remove IgnorePointer if interactive pan is ever wanted.
              child: MapLibreMap(
                styleString: 'https://demotiles.maplibre.org/style.json',
                // ⚠️  Dev-only tiles. Swap before production:
                // Stadia Maps / MapTiler / your own self-hosted style.
                initialCameraPosition: CameraPosition(
                  target: LatLng(widget.lat, widget.lng),
                  zoom:   15,
                ),
                onMapCreated:          _onMapCreated,
                onStyleLoadedCallback: _onStyleLoaded,
                // Disable all user interaction — this is a preview,
                // not a navigation surface.
                zoomGesturesEnabled:   false,
                rotateGesturesEnabled: false,
                scrollGesturesEnabled: false,
                tiltGesturesEnabled:   false,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width:  double.infinity,
          height: 44,
          child: ElevatedButton.icon(
            onPressed: () => DirectionsLauncher.openDirections(
              lat: widget.lat,
              lng: widget.lng,
            ),
            icon:  const Icon(Icons.directions_outlined, size: 18),
            label: const Text(
              'Get Directions',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: PixelColors.orange,
              foregroundColor: Colors.white,
              elevation:       0,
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