// lib/view/explore_stores_screen.dart
//
// "Explore stores": opened from "Explore more" on the Market tab. Three rows
// at three sizes so they never read as one level:
//
//   Popular stores       big cards
//   Shops in your area   small wide cards, nearest first, with distance
//   <Category> rows      medium cards, one row per store category
//
// Nearby needs a position. The Market tab already holds one, so it is passed
// in; there is no second GPS request. Without it (permission denied or GPS
// off) the area row shows a short hint instead.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../services/store_directory_providers.dart';
import '../widgets/market/store_cards.dart';
import 'store_public_page.dart';

class ExploreStoresScreen extends ConsumerWidget {
  const ExploreStoresScreen({super.key, this.lat, this.lng});

  /// Position held by the Market tab, if it got one.
  final double? lat;
  final double? lng;

  /// About 100 m. Stops a few metres of GPS drift from refetching the row.
  static double _round(double v) => (v * 1000).round() / 1000;

  ({double lat, double lng})? get _coords =>
      (lat == null || lng == null) ? null : (lat: _round(lat!), lng: _round(lng!));

  void _openStore(BuildContext context, String storeId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StorePublicPage(storeId: storeId)),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    final coords = _coords;
    ref.invalidate(cityNamesProvider);
    ref.invalidate(explorePopularStoresProvider);
    ref.invalidate(storesByCategoryProvider);
    if (coords != null) ref.invalidate(exploreNearbyStoresProvider(coords));

    // Failures are logged by the providers and shown by each section, so
    // they must not escape the RefreshIndicator callback.
    Future<void> settle(Future<Object?> f) =>
        f.then<void>((_) {}, onError: (_) {});

    await Future.wait([
      settle(ref.read(explorePopularStoresProvider.future)),
      settle(ref.read(storesByCategoryProvider.future)),
      if (coords != null)
        settle(ref.read(exploreNearbyStoresProvider(coords).future)),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cityNames = ref.watch(cityNamesProvider).valueOrNull ?? const {};
    final coords = _coords;
    void open(String id) => _openStore(context, id);

    final bg =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        title: Text(
          'Explore stores',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
      ),
      body: RefreshIndicator(
        color: PixelColors.primary,
        backgroundColor:
            isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
        onRefresh: () => _refresh(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            // ── Popular ───────────────────────────────────────
            _Header(title: 'Popular stores', isDark: isDark),
            _StoreSection(
              async: ref.watch(explorePopularStoresProvider),
              kind: StoreCardKind.popular,
              cityNames: cityNames,
              isDark: isDark,
              errorMessage: "Couldn't load stores",
              emptyMessage: 'No stores yet',
              onRetry: () => ref.invalidate(explorePopularStoresProvider),
              onOpen: open,
            ),

            // ── In your area ──────────────────────────────────
            _Header(title: 'Shops in your area', isDark: isDark),
            if (coords == null)
              _Message(
                text: 'Turn on location to see shops near you.',
                isDark: isDark,
              )
            else
              _StoreSection(
                async: ref.watch(exploreNearbyStoresProvider(coords)),
                kind: StoreCardKind.nearby,
                cityNames: cityNames,
                isDark: isDark,
                errorMessage: "Couldn't load nearby shops",
                emptyMessage:
                    'No shops within ${kNearbyRadiusKm.toStringAsFixed(0)} km yet',
                onRetry: () =>
                    ref.invalidate(exploreNearbyStoresProvider(coords)),
                onOpen: open,
              ),

            // ── By category ───────────────────────────────────
            ..._categorySections(ref, cityNames, isDark, open),
          ],
        ),
      ),
    );
  }

  List<Widget> _categorySections(
    WidgetRef ref,
    Map<String, String> cityNames,
    bool isDark,
    ValueChanged<String> open,
  ) {
    return ref.watch(storesByCategoryProvider).when(
          loading: () => [
            SizedBox(
              height: StoreCardRow.heightFor(StoreCardKind.category),
              child: const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: PixelColors.primary,
                  ),
                ),
              ),
            ),
          ],
          error: (_, __) => [
            _SectionError(
              message: "Couldn't load categories",
              isDark: isDark,
              onRetry: () => ref.invalidate(storesByCategoryProvider),
            ),
          ],
          data: (groups) => [
            for (final group in groups) ...[
              _Header(title: group.name, isDark: isDark),
              StoreCardRow(
                stores: group.stores,
                kind: StoreCardKind.category,
                cityNames: cityNames,
                onOpen: open,
              ),
            ],
          ],
        );
  }
}

// ─────────────────────────────────────────
//  SECTION PIECES
// ─────────────────────────────────────────

/// A row of store cards with its own loading, error and empty states.
class _StoreSection extends StatelessWidget {
  const _StoreSection({
    required this.async,
    required this.kind,
    required this.cityNames,
    required this.isDark,
    required this.errorMessage,
    required this.emptyMessage,
    required this.onRetry,
    required this.onOpen,
  });

  final AsyncValue<List<Map<String, dynamic>>> async;
  final StoreCardKind kind;
  final Map<String, String> cityNames;
  final bool isDark;
  final String errorMessage;
  final String emptyMessage;
  final VoidCallback onRetry;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => SizedBox(
        height: StoreCardRow.heightFor(kind),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: PixelColors.primary,
            ),
          ),
        ),
      ),
      error: (_, __) => _SectionError(
        message: errorMessage,
        isDark: isDark,
        onRetry: onRetry,
      ),
      data: (stores) {
        if (stores.isEmpty) {
          return _Message(text: emptyMessage, isDark: isDark);
        }
        return StoreCardRow(
          stores: stores,
          kind: kind,
          cityNames: cityNames,
          onOpen: onOpen,
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.isDark});

  final String title;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: isDark
              ? PixelColors.darkTextPrimary
              : PixelColors.lightTextPrimary,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.isDark});

  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: isDark
              ? PixelColors.darkTextSecond
              : PixelColors.lightTextSecond,
        ),
      ),
    );
  }
}

class _SectionError extends StatelessWidget {
  const _SectionError({
    required this.message,
    required this.isDark,
    required this.onRetry,
  });

  final String message;
  final bool isDark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          Text(
            message,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? PixelColors.darkTextSecond
                  : PixelColors.lightTextSecond,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(foregroundColor: PixelColors.primary),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}