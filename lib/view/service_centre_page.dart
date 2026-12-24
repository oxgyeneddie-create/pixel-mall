// lib/view/service_centre_page.dart
//
// Buyer-facing page of a service centre (a `stores` row with
// store_type = 'service'). Opened by StorePublicPage, which hands service
// rows over to this widget, so every existing entry point keeps working.
//
// Deliberately different from the product store page:
//   - shorter flat cover, no fade, no glass identity card
//   - square rounded DP on the left, name under it on the page background
//   - no products block, except on Workshops (they sell what they make)
//   - blocks and their order come from ServiceLayoutSpec, chosen by the
//     centre's service category (hospitality, education, health, mobile,
//     workshop, general). See utils/service_layout.dart.
//   - Workshops have no cover photo: WorkshopHeader shows the profile photo
//     and the name instead of the cover + overlapping DP.
//
// Layout (top -> bottom):
//   1. Cover photo, square DP overlapping its bottom edge
//   2. Name, "kind · city · rating", followers + Follow
//   3. (mobile layout only) contact buttons
//   4. Blocks in spec order (hours, about, meals, location, reviews ...)
//   Pinned at the bottom (all layouts except mobile): contact bar.
//
// Food & Beverages (spec.takesOrders): the cover blurs into the page, the
// meals are listed on the page itself, and the contact bar is replaced by a
// small order pill (once something is picked) next to a message button.
//
// Not here yet: what the centre offers (menu, rooms, programmes,
// departments). That needs its own table and is the next step.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../models/store_model.dart';
import '../services/fnb_basket.dart';
import '../services/store_page_service.dart';
import '../utils/directions_launcher.dart';
import '../utils/service_kind.dart';
import '../utils/service_layout.dart';
import '../widgets/rides/ride_request_panel.dart';
import '../widgets/school/school_panel.dart';
import '../widgets/service/centre_details_card.dart';
import '../widgets/service/workshop_header.dart';
import '../widgets/service/workshop_products_section.dart';
import '../widgets/store/fnb_announcement_banner.dart';
import '../widgets/store/fnb_manage_sheet.dart';
import '../widgets/store/fnb_meals_section.dart';
import '../widgets/store/fnb_order_sheet.dart';
import '../widgets/store/fnb_owner_panel.dart';
import '../widgets/store/glass.dart';
import '../widgets/store/image_viewer.dart';
import '../widgets/store/store_go_to_section.dart';
import '../widgets/store/store_hours_section.dart';
import '../widgets/store/store_info_sections.dart';
import '../widgets/store/store_message_sheet.dart';
import '../widgets/store/store_reviews_section.dart';
import '../utils/photo_shape.dart';

// ─────────────────────────────────────────
//  PROVIDERS
// ─────────────────────────────────────────

/// Social links + the owner's WhatsApp on/off switch.
final _extrasProvider = FutureProvider.autoDispose
    .family<StorePageExtras, String>((ref, storeId) {
  return StorePageService.instance.fetchExtras(storeId);
});

/// City code -> display name (KLA -> Kampala).
final _cityNameProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, code) {
  if (code.isEmpty) return Future<String?>.value(null);
  return StorePageService.instance.fetchCityName(code);
});

// ─────────────────────────────────────────
//  PAGE
// ─────────────────────────────────────────

/// Which piece of the follow row to build, so a page can place the count and
/// the button apart. They share one follow state.
enum FollowPart { both, count, button }

class ServiceCentrePage extends ConsumerWidget {
  const ServiceCentrePage({
    super.key,
    required this.store,
    required this.isDark,
    required this.followRow,
    this.onStoreChanged,
  });

  final StoreModel store;
  final bool isDark;

  /// Called after the owner changed the centre's own details (settings), so
  /// the page can reload them.
  final VoidCallback? onStoreChanged;

  /// Followers + Follow button. Built by StorePublicPage because the
  /// follow state lives there.
  final Widget Function({required bool showFollow, FollowPart part}) followRow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = ServiceLayoutSpec.forCategory(store.categoryName);

    final extras = ref.watch(_extrasProvider(store.id)).valueOrNull ??
        StorePageExtras.empty;
    final isOwn =
        ref.watch(reviewSummaryProvider(store.id)).valueOrNull?.isOwnStore ??
            false;
    final cityName =
        ref.watch(_cityNameProvider(store.cityCode)).valueOrNull ??
            store.cityName;

    // WhatsApp is offered only when the owner switched it on AND saved a number.
    final number = store.whatsapp?.trim() ?? '';
    final whatsappNumber =
        (extras.whatsappEnabled && number.isNotEmpty) ? number : null;

    // The owner of a Food & Beverages centre sees their dashboard, menu and
    // orders right here instead of the customer view.
    final ownerFnb =
        isOwn && serviceKindFor(store.categoryName) == ServiceKind.fnb;

    // Food & Beverages pages show hours and About inside the header.
    final sections = [
      for (final s in spec.sections)
        if (!(spec.takesOrders &&
            (s == ServiceSection.about || s == ServiceSection.hours)))
          s,
    ];

    final inlineActions = spec.actionsFirst && !isOwn;
    final pinnedActions = !spec.actionsFirst && !isOwn && !spec.takesOrders;
    final showOrderBar = spec.takesOrders && !isOwn;
    final topPad = MediaQuery.of(context).padding.top;

    // Watching keeps the order alive while this page is open, including
    // while a dish page is on top of it.
    final basket = spec.takesOrders
        ? ref.watch(fnbBasketProvider(store.id))
        : const <BasketLine>[];

    final actions = _ContactActions(
      store: store,
      label: spec.actionLabel,
      whatsappNumber: whatsappNumber,
      isDark: isDark,
      hoursStoreId: spec.hoursUnderAction ? store.id : null,
    );

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: spec.takesOrders
                  ? _FnbHeader(
                      store: store,
                      spec: spec,
                      cityName: cityName,
                      isDark: isDark,
                      extras: extras,
                      isOwn: isOwn,
                      whatsappNumber: whatsappNumber,
                      followRow: followRow,
                    )
                  : spec.layout == ServiceLayout.workshop
                      ? WorkshopHeader(
                          store: store,
                          cityName: cityName,
                          isDark: isDark,
                          followRow: followRow(showFollow: !isOwn),
                        )
                      : _Header(
                          store: store,
                          spec: spec,
                          cityName: cityName,
                          isDark: isDark,
                          followRow: followRow(showFollow: !isOwn),
                        ),
            ),
            // The owner's announcement, for customers of an order-taking page.
            if (spec.takesOrders && !isOwn)
              SliverToBoxAdapter(
                child: FnbAnnouncementBanner(
                  storeId: store.id,
                  isDark: isDark,
                ),
              ),
            if (inlineActions)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: actions,
                ),
              ),
            // Rides and Education show their own details here; every other
            // kind returns an empty box.
            SliverToBoxAdapter(
              child: CentreDetailsCard(store: store, isOwn: isOwn),
            ),
            // Rides centres: "Request ride" for passengers, the request
            // list for the rider. Every other kind returns an empty box.
            SliverToBoxAdapter(
              child: RideRequestPanel(store: store, isOwn: isOwn),
            ),
            // Education centres: school page content, Register a child,
            // Enter classroom, and the school's own tools. Every other
            // kind returns an empty box.
            SliverToBoxAdapter(
              child: SchoolPanel(store: store, isOwn: isOwn),
            ),
            if (ownerFnb) ...[
              SliverToBoxAdapter(
                child: FnbOwnerPanel(
                  store: store,
                  cityName: cityName,
                  isDark: isDark,
                ),
              ),
              SliverToBoxAdapter(
                child: StoreReviewsSection(storeId: store.id, isDark: isDark),
              ),
            ] else
              for (var i = 0; i < sections.length; i++)
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Food & Beverages pages separate their blocks with a
                      // hairline on the page background.
                      if (spec.takesOrders &&
                          i > 0 &&
                          !_hasOwnRule(spec, sections[i - 1]))
                        _SectionDivider(isDark: isDark),
                      _buildSection(
                        sections[i],
                        spec: spec,
                        extras: extras,
                        cityName: cityName,
                        isOwn: isOwn,
                      ),
                    ],
                  ),
                ),
            SliverPadding(
              padding: EdgeInsets.only(
                bottom: pinnedActions
                    ? (spec.hoursUnderAction ? 150 : 120)
                    : (showOrderBar && basket.isNotEmpty ? 104 : 48),
              ),
            ),
          ],
        ),
        Positioned(
          left: 12,
          top: topPad + 8,
          child: GlassIconButton(
            icon: Icons.arrow_back,
            label: 'Back',
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        if (ownerFnb)
          Positioned(
            right: 12,
            top: topPad + 8,
            child: GlassIconButton(
              icon: Icons.settings_outlined,
              label: 'Settings',
              onTap: () async {
                final changed = await showFnbManageSheet(
                  context,
                  store: store,
                  isDark: isDark,
                );
                if (changed == true) onStoreChanged?.call();
              },
            ),
          ),
        if (pinnedActions)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Glass(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                12 + MediaQuery.of(context).padding.bottom,
              ),
              child: actions,
            ),
          ),
        if (showOrderBar && basket.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + MediaQuery.of(context).padding.bottom,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FnbOrderPill(
                itemCount: basket.itemCount,
                total: basket.total,
                onTap: () => showFnbOrderSheet(
                  context,
                  storeId: store.id,
                  storeName: store.name,
                  isDark: isDark,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSection(
    ServiceSection section, {
    required ServiceLayoutSpec spec,
    required StorePageExtras extras,
    required String cityName,
    required bool isOwn,
  }) {
    // Pages with dividers need less air above each title.
    final gap = spec.takesOrders ? 14.0 : 28.0;
    switch (section) {
      case ServiceSection.menu:
        return FnbMealsSection(
          storeId: store.id,
          isDark: isDark,
          canOrder: !isOwn,
          topPadding: gap,
        );
      case ServiceSection.about:
        return _AboutBlock(
          store: store,
          extras: extras,
          isDark: isDark,
          topPadding: spec.takesOrders ? gap : 24,
        );
      case ServiceSection.products:
        return WorkshopProductsSection(
          store: store,
          isOwn: isOwn,
          isDark: isDark,
        );
      case ServiceSection.hours:
        return StoreHoursSection(storeId: store.id, isDark: isDark);
      case ServiceSection.location:
        if (spec.quietLocation) {
          return StoreGoToSection(
            store: store,
            cityName: cityName,
            isDark: isDark,
            topPadding: gap,
          );
        }
        return StoreLocationSection(
          store: store,
          cityName: cityName,
          isDark: isDark,
          title: spec.locationTitle,
          showMap: spec.showMap,
        );
      case ServiceSection.reviews:
        return StoreReviewsSection(
          storeId: store.id,
          isDark: isDark,
          topPadding: gap,
        );
    }
  }

  /// The quiet location block draws its own line under itself, so no divider
  /// goes right after it.
  bool _hasOwnRule(ServiceLayoutSpec spec, ServiceSection previous) =>
      previous == ServiceSection.location && spec.quietLocation;
}

// ─────────────────────────────────────────
//  SECTION DIVIDER
// ─────────────────────────────────────────

/// Hairline between page blocks. The blocks carry their own top padding, so
/// this adds only a small gap above the line.
class _SectionDivider extends StatelessWidget {
  const _SectionDivider({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Divider(
        height: 1,
        thickness: 1,
        color: isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
      ),
    );
  }
}

// ─────────────────────────────────────────
//  HEADER: cover, DP, name
// ─────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.store,
    required this.spec,
    required this.cityName,
    required this.isDark,
    required this.followRow,
  });

  final StoreModel store;
  final ServiceLayoutSpec spec;
  final String cityName;
  final bool isDark;
  final Widget followRow;

  static const double _dpSize = 88;
  static const double _dpOverlap = 44;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final background =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    final meta = <String>[
      if (store.categoryName.isNotEmpty) store.categoryName,
      if (cityName.isNotEmpty) cityName,
      if (store.reviewCount > 0)
        '${store.rating.toStringAsFixed(1)} (${store.reviewCount})',
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: spec.coverHeight + topInset + _dpOverlap,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: spec.coverHeight + topInset,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: store.hasCover
                      ? () => showImageViewer(
                            context,
                            imageUrl: store.coverUrl!,
                            heroTag: 'service-cover-${store.id}',
                          )
                      : null,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, topInset + 4, 8, 0),
                    child: ClipRRect(
                      borderRadius: kPhotoTop,
                      child: _Cover(
                          url: store.hasCover ? store.coverUrl : null,
                          fade: spec.fadeCover,
                          background: background,
                        ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                bottom: 0,
                child: GestureDetector(
                  onTap: store.hasLogo
                      ? () => showImageViewer(
                            context,
                            imageUrl: store.logoUrl!,
                            heroTag: 'service-logo-${store.id}',
                          )
                      : null,
                  child: _Dp(
                    logoUrl: store.logoUrl,
                    name: store.name,
                    size: _dpSize,
                    ringColor: background,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                store.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: textPrimary,
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: textSecond),
                ),
              ],
              const SizedBox(height: 8),
              followRow,
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  FOOD & BEVERAGES HEADER
// ─────────────────────────────────────────

/// Cover with a wave edge, logo on the wave, then:
///
///     Name                         [Message] [Follow]
///     F&B · Kampala
///     1 follower
///     About text …
///
/// and the opening status ("Closed / Opens 8 AM") to the right of the logo.
/// No divider lines in this block, only spacing.
class _FnbHeader extends StatelessWidget {
  const _FnbHeader({
    required this.store,
    required this.spec,
    required this.cityName,
    required this.isDark,
    required this.extras,
    required this.isOwn,
    required this.whatsappNumber,
    required this.followRow,
  });

  final StoreModel store;
  final ServiceLayoutSpec spec;
  final String cityName;
  final bool isDark;
  final StorePageExtras extras;
  final bool isOwn;
  final String? whatsappNumber;
  final Widget Function({required bool showFollow, FollowPart part}) followRow;

  static const double _dpSize = 88;
  static const double _dpOverlap = 44;

  /// Message button. Follow keeps the brand colour (walnut).
  static const Color _messageColor = Color(0xFF7C3AED);

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final background =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    final category =
        store.categoryName == 'Food & Beverages' ? 'F&B' : store.categoryName;
    final meta = [
      if (category.isNotEmpty) category,
      if (cityName.isNotEmpty) cityName,
    ].join(' · ');

    final description = store.description.trim();
    final hasLinks = extras.socialLinks.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: spec.coverHeight + topInset + _dpOverlap,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: spec.coverHeight + topInset,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: store.hasCover
                      ? () => showImageViewer(
                            context,
                            imageUrl: store.coverUrl!,
                            heroTag: 'service-cover-${store.id}',
                          )
                      : null,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, topInset + 4, 8, 0),
                    child: ClipRRect(
                      borderRadius: kPhotoTop,
                      child: _Cover(
                          url: store.hasCover ? store.coverUrl : null,
                          fade: true,
                          wave: true,
                          background: background,
                        ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                bottom: 0,
                child: GestureDetector(
                  onTap: store.hasLogo
                      ? () => showImageViewer(
                            context,
                            imageUrl: store.logoUrl!,
                            heroTag: 'service-logo-${store.id}',
                          )
                      : null,
                  child: _Dp(
                    logoUrl: store.logoUrl,
                    name: store.name,
                    size: _dpSize,
                    ringColor: background,
                  ),
                ),
              ),
              Positioned(
                right: 16,
                bottom: 2,
                child: StoreHoursStatus(storeId: store.id, isDark: isDark),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          store.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: textPrimary,
                          ),
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: textSecond),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            followRow(showFollow: false, part: FollowPart.count),
                            if (store.reviewCount > 0)
                              Text(
                                ' · ★ ${store.rating.toStringAsFixed(1)}'
                                ' (${store.reviewCount})',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: textSecond,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!isOwn) ...[
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MessagePill(
                            store: store,
                            whatsappNumber: whatsappNumber,
                            isDark: isDark,
                            color: _messageColor,
                          ),
                          const SizedBox(width: 8),
                          followRow(showFollow: true, part: FollowPart.button),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (description.isNotEmpty || hasLinks) ...[
                const SizedBox(height: 14),
                if (description.isNotEmpty)
                  StoreExpandableText(text: description, isDark: isDark),
                if (hasLinks) ...[
                  const SizedBox(height: 12),
                  StoreSocialLinks(links: extras.socialLinks, isDark: isDark),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Message button, same size and shape as Follow, in its own colour. Opens
/// the message sheet (in-app chat, WhatsApp when the owner enabled it).
class _MessagePill extends StatelessWidget {
  const _MessagePill({
    required this.store,
    required this.whatsappNumber,
    required this.isDark,
    required this.color,
  });

  final StoreModel store;
  final String? whatsappNumber;
  final bool isDark;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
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
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: const Text(
          'Message',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// The page colour below a wave: high at both sides, dipping in the middle.
/// Painted over the bottom of the cover, so the photo ends on the curve.
class _WavePainter extends CustomPainter {
  const _WavePainter({required this.color});

  final Color color;

  static const double _side = 34; // curve height at the edges
  static const double _mid = 4; // curve height in the middle

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, h - _side)
      ..cubicTo(w * 0.28, h - _side, w * 0.30, h - _mid, w * 0.5, h - _mid)
      ..cubicTo(w * 0.70, h - _mid, w * 0.72, h - _side, w, h - _side)
      ..lineTo(w, h + 1)
      ..lineTo(0, h + 1)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color;
}

/// Cover photo. With [fade] the bottom blurs and dissolves into the page
/// background.
///
/// The blur is a second render of the same image masked with a gradient (a
/// BackdropFilter inside a ShaderMask would sample an empty layer and show
/// no blur, same note as my_store_card.dart). The image cache serves both
/// renders from one download.
///
/// Tuning (fractions of the cover height, top = 0):
///   _blurSigma       how soft the blurred copy is
///   _blurFrom/_blurTo  where the blurred copy fades in (clear -> fully blurred)
///   _fadeFrom/_fadeMid where the page colour starts to cover the photo
class _Cover extends StatelessWidget {
  const _Cover({
    required this.url,
    required this.fade,
    required this.background,
    this.wave = false,
  });

  final String? url;
  final bool fade;
  final Color background;

  /// Food & Beverages: a short blur at the bottom of the photo that ends on
  /// a clean wave, with the page colour below the curve.
  final bool wave;

  static const double _blurSigma = 26;
  static const double _blurFrom = 0.18;
  static const double _blurTo = 0.62;
  static const double _fadeFrom = 0.42;
  static const double _fadeMid = 0.78;

  // wave mode
  static const double _waveSigma = 18;
  static const double _waveBlurFrom = 0.5;
  static const double _waveBlurTo = 0.9;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: PixelColors.primary.withOpacity(0.12),
    );
    if (url == null) {
      if (!wave) return placeholder;
      // No cover photo yet: the wave still shapes the edge.
      return Stack(
        fit: StackFit.expand,
        children: [
          placeholder,
          Positioned.fill(
            child: CustomPaint(painter: _WavePainter(color: background)),
          ),
        ],
      );
    }

    Widget photo() => CachedNetworkImage(
          imageUrl: url!,
          fit: BoxFit.cover,
          memCacheWidth: 1080,
          errorWidget: (_, __, ___) => placeholder,
        );

    if (!fade) return photo();

    return Stack(
      fit: StackFit.expand,
      children: [
        photo(),
        // Clamp (below) smears the blur past its bounds, so it is clipped
        // to the cover. Without the clip a striped band shows under the
        // fade.
        ClipRect(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.transparent, Colors.black],
              stops: wave
                  ? const [_waveBlurFrom, _waveBlurTo]
                  : const [_blurFrom, _blurTo],
            ).createShader(bounds),
            child: ImageFiltered(
              // clamp repeats the edge pixels, so the photo's edge does not
              // blend with transparent (which left a light line).
              imageFilter: ImageFilter.blur(
                sigmaX: wave ? _waveSigma : _blurSigma,
                sigmaY: wave ? _waveSigma : _blurSigma,
                tileMode: TileMode.clamp,
              ),
              child: photo(),
            ),
          ),
        ),
        if (wave)
          // Page colour under a clean curve: high at the sides, dipping in
          // the middle.
          Positioned.fill(
            child: CustomPaint(painter: _WavePainter(color: background)),
          )
        else ...[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  background.withOpacity(0),
                  background.withOpacity(0.7),
                  background,
                ],
                stops: const [_fadeFrom, _fadeMid, 1.0],
              ),
            ),
          ),
          // Seals the last pixel row so no photo shows under the page colour.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2,
            child: ColoredBox(color: background),
          ),
        ],
      ],
    );
  }
}

/// Square rounded DP. Falls back to the first letter of the name.
class _Dp extends StatelessWidget {
  const _Dp({
    required this.logoUrl,
    required this.name,
    required this.size,
    required this.ringColor,
  });

  final String? logoUrl;
  final String name;
  final double size;
  final Color ringColor;

  static const double _ring = 3;
  static const double _radius = 22;

  @override
  Widget build(BuildContext context) {
    final hasLogo = logoUrl != null && logoUrl!.isNotEmpty;
    final initial = ColoredBox(
      color: PixelColors.primary,
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 32,
          ),
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ringColor,
        borderRadius: BorderRadius.circular(_radius),
        border: Border.all(color: ringColor, width: _ring),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius - _ring),
        child: hasLogo
            ? CachedNetworkImage(
                imageUrl: logoUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 240,
                errorWidget: (_, __, ___) => initial,
              )
            : initial,
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ABOUT
// ─────────────────────────────────────────

class _AboutBlock extends StatelessWidget {
  const _AboutBlock({
    required this.store,
    required this.extras,
    required this.isDark,
    this.topPadding = 24,
  });

  final StoreModel store;
  final StorePageExtras extras;
  final bool isDark;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final description = store.description.trim();
    final hasLinks = extras.socialLinks.isNotEmpty;
    if (description.isEmpty && !hasLinks) return const SizedBox.shrink();

    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, topPadding, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'About',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (description.isNotEmpty)
            StoreExpandableText(text: description, isDark: isDark),
          if (hasLinks) ...[
            const SizedBox(height: 14),
            StoreSocialLinks(links: extras.socialLinks, isDark: isDark),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  CONTACT BUTTONS
// ─────────────────────────────────────────

/// Main contact button (opens the message sheet) plus a directions shortcut
/// when the centre has a pin.
class _ContactActions extends StatelessWidget {
  const _ContactActions({
    required this.store,
    required this.label,
    required this.whatsappNumber,
    required this.isDark,
    this.hoursStoreId,
  });

  final StoreModel store;
  final String label;
  final String? whatsappNumber;
  final bool isDark;

  /// When set, the open/closed line shows under the buttons.
  final String? hoursStoreId;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final iconColor =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    final buttons = Row(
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
                backgroundColor: PixelColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                label,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
    );

    final hoursId = hoursStoreId;
    if (hoursId == null) return buttons;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        buttons,
        StoreHoursLine(storeId: hoursId, isDark: isDark),
      ],
    );
  }
}