// lib/view/rides/rides_home_screen.dart
//
// Home of Rides: opened from the Rides banner on the Talent tab and from the
// "Transport & Delivery" card on the Market tab.
//
//   picture header                the art says it (see ArtHeaderSliver)
//   search                     by name, area or vehicle
//   All, Boda, Taxi, Delivery  chips, plus "Available now"
//   List of riders             available first, then best rated
//
// Each rider is a service centre (an individual, or an organization such as
// a stage), shown as a big card: vehicle photo, face, "Negotiable", and a
// View profile button (see RideCard). The rider's page is where the customer
// can call, WhatsApp, message or send a ride request. Live tracking and
// payments are not part of this version.
//
// One query loads the list (see DirectoryService); search and chips filter
// it on the phone. When the person allows location, one GPS reading puts the
// nearest riders first and shows "2.3 km away" (straight line, no map API).
// If they say no, the list works exactly as before.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../models/directory_models.dart';
import '../../services/directory_service.dart';
import '../../services/location_service.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/list_your_service.dart';
import '../../widgets/service/near_you_row.dart';
import '../../widgets/service/art_header.dart';
import '../../widgets/service/directory_widgets.dart';
import '../../widgets/service/ride_card.dart';
import '../stays/stay_extras.dart';
import '../store_public_page.dart';

class RidesHomeScreen extends ConsumerStatefulWidget {
  const RidesHomeScreen({super.key});

  @override
  ConsumerState<RidesHomeScreen> createState() => _RidesHomeScreenState();
}

class _RidesHomeScreenState extends ConsumerState<RidesHomeScreen> {
  final _search = TextEditingController();
  RideType? _type;
  bool _availableOnly = false;
  Position? _me;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  /// One GPS reading, never a stream. A refusal is fine: no distances.
  Future<void> _locate() async {
    try {
      final result = await LocationService.instance.getCurrentSnapshot();
      if (!mounted || !result.isSuccess) return;
      setState(() => _me = result.position);
    } catch (e, st) {
      debugPrint('RidesHomeScreen._locate failed: $e\n$st');
    }
  }

  /// Straight-line km from the person to each rider that has a location.
  Map<String, double> _distances(List<DirectoryListing> all) {
    final me = _me;
    if (me == null) return const {};
    return {
      for (final l in all)
        if (l.hasLocation)
          l.storeId: Geolocator.distanceBetween(
                me.latitude,
                me.longitude,
                l.lat!,
                l.lng!,
              ) /
              1000,
    };
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(ridesProvider);
    ref.invalidate(nearYouProvider);
    try {
      await ref.read(ridesProvider.future);
    } catch (_) {
      // The error state below already shows it, with a Retry.
    }
  }

  void _open(DirectoryListing l) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StorePublicPage(storeId: l.storeId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final async = ref.watch(ridesProvider);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        top: false, // the picture header handles the status bar
        child: RefreshIndicator(
          color: p.accent,
          edgeOffset: MediaQuery.paddingOf(context).top + kToolbarHeight,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              ArtHeaderSliver(
                title: 'Rides',
                art: ArtHeader.rides,
                action: ListYourService.button(
                  categoryName: 'transport',
                  button: 'Register as rider',
                  onCreated: _refresh,
                ),
              ),
              SliverToBoxAdapter(
                child: DirectorySearch(
                  hint: 'Search by name, area or vehicle',
                  suffix: const MapSearchButton(category: 'transport%'),
                  menu: const ServiceMenuButton(category: 'transport%'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SliverToBoxAdapter(
                child: NearYouRow(noun: 'riders', category: 'transport%'),
              ),
              SliverToBoxAdapter(
                child: DirectoryChipRow(
                  chips: [
                    DirectoryChip(
                      label: 'All',
                      selected: _type == null,
                      onTap: () => setState(() => _type = null),
                    ),
                    for (final t in RideType.values)
                      DirectoryChip(
                        label: t.label,
                        icon: t.icon,
                        selected: _type == t,
                        onTap: () => setState(() => _type = t),
                      ),
                    DirectoryChip(
                      label: 'Available now',
                      selected: _availableOnly,
                      onTap: () =>
                          setState(() => _availableOnly = !_availableOnly),
                    ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ...async.when<List<Widget>>(
                loading: () => [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64),
                      child: Center(
                        child: CircularProgressIndicator(color: p.accent),
                      ),
                    ),
                  ),
                ],
                error: (e, _) => [
                  SliverToBoxAdapter(
                    child: DirectoryMessage(
                      text: e is DirectoryException
                          ? e.message
                          : "Couldn't load riders.",
                      actionLabel: 'Retry',
                      onAction: _refresh,
                    ),
                  ),
                ],
                data: (all) {
                  final km = _distances(all);
                  final shown = DirectoryFilter.rides(
                    all,
                    type: _type,
                    availableOnly: _availableOnly,
                    query: _search.text,
                    distancesKm: km,
                  );
                  if (shown.isEmpty) {
                    return [
                      SliverToBoxAdapter(
                        child: DirectoryMessage(
                          text: all.isEmpty
                              ? 'No riders yet.'
                              : 'No riders match. Try another type or search.',
                        ),
                      ),
                    ];
                  }
                  return [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      sliver: SliverList.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, i) {
                          final l = shown[i];
                          return RideCard(
                            listing: l,
                            distanceKm: km[l.storeId],
                            onOpen: () => _open(l),
                          );
                        },
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
