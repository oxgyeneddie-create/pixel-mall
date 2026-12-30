// lib/widgets/service/near_you_row.dart
//
// "Near you": a sideways row of service centres of one kind, nearest first.
// Says so when there are none within range, and offers to turn location on
// when it is off. It never prompts for permission until the person taps.
//
// Distance is straight line, worked out on the phone from the centres that
// have a saved location. One query per kind, no new SQL. If one kind ever
// passes 200 located centres, move this to a database function.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/stay_models.dart';
import '../../services/location_service.dart';
import '../../utils/stay_theme.dart';
import '../../view/store_public_page.dart';

const double _radiusKm = 25;

/// Pick one: [category] is a name pattern ('real estate%'), [categoryId] an id.
typedef NearKind = ({String? category, String? categoryId});

typedef _Place = ({
  String id,
  String name,
  String? photo,
  String? type,
  double km,
});

/// Null means location is off or not allowed yet.
final nearYouProvider = FutureProvider.autoDispose
    .family<List<_Place>?, NearKind>((ref, kind) async {
  try {
    final permission = await Geolocator.checkPermission();
    final allowed = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
    if (!allowed || !await Geolocator.isLocationServiceEnabled()) return null;
    final me = (await LocationService.instance.getCurrentSnapshot()).position;
    if (me == null) return null;

    var query = Supabase.instance.client
        .from('stores')
        .select('id, name, logo_url, cover_url, lat, lng, '
            'service_details, categories!category_id!inner(name)')
        .eq('store_type', 'service')
        .eq('is_active', true)
        .not('lat', 'is', null)
        .not('lng', 'is', null);
    if (kind.categoryId != null) {
      query = query.eq('category_id', kind.categoryId!);
    }
    if (kind.category != null) {
      query = query.ilike('categories.name', kind.category!);
    }

    final places = <_Place>[];
    for (final row in await query.limit(200)) {
      final km = Geolocator.distanceBetween(
            me.latitude,
            me.longitude,
            (row['lat'] as num).toDouble(),
            (row['lng'] as num).toDouble(),
          ) /
          1000;
      if (km > _radiusKm) continue;
      final logo = row['logo_url'] as String?;
      places.add((
        id: row['id'] as String,
        name: row['name'] as String,
        photo: logo != null && logo.isNotEmpty
            ? logo
            : row['cover_url'] as String?,
        km: km,
        type: StayDetails.fromServiceDetails(row['service_details'])
            .type
            ?.label,
      ));
    }
    places.sort((a, b) => a.km.compareTo(b.km));
    return places.take(12).toList();
  } catch (e, st) {
    debugPrint('nearYouProvider failed: $e\n$st');
    rethrow;
  }
});

class NearYouRow extends ConsumerWidget {
  const NearYouRow({
    super.key,
    required this.noun,
    this.category,
    this.categoryId,
  });

  /// Plural, lower case: "stays", "riders".
  final String noun;
  final String? category;
  final String? categoryId;

  NearKind get _kind => (category: category, categoryId: categoryId);

  Future<void> _turnOn(WidgetRef ref) async {
    final result = await LocationService.instance.getCurrentSnapshot();
    if (result.status == LocationStatus.permissionDeniedForever) {
      await Geolocator.openAppSettings();
    } else if (result.status == LocationStatus.serviceDisabled) {
      await Geolocator.openLocationSettings();
    }
    if (ref.context.mounted) ref.invalidate(nearYouProvider(_kind));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = StayPalette.of(context);

    Widget note(String text, [String? action, VoidCallback? onTap]) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: Row(
            children: [
              Expanded(child: Text(text, style: p.meta)),
              if (action != null)
                TextButton(
                  onPressed: onTap,
                  child: Text(action, style: TextStyle(color: p.accent)),
                ),
            ],
          ),
        );

    final body = ref.watch(nearYouProvider(_kind)).when(
          loading: () => note('Looking around you…'),
          error: (_, __) => note(
            "Couldn't check what's nearby.",
            'Retry',
            () => ref.invalidate(nearYouProvider(_kind)),
          ),
          data: (places) {
            if (places == null) {
              return note(
                'Turn on location to see $noun near you.',
                'Turn on',
                () => _turnOn(ref),
              );
            }
            if (places.isEmpty) {
              return note('No $noun within ${_radiusKm.round()} km yet.');
            }
            return SizedBox(
              height: 112 + MediaQuery.textScalerOf(context).scale(68),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: places.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) => _card(context, p, places[i]),
              ),
            );
          },
        );

    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text('Near you', style: p.h2),
          ),
          body,
        ],
      ),
    );
  }

  Widget _card(BuildContext context, StayPalette p, _Place place) {
    final fallback = ColoredBox(
      color: p.chip,
      child: Icon(Icons.storefront_outlined, color: p.muted),
    );
    final photo = place.photo;
    return SizedBox(
      width: 148,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StorePublicPage(storeId: place.id),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 148,
                height: 104,
                child: photo == null || photo.isEmpty
                    ? fallback
                    : Image.network(
                        photo,
                        fit: BoxFit.cover,
                        cacheWidth: 444,
                        errorBuilder: (_, __, ___) => fallback,
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              place.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: p.bodyBold.copyWith(fontSize: 14),
            ),
            if (place.type != null)
              Text(
                place.type!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: p.meta.copyWith(color: p.accent),
              ),
            Text(
              place.km < 1
                  ? '${(place.km * 1000).round()} m away'
                  : '${place.km.toStringAsFixed(1)} km away',
              style: p.meta,
            ),
          ],
        ),
      ),
    );
  }
}
