// lib/widgets/market/kulya_browse.dart
//
// Kulya's body, under the picture header: category chips, a "Near me" row and
// the "Popular" grid, three to a row.
//
// Takes the raw rows from serviceCentresProvider, already ordered featured
// first then best rated, so "Popular" keeps that order.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/location_service.dart';
import '../../utils/currency_format.dart';
import '../service/ride_card.dart';
import 'fnb_centre_card.dart';

enum _Filter {
  groceries('Groceries'),
  takeaway('Takeaway'),
  drinks('Soft drinks & beverages');

  const _Filter(this.label);
  final String label;

  bool matches(Map<String, dynamic> centre) => switch (this) {
        takeaway => FnbOptions.fromDetails(centre['service_details']).takeaway,
        groceries => _sells(centre, 'groceries'),
        drinks => _sells(centre, 'drinks'),
      };

  /// True when an available menu item sits in [section].
  static bool _sells(Map<String, dynamic> centre, String section) =>
      ((centre['menu_items'] as List?) ?? const []).any(
        (m) =>
            m is Map &&
            m['is_available'] != false &&
            (m['section'] as String?)?.trim().toLowerCase() == section,
      );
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

  @override
  void initState() {
    super.initState();
    _locate();
  }

  /// One GPS reading. A refusal is fine: the "Near me" row stays hidden.
  Future<void> _locate() async {
    try {
      final result = await LocationService.instance.getCurrentSnapshot();
      if (!mounted || !result.isSuccess) return;
      setState(() => _me = result.position);
    } catch (e, st) {
      debugPrint('KulyaBrowse._locate failed: $e\n$st');
    }
  }

  /// Nearest first, with the distance in km. Places without a pin are left out.
  List<(Map<String, dynamic>, double)> _near(List<Map<String, dynamic>> all) {
    final me = _me;
    if (me == null) return const [];
    final found = <(Map<String, dynamic>, double)>[];
    for (final c in all) {
      final lat = (c['lat'] as num?)?.toDouble();
      final lng = (c['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      final metres = Geolocator.distanceBetween(
        me.latitude,
        me.longitude,
        lat,
        lng,
      );
      found.add((c, metres / 1000));
    }
    found.sort((a, b) => a.$2.compareTo(b.$2));
    return found.take(_nearMax).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final quiet =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final surface =
        isDark ? PixelColors.darkSurface : PixelColors.lightSurface;

    final filter = _filter;
    final shown = filter == null
        ? widget.centres
        : widget.centres.where(filter.matches).toList();
    final near = _near(shown);

    Widget title(String text) => SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
        );

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final f in _Filter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(f.label),
                      selected: filter == f,
                      showCheckmark: false,
                      onSelected: (on) =>
                          setState(() => _filter = on ? f : null),
                      labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: filter == f ? Colors.white : ink,
                      ),
                      backgroundColor: surface,
                      selectedColor: PixelColors.primary,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (near.isNotEmpty) ...[
          title('Near me'),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 84,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: near.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final (centre, km) = near[i];
                  return _NearCard(
                    centre: centre,
                    km: km,
                    surface: surface,
                    ink: ink,
                    quiet: quiet,
                    onTap: () => widget.onOpen(centre['id'] as String),
                  );
                },
              ),
            ),
          ),
        ],
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Nobody here offers ${filter!.label.toLowerCase()} yet',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: quiet),
              ),
            ),
          )
        else ...[
          title('Popular'),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.66,
              ),
              itemCount: shown.length,
              itemBuilder: (_, i) => FnbCentreCard(
                centre: shown[i],
                onTap: () => widget.onOpen(shown[i]['id'] as String),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _NearCard extends StatelessWidget {
  const _NearCard({
    required this.centre,
    required this.km,
    required this.surface,
    required this.ink,
    required this.quiet,
    required this.onTap,
  });

  final Map<String, dynamic> centre;
  final double km;
  final Color surface;
  final Color ink;
  final Color quiet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = (centre['name'] as String?)?.trim() ?? '';
    final logo = (centre['logo_url'] as String?)?.trim() ?? '';
    final cover = (centre['cover_url'] as String?)?.trim() ?? '';
    final url = logo.isNotEmpty ? logo : cover;
    final price = centre['starting_price'] as num?;
    const empty = ColoredBox(
      color: PixelColors.primary,
      child: Icon(Icons.restaurant_outlined, color: Colors.white38),
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: SizedBox(
        width: 220,
        child: Material(
          color: surface,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            child: Row(
              children: [
                SizedBox(
                  width: 76,
                  height: double.infinity,
                  child: url.isEmpty
                      ? empty
                      : CachedNetworkImage(
                          imageUrl: url,
                          fit: BoxFit.cover,
                          memCacheWidth: 240,
                          errorWidget: (_, __, ___) => empty,
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Service centre' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      Text(
                        RideCard.distanceLabel(km),
                        style: TextStyle(fontSize: 12, color: quiet),
                      ),
                      if (price != null && price > 0)
                        Text(
                          'From ${formatUgx(price)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
