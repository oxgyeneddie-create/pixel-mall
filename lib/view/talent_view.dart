// lib/view/talent_view.dart
//
// The Talent tab. Display-only: all creating and editing stays in Profile.
//
// Top to bottom:
//   header → Explore all → four service banners (Stays, Rides, Kulya,
//   Education; a row that scrolls sideways) → Careers (LinkedIn-style rows,
//   first six) → Jobs in your region (cards that scroll sideways, within
//   25 km) → "Explore more service providers" (chips that scroll sideways)
//   → People open to work → a down arrow. Swiping up past the end of the
//   page switches to the Market tab (swipe only; the arrow is not a button).
//
// The banner photos are not in the app. They sit in the public
// `stay-assets` bucket (see lib/utils/stay_assets.dart) so they can change
// without a release:
//   banner-stays.webp, banner-rides.webp, banner-kulya.webp,
//   banner-education.webp
// Portrait, about 400 x 750, WebP, under 100 KB each. Until a photo is
// uploaded the banner shows a plain coloured panel with its icon.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/location_service.dart';
import '../services/talent_apply_service.dart';
import '../services/talent_service.dart';
import '../utils/service_kind.dart';
import '../utils/stay_assets.dart';
import '../widgets/talent/talent_cards.dart';
import 'service_centres_screen.dart';
import 'stays/stays_home_screen.dart';
import 'talent/people_list_screen.dart';
import 'talent/talent_list_screen.dart';
import 'talent/talent_navigation.dart';

// ─────────────────────────────────────────
//  WER HAND-OFF
//  The "Music, dance & drama" tile opens the WER music app.
//  Fill these in once WER exposes a deep link and a store listing:
//    _werDeepLink : a scheme WER registers, e.g. 'wer://home'
//    _werStoreUrl : its Play Store page, used if WER isn't installed
//  While both are empty the tile shows a message instead of failing.
// ─────────────────────────────────────────
const String _werDeepLink = '';
const String _werStoreUrl = '';

/// Category slugs the banners resolve against (talent categories).
const String _ridesSlug = 'transport';
const String _kulyaSlug = 'food-beverage';
const String _educationSlug = 'education';

/// Jobs shown on the Talent tab; the rest are under "See more".
const int _jobsShown = 6;

/// Categories that already have a banner at the top, so they are not
/// repeated as chips.
const Set<String> _bannerSlugs = {
  _ridesSlug,
  _kulyaSlug,
  _educationSlug,
  'real-estate-accommodation',
};

const Widget _careersList = TalentListScreen(
  title: 'Careers',
  initialKind: TalentKind.jobs,
  showKindFilter: false,
);

const double _bannerHeight = 250;
const double _bannerWidth = 136;

/// "Jobs in your region" cards. Height holds the card at the largest text
/// scale the row allows (1.15).
const double _regionCardWidth = 288;
const double _regionCardHeight = 176;

class TalentView extends ConsumerWidget {
  const TalentView({super.key, this.onSwipeToMarket});

  /// Called when the person swipes up past the end of the page. The shell
  /// uses it to switch to the Market tab.
  final VoidCallback? onSwipeToMarket;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(careersProvider);
    ref.invalidate(openToWorkProvider);
    ref.invalidate(talentCategoriesProvider);
    ref.invalidate(regionJobsProvider);
    ref.invalidate(appliedJobIdsProvider);
    try {
      await Future.wait([
        ref.read(careersProvider.future),
        ref.read(talentCategoriesProvider.future),
      ]);
    } catch (e) {
      debugPrint('TalentView refresh failed: $e');
    }
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _notify(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openWer(BuildContext context) async {
    if (_werDeepLink.isEmpty && _werStoreUrl.isEmpty) {
      _notify(context, 'WER is not linked yet.');
      return;
    }
    try {
      if (_werDeepLink.isNotEmpty &&
          await launchUrl(
            Uri.parse(_werDeepLink),
            mode: LaunchMode.externalApplication,
          )) {
        return;
      }
      if (_werStoreUrl.isNotEmpty &&
          await launchUrl(
            Uri.parse(_werStoreUrl),
            mode: LaunchMode.externalApplication,
          )) {
        return;
      }
      if (context.mounted) _notify(context, "Couldn't open WER.");
    } catch (e, st) {
      debugPrint('Opening WER failed: $e\n$st');
      if (context.mounted) _notify(context, "Couldn't open WER.");
    }
  }

  /// One tile / banner target for a category row: Stays and Food have their
  /// own homes, everything else opens the standard list.
  Widget _pageFor(Map<String, dynamic> row) {
    final name = (row['name'] ?? '').toString();
    final id = row['id'] as String?;
    switch (serviceKindFor(name)) {
      case ServiceKind.stays:
        return const StaysHomeScreen();
      case ServiceKind.fnb:
        if (id != null) {
          return ServiceCentresScreen(categoryId: id, categoryName: name);
        }
        break;
      case ServiceKind.generic:
        break;
    }
    return TalentListScreen(
      title: name,
      categoryId: id,
      initialKind: TalentKind.services,
      showKindFilter: false,
    );
  }

  /// Banners resolve their category by slug, because the tab may not have
  /// loaded the categories yet when the banner is tapped.
  Future<void> _openBySlug(
    BuildContext context,
    WidgetRef ref,
    String slug,
  ) async {
    try {
      final rows = await ref.read(talentCategoriesProvider.future);
      final row = rows.cast<Map<String, dynamic>?>().firstWhere(
            (r) => r?['slug'] == slug,
            orElse: () => null,
          );
      if (!context.mounted) return;
      if (row == null) {
        _notify(context, 'This service is not available yet.');
        return;
      }
      _push(context, _pageFor(row));
    } catch (e, st) {
      debugPrint('TalentView open $slug failed: $e\n$st');
      if (context.mounted) _notify(context, "Couldn't open this. Try again.");
    }
  }

  /// Asks for location (the one place on this tab that may show the system
  /// prompt, and only because the person tapped), then reloads the row.
  Future<void> _enableLocation(BuildContext context, WidgetRef ref) async {
    final result = await LocationService.instance.getCurrentSnapshot();
    if (!context.mounted) return;
    if (result.isSuccess) {
      ref.invalidate(regionJobsProvider);
      return;
    }
    switch (result.status) {
      case LocationStatus.serviceDisabled:
        _notify(context, 'Turn on location on your phone to see jobs near you.');
      case LocationStatus.permissionDeniedForever:
        _notify(
          context,
          'Location is blocked. Allow it for Pixel Mall in your phone settings.',
        );
      default:
        _notify(context, "Couldn't get your location. Try again.");
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = TalentPalette.of(context);
    final careers = ref.watch(careersProvider);
    final categories = ref.watch(talentCategoriesProvider);
    final people = ref.watch(openToWorkProvider);
    final region = ref.watch(regionJobsProvider);

    const sidePad = 16.0;

    return Scaffold(
      backgroundColor: p.background,
      body: RefreshIndicator(
        color: p.accent,
        onRefresh: () => _refresh(ref),
        child: _EndPullListener(
          onTriggered: onSwipeToMarket,
          child: CustomScrollView(
            slivers: [
              // ── Collapsing header
              SliverAppBar(
                pinned: true,
                expandedHeight: 150,
                backgroundColor: p.background,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                flexibleSpace: FlexibleSpaceBar(
                  centerTitle: false,
                  titlePadding:
                      const EdgeInsetsDirectional.only(start: 16, bottom: 14),
                  title: Text(
                    'Talents',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ),

              // ── Explore all (words only)
              SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    onTap: () => _push(
                      context,
                      const TalentListScreen(title: 'Explore all'),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        'Explore all',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: p.link,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Four service banners (sideways row)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: _bannerHeight,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _ServiceBanner(
                        title: 'Stays',
                        file: 'banner-stays.webp',
                        icon: Icons.apartment_outlined,
                        fallback: const Color(0xFF4A3322),
                        onExplore: () => _push(context, const StaysHomeScreen()),
                      ),
                      const SizedBox(width: 10),
                      _ServiceBanner(
                        title: 'Rides',
                        file: 'banner-rides.webp',
                        icon: Icons.local_taxi_outlined,
                        fallback: const Color(0xFF3B2A1E),
                        onExplore: () => _openBySlug(context, ref, _ridesSlug),
                      ),
                      const SizedBox(width: 10),
                      _ServiceBanner(
                        title: 'Kulya',
                        file: 'banner-kulya.webp',
                        icon: Icons.restaurant_outlined,
                        fallback: const Color(0xFF5A3A2A),
                        onExplore: () => _openBySlug(context, ref, _kulyaSlug),
                      ),
                      const SizedBox(width: 10),
                      _ServiceBanner(
                        title: 'Education',
                        file: 'banner-education.webp',
                        icon: Icons.school_outlined,
                        fallback: const Color(0xFF3E3226),
                        onExplore: () =>
                            _openBySlug(context, ref, _educationSlug),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Careers
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: 'Explore career opportunities',
                  palette: p,
                  onSeeMore: () => _push(context, _careersList),
                ),
              ),
              SliverToBoxAdapter(
                child: careers.when(
                  loading: () => SizedBox(
                    height: 120,
                    child: Center(
                      child: CircularProgressIndicator(color: p.accent),
                    ),
                  ),
                  error: (e, _) => SizedBox(
                    height: 120,
                    child: TalentErrorState(
                      onRetry: () => ref.invalidate(careersProvider),
                    ),
                  ),
                  data: (jobs) {
                    if (jobs.isEmpty) {
                      return const SizedBox(
                        height: 120,
                        child: TalentEmptyState(label: 'No jobs posted yet'),
                      );
                    }
                    final shown = jobs.take(_jobsShown).toList();
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: sidePad),
                      child: Column(
                        children: [
                          for (var i = 0; i < shown.length; i++) ...[
                            if (i > 0)
                              Divider(height: 1, thickness: 1, color: p.border),
                            TalentJobRow(
                              job: shown[i],
                              onTap: () => openJobDetail(context, shown[i]),
                            ),
                          ],
                          if (jobs.length >= _jobsShown) ...[
                            Divider(height: 1, thickness: 1, color: p.border),
                            InkWell(
                              onTap: () => _push(context, _careersList),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                child: Center(
                                  child: Text(
                                    'See more jobs',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: p.link,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),

              // ── Jobs in your region: cards that scroll sideways
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: 'Jobs in your region',
                  palette: p,
                ),
              ),
              SliverToBoxAdapter(
                child: region.when(
                  loading: () => SizedBox(
                    height: _regionCardHeight,
                    child: Center(
                      child: CircularProgressIndicator(color: p.accent),
                    ),
                  ),
                  error: (e, _) => SizedBox(
                    height: 120,
                    child: TalentErrorState(
                      onRetry: () => ref.invalidate(regionJobsProvider),
                    ),
                  ),
                  data: (result) {
                    if (result.status == RegionJobsStatus.needsLocation) {
                      return _LocationPrompt(
                        palette: p,
                        onEnable: () => _enableLocation(context, ref),
                      );
                    }
                    if (result.jobs.isEmpty) {
                      return const SizedBox(
                        height: 96,
                        child: TalentEmptyState(
                          label: 'No jobs within 25 km yet',
                        ),
                      );
                    }
                    return MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.15,
                      child: SizedBox(
                        height: _regionCardHeight,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: sidePad),
                          itemCount: result.jobs.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, i) {
                            final job = result.jobs[i];
                            return SizedBox(
                              width: _regionCardWidth,
                              child: TalentJobCard(
                                job: job,
                                distanceKm: result.distanceKm[job['id']],
                                onTap: () => openJobDetail(context, job),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),

              // ── Service providers: chips that scroll sideways
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: 'Explore more service providers',
                  palette: p,
                  onSeeMore: () => _push(
                    context,
                    const TalentListScreen(
                      title: 'Service providers',
                      initialKind: TalentKind.services,
                      showKindFilter: false,
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: categories.when(
                  loading: () => SizedBox(
                    height: 56,
                    child: Center(
                      child: CircularProgressIndicator(color: p.accent),
                    ),
                  ),
                  error: (e, _) => SizedBox(
                    height: 120,
                    child: TalentErrorState(
                      onRetry: () => ref.invalidate(talentCategoriesProvider),
                    ),
                  ),
                  data: (rows) {
                    final chips = [
                      for (final r in rows)
                        if (!_bannerSlugs.contains(r['slug']))
                          Map<String, dynamic>.from(r),
                    ];
                    return SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: sidePad),
                        // The last chip hands off to WER instead of a list.
                        itemCount: chips.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          if (i == chips.length) {
                            return _CategoryChip(
                              label: 'Music, dance & drama',
                              icon: TalentCategoryVisuals.iconFor('mdd'),
                              onTap: () => _openWer(context),
                            );
                          }
                          final row = chips[i];
                          return _CategoryChip(
                            label: (row['name'] ?? '').toString(),
                            icon: TalentCategoryVisuals.iconFor(
                              row['slug'] as String?,
                            ),
                            onTap: () => _push(context, _pageFor(row)),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),

              // ── People open to work
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: 'People open to work',
                  palette: p,
                  onSeeMore: () => _push(context, const PeopleListScreen()),
                ),
              ),
              SliverToBoxAdapter(
                child: people.when(
                  loading: () => SizedBox(
                    height: 120,
                    child: Center(
                      child: CircularProgressIndicator(color: p.accent),
                    ),
                  ),
                  error: (e, _) => SizedBox(
                    height: 120,
                    child: TalentErrorState(
                      onRetry: () => ref.invalidate(openToWorkProvider),
                    ),
                  ),
                  data: (rows) {
                    if (rows.isEmpty) {
                      return const SizedBox(
                        height: 120,
                        child: TalentEmptyState(
                          label: 'Nobody is open to work yet',
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: sidePad),
                      child: Column(
                        children: [
                          for (var i = 0; i < rows.length; i++) ...[
                            if (i > 0)
                              Divider(height: 1, thickness: 1, color: p.border),
                            TalentPersonRow(
                              profile: rows[i],
                              onTap: () => openPersonDetail(context, rows[i]),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),

              // ── End of page: swipe up for Market
              const SliverToBoxAdapter(child: _MarketHint()),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SECTION HEADER
// ─────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.palette,
    this.onSeeMore,
  });

  final String title;
  final TalentPalette palette;

  /// Null hides the "See more" button.
  final VoidCallback? onSeeMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
          if (onSeeMore != null)
            TextButton(
              onPressed: onSeeMore,
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: palette.link,
              ),
              child: const Text('See more'),
            )
          else
            const SizedBox(height: 28),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SERVICE BANNER  (tall photo, title, Explore pill)
// ─────────────────────────────────────────

class _ServiceBanner extends StatelessWidget {
  const _ServiceBanner({
    required this.title,
    required this.file,
    required this.icon,
    required this.fallback,
    required this.onExplore,
  });

  final String title;
  final String file;
  final IconData icon;
  final Color fallback;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final panel = ColoredBox(
      color: fallback,
      child: Center(child: Icon(icon, size: 36, color: Colors.white38)),
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Semantics(
        button: true,
        label: 'Explore $title',
        child: GestureDetector(
          onTap: onExplore,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: _bannerWidth,
            height: _bannerHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: StayAssets.url(file),
                    fit: BoxFit.cover,
                    memCacheWidth: 400,
                    placeholder: (_, __) => panel,
                    errorWidget: (_, __, ___) => panel,
                  ),
                  // Keeps the white text readable on any photo.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black87],
                        stops: [0.4, 1],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Explore',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: p.onAccent,
                            ),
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
      ),
    );
  }
}

// ─────────────────────────────────────────
//  CATEGORY CHIP  (small icon + name; the row scrolls sideways)
// ─────────────────────────────────────────

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Material(
        color: p.surface,
        shape: StadiumBorder(side: BorderSide(color: p.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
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

// ─────────────────────────────────────────
//  LOCATION PROMPT  (Jobs in your region, before location is allowed)
// ─────────────────────────────────────────

class _LocationPrompt extends StatelessWidget {
  const _LocationPrompt({required this.palette, required this.onEnable});

  final TalentPalette palette;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(Icons.location_on_outlined, size: 20, color: palette.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'See jobs within 25 km of you',
              style: TextStyle(fontSize: 14, color: palette.textSecond),
            ),
          ),
          TextButton(
            onPressed: onEnable,
            style: TextButton.styleFrom(foregroundColor: palette.link),
            child: const Text('Turn on location'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  END OF PAGE  (down arrow + hint; not a button)
// ─────────────────────────────────────────

class _MarketHint extends StatelessWidget {
  const _MarketHint();

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 36),
      child: ExcludeSemantics(
        child: Column(
          children: [
            Icon(Icons.keyboard_arrow_down, size: 28, color: p.accent),
            Text(
              'Swipe up for Market',
              style: TextStyle(fontSize: 13, color: p.textSecond),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fires [onTriggered] once per drag when the finger pulls the page past
/// its end by [_threshold]. Only drags count: a fling that merely reaches
/// the bottom does nothing, so the switch is always deliberate. Covers both
/// Android (clamping: overscroll notifications) and iOS (bouncing: pixels
/// beyond the extent). Never consumes the notification, so pull-to-refresh
/// at the top is unaffected.
class _EndPullListener extends StatefulWidget {
  const _EndPullListener({required this.onTriggered, required this.child});

  final VoidCallback? onTriggered;
  final Widget child;

  @override
  State<_EndPullListener> createState() => _EndPullListenerState();
}

class _EndPullListenerState extends State<_EndPullListener> {
  static const double _threshold = 72;

  double _pull = 0;
  bool _fired = false;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;

    if (n is ScrollStartNotification || n is ScrollEndNotification) {
      _pull = 0;
      _fired = false;
      return false;
    }
    if (n.metrics.extentAfter > 0) {
      _pull = 0;
      return false;
    }

    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll > 0) {
      _pull += n.overscroll;
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      final beyond = n.metrics.pixels - n.metrics.maxScrollExtent;
      if (beyond > 0) _pull = beyond;
    }

    if (!_fired && _pull >= _threshold) {
      _fired = true;
      HapticFeedback.selectionClick();
      widget.onTriggered?.call();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: widget.child,
    );
  }
}
