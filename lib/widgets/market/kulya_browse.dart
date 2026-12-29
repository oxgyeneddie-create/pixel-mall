// lib/widgets/market/kulya_browse.dart
//
// Kulya's body: filters, promo banner, "Near you" row, "Popular" list.
// Cards show the profile photo only: no cover photos, no blur.
// Takes rows from serviceCentresProvider, already ordered featured then rated.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/location_service.dart';
import '../service/ride_card.dart';

enum _Filter {
  dineIn('Dine in'),
  takeaway('Takeaway'),
  drinks('Drinks & beverages');

  const _Filter(this.label);
  final String label;

  bool matches(Map<String, dynamic> centre) => switch (this) {
        dineIn => FnbOptions.fromDetails(centre['service_details']).dineIn,
        takeaway => FnbOptions.fromDetails(centre['service_details']).takeaway,
        drinks => ((centre['menu_items'] as List?) ?? const []).any((m) {
            if (m is! Map || m['is_available'] == false) return false;
            final section = (m['section'] as String? ?? '').toLowerCase();
            return section.contains('drink') || section.contains('beverage');
          }),
      };
}

/// A sliver.
class KulyaBrowse extends StatefulWidget {
  const KulyaBrowse({super.key, required this.centres, required this.onOpen});

  final List<Map<String, dynamic>> centres;
  final ValueChanged<String> onOpen;

  @override
  State<KulyaBrowse> createState() => _KulyaBrowseState();
}

class _KulyaBrowseState extends State<KulyaBrowse> {
  static const int _nearMax = 10;
  _Filter? _filter;
  Position? _me;
  bool _locating = true;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    try {
      final result = await LocationService.instance.getCurrentSnapshot();
      if (mounted && result.isSuccess) _me = result.position;
    } catch (e, st) {
      debugPrint('KulyaBrowse._locate failed: $e\n$st');
    }
    if (mounted) setState(() => _locating = false);
  }

  List<(Map<String, dynamic>, double)> _near(List<Map<String, dynamic>> all) {
    final me = _me;
    if (me == null) return const [];
    final found = <(Map<String, dynamic>, double)>[];
    for (final c in all) {
      final lat = (c['lat'] as num?)?.toDouble();
      final lng = (c['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      final metres = Geolocator.distanceBetween(
          me.latitude, me.longitude, lat, lng);
      found.add((c, metres / 1000));
    }
    found.sort((a, b) => a.$2.compareTo(b.$2));
    return found.take(_nearMax).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink =
        dark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final quiet =
        dark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final filter = _filter;
    final shown = filter == null
        ? widget.centres
        : widget.centres.where(filter.matches).toList();
    final near = _near(shown);

    Widget title(String text) => SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          sliver: SliverToBoxAdapter(
            child: Text(text,
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
          ),
        );

    Widget note(String text, {VoidCallback? retry}) => SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                  child: Text(text,
                      style: TextStyle(fontSize: 13, color: quiet))),
              if (retry != null)
                TextButton(onPressed: retry, child: const Text('Try again')),
            ]),
          ),
        );

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(children: [
              for (final f in _Filter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: filter == f,
                    showCheckmark: false,
                    selectedColor: PixelColors.primary,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: filter == f ? Colors.white : ink),
                    onSelected: (on) =>
                        setState(() => _filter = on ? f : null),
                  ),
                ),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: _PromoBanner()),
        title('Near you'),
        if (_locating)
          note('Finding you…')
        else if (_me == null)
          note('Turn on location to see places near you.', retry: () {
            setState(() => _locating = true);
            _locate();
          })
        else if (near.isEmpty)
          note('No places with a map pin here yet.')
        else
          SliverToBoxAdapter(
            child: SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: near.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final (centre, km) = near[i];
                  return SizedBox(
                    width: 272,
                    child: _PlaceCard(
                      centre: centre,
                      distance: RideCard.distanceLabel(km),
                      background: Colors.black,
                      ink: Colors.white,
                      onTap: () => widget.onOpen(centre['id'] as String),
                    ),
                  );
                },
              ),
            ),
          ),
        title('Popular'),
        if (shown.isEmpty)
          note(filter == null
              ? 'No places to eat here yet. Be the first to open one.'
              : 'Nobody here offers ${filter.label.toLowerCase()} yet.'),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.separated(
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => SizedBox(
              height: 112,
              child: _PlaceCard(
                centre: shown[i],
                ink: ink,
                background: Colors.transparent,
                onTap: () => widget.onOpen(shown[i]['id'] as String),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Photo on the left, name, town and stars on the right.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.centre,
    required this.ink,
    required this.background,
    required this.onTap,
    this.distance,
  });

  final Map<String, dynamic> centre;
  final Color ink;
  final Color background;
  final VoidCallback onTap;
  final String? distance;

  @override
  Widget build(BuildContext context) {
    final name = (centre['name'] as String?)?.trim() ?? '';
    final town = (centre['location'] as String?)?.trim() ?? '';
    final url = (centre['logo_url'] as String?)?.trim() ?? '';
    final rating = (centre['rating'] as num?)?.round() ?? 0;
    const empty = ColoredBox(
      color: PixelColors.primary,
      child: Icon(Icons.restaurant_outlined, color: Colors.white70),
    );

    return MediaQuery.withNoTextScaling(
      child: Material(
        color: background,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          child: Row(children: [
            SizedBox.square(
              dimension: 112,
              child: url.isEmpty
                  ? empty
                  : CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      memCacheWidth: 336,
                      errorWidget: (_, __, ___) => empty,
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (distance != null)
                      Text('Pixel_Mall',
                          style: TextStyle(fontSize: 9, color: ink)),
                    Text(name.isEmpty ? 'Restaurant' : name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 17,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: ink)),
                    if (town.isNotEmpty)
                      Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Icon(Icons.location_on_outlined,
                                size: 14, color: ink),
                            Flexible(
                              child: Text(town,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: ink)),
                            ),
                          ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                        child: Text(distance ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11, color: Color(0xFF1FA7C4))),
                      ),
                      for (var i = 0; i < 5; i++)
                        Icon(i < rating ? Icons.star : Icons.star_border,
                            size: 14, color: const Color(0xFFFFB300)),
                    ]),
                  ],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Slides through the images in the public "promos" storage bucket.
/// Upload or delete a file there and the banner follows.
class _PromoBanner extends StatefulWidget {
  const _PromoBanner();

  @override
  State<_PromoBanner> createState() => _PromoBannerState();
}

class _PromoBannerState extends State<_PromoBanner> {
  final _pages = PageController();
  List<String> _urls = const [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bucket = Supabase.instance.client.storage.from('promos');
      final files = await bucket.list();
      if (!mounted) return;
      setState(() => _urls = [
            for (final f in files)
              if (!f.name.startsWith('.')) bucket.getPublicUrl(f.name),
          ]);
      if (_urls.length < 2) return;
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_pages.hasClients) return;
        _pages.animateToPage(
          (_pages.page!.round() + 1) % _urls.length,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      });
    } catch (e, st) {
      debugPrint('PromoBanner failed: $e\n$st');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_urls.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 160,
          child: PageView.builder(
            controller: _pages,
            itemCount: _urls.length,
            itemBuilder: (_, i) => CachedNetworkImage(
              imageUrl: _urls[i],
              fit: BoxFit.cover,
              memCacheWidth: 1080,
              errorWidget: (_, __, ___) =>
                  const ColoredBox(color: PixelColors.primary),
            ),
          ),
        ),
      ),
    );
  }
}
