// lib/view/rides/rides_home_screen.dart
//
// Home of Rides: opened from the Rides banner on the Talent tab and from the
// "Transport & Delivery" card on the Market tab.
//
//   Rides / Find a ride        title and search (name, area, vehicle)
//   All, Boda, Taxi, Delivery  chips, plus "Available now"
//   List of riders             available first, then best rated
//
// Each rider is a service centre (an individual, or an organization such as
// a stage). Tapping one opens its centre page, where the customer can call,
// WhatsApp or message. Requests, live tracking and payments are not part of
// this version.
//
// One query loads the list (see DirectoryService); search and chips filter
// it on the phone.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/directory_models.dart';
import '../../services/directory_service.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/directory_widgets.dart';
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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(ridesProvider);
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

  List<String> _tags(DirectoryListing l) => [
        if (l.ride.type != null) l.ride.type!.label,
        if (l.ride.vehicle.isNotEmpty) l.ride.vehicle,
        if (l.ride.plate.isNotEmpty) l.ride.plate,
        if (l.ride.area.isNotEmpty) l.ride.area,
      ];

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final async = ref.watch(ridesProvider);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: p.accent,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: DirectoryHeader(
                  title: 'Rides',
                  subtitle: 'Find a ride',
                  searchHint: 'Search by name, area or vehicle',
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                ),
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
                  final shown = DirectoryFilter.rides(
                    all,
                    type: _type,
                    availableOnly: _availableOnly,
                    query: _search.text,
                  );
                  if (shown.isEmpty) {
                    return [
                      SliverToBoxAdapter(
                        child: DirectoryMessage(
                          text: all.isEmpty
                              ? 'No riders yet. Offer rides? Open a Rides '
                                  'centre from your Profile.'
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
                          return DirectoryCard(
                            listing: l,
                            fallbackIcon:
                                l.ride.type?.icon ?? Icons.local_taxi_outlined,
                            tags: _tags(l),
                            statusLabel:
                                l.ride.available ? 'Available' : 'Offline',
                            statusGood: l.ride.available,
                            onTap: () => _open(l),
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
