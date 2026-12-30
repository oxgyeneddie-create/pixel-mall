// lib/widgets/market/kulya_browse.dart
//
// Kulya's body: filters, promo banner, "Near you" row, "Popular" list.
// Search and sort run on the phone over the loaded rows: no extra requests.
// Cards show the profile photo only: no cover photos, no blur.
// Takes rows from serviceCentresProvider, already ordered featured then rated.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import '../../view/stays/stay_extras.dart';
import 'package:geolocator/geolocator.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/location_service.dart';
import '../service/ride_card.dart';

enum _Filter {
  dineIn('Dine in', Icons.restaurant),
  takeaway('Takeaway', Icons.shopping_bag_outlined),
  drinks('Drinks & beverages', Icons.local_bar_outlined);

  const _Filter(this.label, this.icon);
  final String label;
  final IconData icon;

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

enum _Sort {
  recommended('Recommended'),
  rating('Top rated'),
  nearest('Nearest first');

  const _Sort(this.label);
  final String label;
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
  final _search = TextEditingController();
  _Filter? _filter;
  _Sort _sort = _Sort.recommended;
  Position? _me;
  LocationStatus? _status;
  bool _locating = true;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    if (!_locating) setState(() => _locating = true);
    final result = await LocationService.instance.getCurrentSnapshot();
    if (!mounted) return;
    setState(() {
      _status = result.status;
      _me = result.position;
      _locating = false;
    });
  }

  /// Asks again, and opens settings when asking can no longer work.
  Future<void> _setLocation() async {
    await _locate();
    try {
      if (_status == LocationStatus.serviceDisabled) {
        await Geolocator.openLocationSettings();
      } else if (_status == LocationStatus.permissionDeniedForever) {
        await Geolocator.openAppSettings();
      }
    } catch (e, st) {
      debugPrint('KulyaBrowse._setLocation failed: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Open your phone settings and allow location.')));
      }
    }
  }

  double? _km(Map<String, dynamic> c) {
    final me = _me;
    final lat = (c['lat'] as num?)?.toDouble();
    final lng = (c['lng'] as num?)?.toDouble();
    if (me == null || lat == null || lng == null) return null;
    return Geolocator.distanceBetween(me.latitude, me.longitude, lat, lng) /
        1000;
  }

  bool _matchesQuery(Map<String, dynamic> c, String query) {
    if (query.isEmpty) return true;
    final dishes = ((c['menu_items'] as List?) ?? const [])
        .whereType<Map>()
        .where((m) => m['is_available'] != false)
        .map((m) => m['name']);
    return [c['name'], c['location'], ...dishes]
        .any((v) => v is String && v.toLowerCase().contains(query));
  }

  Future<void> _pickSort() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<_Sort>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final s in _Sort.values)
            if (s != _Sort.nearest || _me != null)
              ListTile(
                title: Text(s.label),
                trailing: s == _sort ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(sheet, s),
              ),
        ]),
      ),
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = _Colors.of(context);
    final query = _search.text.trim().toLowerCase();
    final shown = widget.centres
        .where((e) => _filter?.matches(e) ?? true)
        .where((e) => _matchesQuery(e, query))
        .toList();

    final near = shown.where((e) => _km(e) != null).toList()
      ..sort((a, b) => _km(a)!.compareTo(_km(b)!));

    if (_sort == _Sort.rating) {
      double r(Map<String, dynamic> m) => (m['rating'] as num?)?.toDouble() ?? 0;
      shown.sort((a, b) => r(b).compareTo(r(a)));
    } else if (_sort == _Sort.nearest) {
      shown.sort((a, b) => (_km(a) ?? double.infinity)
          .compareTo(_km(b) ?? double.infinity));
    }

    Widget card(Map<String, dynamic> centre) {
      final km = _km(centre);
      return _PlaceCard(
        centre: centre,
        distance: km == null ? null : RideCard.distanceLabel(km),
        onTap: () => widget.onOpen(centre['id'] as String),
      );
    }

    Widget title(String text) => SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Text(text,
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: c.ink)),
          ),
        );

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c.border),
    );

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(children: [
              for (final f in _Filter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ChoiceChip(
                    avatar: Icon(f.icon, size: 18, color: c.ink),
                    label: Text(f.label),
                    selected: _filter == f,
                    showCheckmark: false,
                    backgroundColor: c.card,
                    selectedColor: c.tint,
                    side: BorderSide(
                        color: _filter == f ? PixelColors.primary : c.border),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 10),
                    labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: c.ink),
                    onSelected: (on) =>
                        setState(() => _filter = on ? f : null),
                  ),
                ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: Row(children: [Expanded(child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              onTapOutside: (_) => FocusScope.of(context).unfocus(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search dishes or restaurants...',
                filled: true,
                fillColor: c.card,
                prefixIcon: Icon(Icons.search, color: c.quiet),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MapSearchButton(category: 'food%'),
                    IconButton(
                      tooltip: 'Sort',
                      icon: Icon(Icons.tune, color: c.quiet),
                      onPressed: _pickSort,
                    ),
                  ],
                ),
                border: border,
                enabledBorder: border,
              ),
            )),
              const ServiceMenuButton(category: 'food%', orders: true),
            ]),
          ),
        ),
        const SliverPadding(
          padding: EdgeInsets.only(top: 12),
          sliver: SliverToBoxAdapter(child: _PromoBanner()),
        ),
        title('Near you'),
        if (near.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: _NearNote(
                colors: c,
                text: _locating
                    ? 'Finding you…'
                    : _me == null
                        ? 'Turn on location to see places near you.'
                        : 'No places with a map pin here yet.',
                onSetLocation: !_locating && _me == null ? _setLocation : null,
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: SizedBox(
              height: _PlaceCard.height,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: near.length.clamp(0, _nearMax),
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) =>
                    SizedBox(width: 300, child: card(near[i])),
              ),
            ),
          ),
        title('Popular'),
        if (shown.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: Text(
                query.isNotEmpty
                    ? 'Nothing matches "${_search.text.trim()}".'
                    : _filter == null
                        ? 'No places to eat here yet. Be the first to open one.'
                        : 'Nobody here offers ${_filter!.label.toLowerCase()} yet.',
                style: TextStyle(fontSize: 13, color: c.quiet),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.separated(
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => card(shown[i]),
          ),
        ),
      ],
    );
  }
}

class _Colors {
  const _Colors(this.card, this.border, this.tint, this.ink, this.quiet);

  final Color card, border, tint, ink, quiet;

  static _Colors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const _Colors(
              PixelColors.darkSurface,
              PixelColors.darkBorder,
              Color(0xFF3A2A1E),
              PixelColors.darkTextPrimary,
              PixelColors.darkTextSecond)
          : const _Colors(
              PixelColors.lightSurface,
              PixelColors.lightBorder,
              Color(0xFFF3EBE2),
              PixelColors.lightTextPrimary,
              PixelColors.lightTextSecond);
}

class _NearNote extends StatelessWidget {
  const _NearNote({required this.colors, required this.text, this.onSetLocation});

  final _Colors colors;
  final String text;
  final VoidCallback? onSetLocation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.tint,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.location_on_outlined, color: colors.quiet),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: TextStyle(fontSize: 13, color: colors.quiet)),
            if (onSetLocation != null)
              TextButton.icon(
                onPressed: onSetLocation,
                style: TextButton.styleFrom(
                    foregroundColor: colors.ink, padding: EdgeInsets.zero),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Set your location'),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Photo on the left; name, menu sections, town and real rating beside it.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.centre, required this.onTap, this.distance});

  static const double height = 124;
  static const double _photo = 98;

  final Map<String, dynamic> centre;
  final VoidCallback onTap;
  final String? distance;

  @override
  Widget build(BuildContext context) {
    final c = _Colors.of(context);
    final name = (centre['name'] as String?)?.trim() ?? '';
    final town = (centre['location'] as String?)?.trim() ?? '';
    final url = (centre['logo_url'] as String?)?.trim() ?? '';
    final rating = (centre['rating'] as num?)?.toDouble() ?? 0;
    final reviews = (centre['review_count'] as num?)?.toInt() ?? 0;
    // No cuisine column exists, so the menu's own sections say what's cooking.
    final sections = ((centre['menu_items'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => (m['section'] as String?)?.trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .take(2)
        .join(' • ');
    final meta = TextStyle(fontSize: 13, color: c.quiet);
    const empty = ColoredBox(
      color: PixelColors.primary,
      child: Icon(Icons.restaurant_outlined, color: Colors.white70),
    );

    return MediaQuery.withNoTextScaling(
      child: Material(
        color: c.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.all((height - _photo) / 2),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: _photo,
                    child: url.isEmpty
                        ? empty
                        : CachedNetworkImage(
                            imageUrl: url,
                            fit: BoxFit.cover,
                            memCacheWidth: 300,
                            errorWidget: (_, __, ___) => empty,
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.isEmpty ? 'Restaurant' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: c.ink)),
                      if (sections.isNotEmpty)
                        Text(sections,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta),
                      if (town.isNotEmpty || distance != null) ...[
                        const SizedBox(height: 6),
                        Row(children: [
                          Icon(Icons.location_on_outlined,
                              size: 15, color: c.quiet),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                                [
                                  if (town.isNotEmpty) town,
                                  if (distance != null) distance!,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: meta),
                          ),
                        ]),
                      ],
                      const SizedBox(height: 6),
                      Row(children: [
                        const Icon(Icons.star_rounded,
                            size: 17, color: Color(0xFFFFB300)),
                        const SizedBox(width: 4),
                        if (reviews == 0)
                          Text('No reviews yet', style: meta)
                        else ...[
                          Text(rating.toStringAsFixed(1),
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: c.ink)),
                          Text(
                              ' ($reviews ${reviews == 1 ? 'review' : 'reviews'})',
                              style: meta),
                        ],
                      ]),
                    ],
                  ),
                ),
              ]),
            ),
          ),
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