// lib/view/store_public_page.dart
//
// Buyer-facing store page — opened via Navigator.push from the Market tab.
// NOT a 5th bottom-nav tab. Back gesture returns to the tab it came from.
//
// Layout (top → bottom):
//   1. Large cover photo that fades into the page background. The logo and a
//      glass identity card (name, category · city) sit on the faded part.
//      Scrolling down collapses the cover into a slim pinned glass title bar.
//   2. Followers / products line + Follow button
//   3. About (collapsible) and social links
//   4. Products — 3 x 2 horizontal grid, 12 first, then 6 at a time
//   5. Reviews — summary, write/edit/delete, likes
//   6. Location — map preview + Get Directions (or city text without a pin)
//   Pinned at the bottom: glass bar with Message (+ directions shortcut).
//
// The cover fade is a gradient. The design system says no gradients; this is
// a deliberate, approved exception for this one image treatment only.
//
// Not in this file: in-app chat (the Message action shows "coming soon"),
// share button (needs the share_plus package), a "See all" products page.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../models/store_model.dart';
import '../services/store_page_service.dart';
import '../services/store_service.dart';
import '../utils/directions_launcher.dart';
import '../widgets/store/glass.dart';
import '../widgets/store/image_viewer.dart';
import '../widgets/store/store_message_sheet.dart';
import '../widgets/store/store_products_section.dart';
import '../widgets/store/store_reviews_section.dart';
import 'product_detail_screen.dart';
import '../utils/service_kind.dart';
import 'service_centre_page.dart';
import 'stays/stay_page.dart';
     import '../widgets/store/store_hours_section.dart';

// ─────────────────────────────────────────
//  PROVIDERS
// ─────────────────────────────────────────

/// Fetches one store's public data. Family-keyed on storeId so
/// navigating between two different stores never shares stale cache.
final storePublicPageProvider =
    FutureProvider.family<StoreModel, String>((ref, storeId) {
  return StoreService.instance.fetchStoreById(storeId);
});

/// Optimistic follow state while a toggle is in flight. Null = use the
/// server's answer.
final _followOverrideProvider =
    StateProvider.family<bool?, String>((ref, storeId) => null);

/// Whether the signed-in person already follows this store.
final _followStateProvider =
    FutureProvider.autoDispose.family<bool, String>((ref, storeId) {
  return StorePageService.instance.isFollowing(storeId);
});

/// Social links + the seller's WhatsApp on/off switch.
final _extrasProvider = FutureProvider.autoDispose
    .family<StorePageExtras, String>((ref, storeId) {
  return StorePageService.instance.fetchExtras(storeId);
});

final _productCountProvider =
    FutureProvider.autoDispose.family<int, String>((ref, storeId) {
  return StorePageService.instance.fetchProductCount(storeId);
});

/// City code -> display name (KLA -> Kampala).
final _cityNameProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, code) {
  if (code.isEmpty) return Future<String?>.value(null);
  return StorePageService.instance.fetchCityName(code);
});

// ─────────────────────────────────────────
//  ROOT WIDGET
// ─────────────────────────────────────────

class StorePublicPage extends ConsumerWidget {
  const StorePublicPage({super.key, required this.storeId});

  final String storeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final storeAsync = ref.watch(storePublicPageProvider(storeId));

    return Scaffold(
      backgroundColor:
          isDark ? PixelColors.darkBackground : PixelColors.lightBackground,
      body: storeAsync.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        loading: () => const Center(
          child: CircularProgressIndicator(color: PixelColors.orange),
        ),
        error: (e, _) => _ErrorBody(message: e.toString()),
        // Service centres get a page designed for their kind of service;
        // everything else keeps the standard store page.
        data: (store) {
          if (!store.isServiceCentre) {
            return _StoreBody(store: store, isDark: isDark);
          }
          // Stays centres have their own guest page and owner screen.
          if (serviceKindFor(store.categoryName) == ServiceKind.stays) {
            return StayPage(store: store);
          }
          return ServiceCentrePage(
            store: store,
            isDark: isDark,
            onStoreChanged: () =>
                ref.invalidate(storePublicPageProvider(storeId)),
            followRow: ({
              required bool showFollow,
              FollowPart part = FollowPart.both,
            }) =>
                _FollowRow(
              store: store,
              isDark: isDark,
              showFollow: showFollow,
              showProducts: false,
              part: part,
            ),
          );
        },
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Column(
        children: [
          // Still show a back button so the user isn't trapped
          Align(
            alignment: Alignment.topLeft,
            child: BackButton(
              color: isDark
                  ? PixelColors.darkTextPrimary
                  : PixelColors.lightTextPrimary,
            ),
          ),
          const Spacer(),
          const Icon(Icons.store_outlined,
              size: 48, color: PixelColors.lightTextSecond),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'Could not load this store.',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: isDark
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

  static const double _coverHeight = 360;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final extras = ref.watch(_extrasProvider(store.id)).valueOrNull ??
        StorePageExtras.empty;
    final isOwn =
        ref.watch(reviewSummaryProvider(store.id)).valueOrNull?.isOwnStore ??
            false;
    final cityName =
        ref.watch(_cityNameProvider(store.cityCode)).valueOrNull ??
            store.cityName;

    // WhatsApp is offered only when the seller switched it on AND saved a number.
    final number = store.whatsapp?.trim() ?? '';
    final whatsappNumber =
        (extras.whatsappEnabled && number.isNotEmpty) ? number : null;

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: _coverHeight,
              toolbarHeight: 60,
              automaticallyImplyLeading: false,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              flexibleSpace: _CoverHeader(
                store: store,
                cityName: cityName,
                isDark: isDark,
                fallbackMaxExtent: _coverHeight,
              ),
            ),
            SliverToBoxAdapter(
              child: _DetailsBlock(
                store: store,
                extras: extras,
                isDark: isDark,
                showFollow: !isOwn,
              ),
            ),
                 SliverToBoxAdapter(
       child: StoreHoursSection(storeId: store.id, isDark: isDark),
     ),
            SliverToBoxAdapter(
              child: StoreProductsSection(
                storeId: store.id,
                isDark: isDark,
                onOpenProduct: (productId) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ProductDetailScreen(productId: productId),
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: StoreReviewsSection(storeId: store.id, isDark: isDark),
            ),
            SliverToBoxAdapter(
              child: _LocationSection(
                store: store,
                cityName: cityName,
                isDark: isDark,
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.only(bottom: isOwn ? 48 : 120),
            ),
          ],
        ),
        if (!isOwn)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _MessageBar(
              store: store,
              whatsappNumber: whatsappNumber,
              isDark: isDark,
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  COVER HEADER (collapsing, fading, glass)
// ─────────────────────────────────────────

class _CoverHeader extends StatelessWidget {
  const _CoverHeader({
    required this.store,
    required this.cityName,
    required this.isDark,
    required this.fallbackMaxExtent,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;
  final double fallbackMaxExtent;

  @override
  Widget build(BuildContext context) {
    final settings =
        context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final maxExtent = settings?.maxExtent ?? fallbackMaxExtent;
    final minExtent = settings?.minExtent ?? 60;
    final current = settings?.currentExtent ?? maxExtent;
    final range = maxExtent - minExtent;

    // 0 = fully expanded, 1 = fully collapsed.
    final t = range <= 0
        ? 0.0
        : ((maxExtent - current) / range).clamp(0.0, 1.0).toDouble();
    final fade = Curves.easeOut.transform(t);

    final background =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final topPad = MediaQuery.of(context).padding.top;

    // Pinned title bar fades in over the last 40% of the collapse.
    final titleOpacity = ((t - 0.6) / 0.4).clamp(0.0, 1.0).toDouble();

    return Stack(
      fit: StackFit.expand,
      children: [
        // Cover + fade + identity: gone once collapsed.
        Opacity(
          opacity: 1 - fade,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: store.hasCover
                    ? () => showImageViewer(
                          context,
                          imageUrl: store.coverUrl!,
                          heroTag: 'store-cover-${store.id}',
                        )
                    : null,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (store.hasCover)
                      Hero(
                        tag: 'store-cover-${store.id}',
                        child: CachedNetworkImage(
                          imageUrl: store.coverUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: 1080,
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: PixelColors.orange.withOpacity(0.12),
                          ),
                        ),
                      )
                    else
                      ColoredBox(color: PixelColors.orange.withOpacity(0.12)),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            background.withOpacity(0),
                            background.withOpacity(0),
                            background.withOpacity(0.85),
                            background,
                          ],
                          stops: const [0.0, 0.45, 0.78, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: (store.logoUrl?.isNotEmpty ?? false)
                          ? () => showImageViewer(
                                context,
                                imageUrl: store.logoUrl!,
                                heroTag: 'store-logo-${store.id}',
                              )
                          : null,
                      child: Hero(
                        tag: 'store-logo-${store.id}',
                        child: _StoreLogo(
                          logoUrl: store.logoUrl,
                          name: store.name,
                          isDark: isDark,
                          size: 88,
                          border: 3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Glass(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              store.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${store.categoryName} · $cityName',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: textSecond,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Slim glass title bar, visible once collapsed. Content scrolls
        // underneath it. Only the text fades: a BackdropFilter inside an
        // Opacity layer would blur that layer instead of the page behind.
        if (titleOpacity > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: minExtent,
            child: Glass(
              borderRadius: BorderRadius.zero,
              showBorder: false,
              padding: EdgeInsets.fromLTRB(68, topPad, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Opacity(
                  opacity: titleOpacity,
                  child: Text(
                    store.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Back button: white over the photo, theme color once collapsed.
        Positioned(
          left: 12,
          top: topPad + 8,
          child: GlassIconButton(
            icon: Icons.arrow_back,
            label: 'Back',
            iconColor: Color.lerp(Colors.white, textPrimary, fade)!,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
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
  final String name;
  final bool isDark;
  final double size;
  final double border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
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
            color: Colors.black.withOpacity(0.10),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: logoUrl != null && logoUrl!.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: logoUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 240,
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
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 30,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  DETAILS: stats + follow, about, links
// ─────────────────────────────────────────

class _DetailsBlock extends StatelessWidget {
  const _DetailsBlock({
    required this.store,
    required this.extras,
    required this.isDark,
    required this.showFollow,
  });

  final StoreModel store;
  final StorePageExtras extras;
  final bool isDark;
  final bool showFollow;

  @override
  Widget build(BuildContext context) {
    final description = store.description.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FollowRow(store: store, isDark: isDark, showFollow: showFollow),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 14),
            _ExpandableText(text: description, isDark: isDark),
          ],
          if (extras.socialLinks.isNotEmpty) ...[
            const SizedBox(height: 14),
            _SocialLinks(links: extras.socialLinks, isDark: isDark),
          ],
        ],
      ),
    );
  }
}

/// "12 followers · 8 products" on the left, Follow button on the right.
class _FollowRow extends ConsumerStatefulWidget {
  const _FollowRow({
    required this.store,
    required this.isDark,
    required this.showFollow,
    this.showProducts = true,
    this.part = FollowPart.both,
  });

  final StoreModel store;
  final bool isDark;
  final bool showFollow;

  /// both: count + button in a row. count / button: just that piece, so a
  /// page can place them apart (they share the same follow state).
  final FollowPart part;

  /// False on service centres: they have no products, so the count is left
  /// out (and never fetched).
  final bool showProducts;

  @override
  ConsumerState<_FollowRow> createState() => _FollowRowState();
}

class _FollowRowState extends ConsumerState<_FollowRow> {
  bool _busy = false;

  Future<void> _toggle(bool currentlyFollowing) async {
    if (_busy) return;
    final storeId = widget.store.id;
    final override = ref.read(_followOverrideProvider(storeId).notifier);

    setState(() => _busy = true);
    override.state = !currentlyFollowing; // optimistic

    try {
      await StoreService.instance.toggleFollow(storeId);
      ref.invalidate(storePublicPageProvider(storeId)); // fresh count
      await ref.refresh(_followStateProvider(storeId).future);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      override.state = null; // back to the server's answer
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final storeId = widget.store.id;
    final isDark = widget.isDark;

    final server = ref.watch(_followStateProvider(storeId)).valueOrNull;
    final override = ref.watch(_followOverrideProvider(storeId));
    final following = override ?? server ?? false;

    // Show the new count straight away while the refetch is in flight.
    final delta = (override != null && server != null && override != server)
        ? (override ? 1 : -1)
        : 0;
    final followers = widget.store.followerCount + delta;
    final products = widget.showProducts
        ? ref.watch(_productCountProvider(storeId)).valueOrNull
        : null;

    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    final stats = StringBuffer(
      followers == 1 ? '1 follower' : '$followers followers',
    );
    if (products != null) {
      stats.write(products == 1 ? ' · 1 product' : ' · $products products');
    }

    if (widget.part == FollowPart.count) {
      return Text(
        stats.toString(),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textSecond,
        ),
      );
    }

    final compact = widget.part == FollowPart.button;

    final button = SizedBox(
      height: compact ? 36 : 40,
      child: ElevatedButton(
        onPressed: _busy ? null : () => _toggle(following),
        style: ElevatedButton.styleFrom(
          backgroundColor: following
              ? (isDark ? PixelColors.darkSurface : PixelColors.lightSurface)
              : PixelColors.orange,
          foregroundColor: following ? textPrimary : Colors.white,
          disabledBackgroundColor: following
              ? (isDark ? PixelColors.darkSurface : PixelColors.lightSurface)
              : PixelColors.orange,
          disabledForegroundColor: following ? textPrimary : Colors.white,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: following
                ? BorderSide(
                    color:
                        isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
                  )
                : BorderSide.none,
          ),
        ),
        child: Text(
          following ? 'Following' : 'Follow',
          style: TextStyle(
            fontSize: compact ? 13.5 : 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );

    if (compact) return widget.showFollow ? button : const SizedBox.shrink();

    return Row(
      children: [
        Expanded(
          child: Text(
            stats.toString(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: textSecond,
            ),
          ),
        ),
        if (widget.showFollow) button,
      ],
    );
  }
}

/// Description clamped to 3 lines, with More / Less only when it overflows.
class _ExpandableText extends StatefulWidget {
  const _ExpandableText({required this.text, required this.isDark});

  final String text;
  final bool isDark;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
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
              overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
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

class _SocialLinks extends StatelessWidget {
  const _SocialLinks({required this.links, required this.isDark});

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
//  MESSAGE BAR (pinned, glass)
// ─────────────────────────────────────────

class _MessageBar extends StatelessWidget {
  const _MessageBar({
    required this.store,
    required this.whatsappNumber,
    required this.isDark,
  });

  final StoreModel store;
  final String? whatsappNumber;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final iconColor =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Glass(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () => showStoreMessageSheet(
                  context,
                  storeId: store.id,
                  storeName: store.name,
                  storeLogoUrl: store.logoUrl,
                  isDark: isDark,
                  whatsappNumber: whatsappNumber,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: PixelColors.orange,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Message',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          if (store.hasLocation) ...[
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: 'Get directions',
              child: GestureDetector(
                onTap: () => DirectionsLauncher.openDirections(
                  lat: store.lat!,
                  lng: store.lng!,
                ),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: Icon(Icons.directions_outlined, color: iconColor),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  LOCATION SECTION
// ─────────────────────────────────────────

class _LocationSection extends StatelessWidget {
  const _LocationSection({
    required this.store,
    required this.cityName,
    required this.isDark,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;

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
            'Location',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (store.hasLocation)
            _MapPreview(lat: store.lat!, lng: store.lng!, isDark: isDark)
          else
            // Seller hasn't set a pin — show city text instead of
            // a blank or broken map widget.
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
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
        geometry: LatLng(widget.lat, widget.lng),
        iconImage: 'marker-15',
        // 'marker-15' ships with the MapLibre demo sprite sheet.
        // Swap for a custom branded pin before production by
        // calling ctrl.addImage() first, then referencing it here.
        iconSize: 1.5,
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
                  zoom: 15,
                ),
                onMapCreated: _onMapCreated,
                onStyleLoadedCallback: _onStyleLoaded,
                // Disable all user interaction — this is a preview,
                // not a navigation surface.
                zoomGesturesEnabled: false,
                rotateGesturesEnabled: false,
                scrollGesturesEnabled: false,
                tiltGesturesEnabled: false,
              ),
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
              backgroundColor: PixelColors.orange,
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