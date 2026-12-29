// lib/view/stays/stays_home_screen.dart
//
// Home of Stays: opened from the "Real Estate & Accommodation" card on the
// Market tab. Layout follows the StayHub mockup:
//
//   StayHub / Welcome to stay
//   Find your stay        (search; submitting opens Explore all)
//   Hero banner           (opens Explore all)
//   Popular destinations  (Kampala, Wakiso, Jinja, Entebbe -> stays in that
//                          town; "More areas" opens a plain text list)
//   Discovery             (Hotels, Beaches, Spa, Rentals, Clubs, Tour places)
//
// Only the Near you row reads the database. The photos are the fixed files in
// the stay-assets bucket (see stay_assets.dart); the stays themselves load
// on Explore all. My bookings is the row at the bottom.

import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../utils/stay_assets.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/list_your_service.dart';
import '../../widgets/service/near_you_row.dart';
import 'my_stay_bookings_screen.dart';
import 'stay_explore_screen.dart';
import 'stay_extras.dart';
import 'stay_widgets.dart';

const double _destinationWidth = 112;
const double _destinationHeight = 140;

class StaysHomeScreen extends StatefulWidget {
  const StaysHomeScreen({super.key});

  @override
  State<StaysHomeScreen> createState() => _StaysHomeScreenState();
}

class _StaysHomeScreenState extends State<StaysHomeScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _explore({StayGroup? group, String? town, String query = ''}) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StayExploreScreen(
          group: group,
          town: town,
          initialQuery: query,
        ),
      ),
    );
  }

  /// The areas without photos: a plain text list in a bottom sheet.
  Future<void> _showMoreAreas() async {
    final p = StayPalette.of(context);
    final town = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.bg,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Text('More areas', style: p.h2.copyWith(fontSize: 20)),
            const SizedBox(height: 8),
            for (final name in StayAssets.moreDestinations) ...[
              Divider(height: 1, thickness: 1, color: p.border),
              InkWell(
                onTap: () => Navigator.of(sheetContext).pop(name),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      Expanded(child: Text(name, style: p.body)),
                      Icon(Icons.chevron_right, color: p.muted),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (town != null && mounted) _explore(town: town);
  }

  static IconData _groupIcon(StayGroup g) => switch (g) {
        StayGroup.hotels => Icons.hotel_outlined,
        StayGroup.beaches => Icons.beach_access_outlined,
        StayGroup.spas => Icons.spa_outlined,
        StayGroup.rentals => Icons.home_work_outlined,
        StayGroup.clubs => Icons.nightlife_outlined,
        StayGroup.tours => Icons.landscape_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _header(p),
            _searchField(p),
            _hero(p),
            const NearYouRow(noun: 'stays', category: 'real estate%'),
            _sectionTitle(
              p,
              'Popular destinations',
              action: 'More areas',
              onAction: _showMoreAreas,
            ),
            _destinations(p),
            _sectionTitle(
              p,
              'Discovery',
              action: 'Explore all',
              onAction: _explore,
            ),
            _discovery(p),
            _bookingsRow(p),
            _linkRow(p, 'Saved places', const SavedStaysScreen()),
            _linkRow(p, 'Search on map', const StayMapScreen()),
          ],
        ),
      ),
    );
  }

  Widget _header(StayPalette p) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 0, 0),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back, color: p.text),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const Spacer(),
            const ListYourService.button(
              categoryName: 'real estate',
              button: 'Register property',
            ),
          ],
        ),
      );

  Widget _bookingsRow(StayPalette p) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Column(
          children: [
            Divider(height: 1, thickness: 1, color: p.border),
            InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MyStayBookingsScreen(),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  children: [
                    Expanded(child: Text('My bookings', style: p.bodyBold)),
                    Icon(Icons.chevron_right, color: p.muted),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _linkRow(StayPalette p, String label, Widget screen) => InkWell(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => screen)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Expanded(child: Text(label, style: p.bodyBold)),
              Icon(Icons.chevron_right, color: p.muted),
            ],
          ),
        ),
      );

  Widget _searchField(StayPalette p) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('StayHub', style: p.h1.copyWith(fontSize: 30)),
            const SizedBox(height: 2),
            Text(
              'Welcome to stay',
              style: p.h2.copyWith(color: p.muted, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => _explore(query: v.trim()),
              style: p.body,
              decoration: InputDecoration(
                hintText: 'Find your stay',
                hintStyle: p.body.copyWith(color: p.muted),
                prefixIcon: Icon(Icons.search, color: p.muted),
                filled: true,
                fillColor: p.chip,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _hero(StayPalette p) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: SizedBox(
            height: 212,
            child: Stack(
              fit: StackFit.expand,
              children: [
                StayPhoto(
                  url: StayAssets.url(StayAssets.heroFile),
                  radius: 0,
                ),
                ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 18,
                  child: Text(
                    'Explore\nUganda\u2019s nature',
                    style: p.h1.copyWith(
                      fontSize: 28,
                      height: 1.1,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _explore(group: StayGroup.tours),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _sectionTitle(
    StayPalette p,
    String title, {
    String? action,
    VoidCallback? onAction,
  }) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 26, 12, 10),
        child: Row(
          children: [
            Expanded(child: Text(title, style: p.h2.copyWith(fontSize: 20))),
            if (action != null)
              TextButton(
                onPressed: onAction,
                child: Text(
                  action,
                  style: p.bodyBold.copyWith(fontSize: 14, color: p.accent),
                ),
              ),
          ],
        ),
      );

  Widget _destinations(StayPalette p) => SizedBox(
        height: _destinationHeight,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: StayAssets.destinations.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => SizedBox(
            width: _destinationWidth,
            child: _destinationTile(p, StayAssets.destinations[i]),
          ),
        ),
      );

  Widget _destinationTile(StayPalette p, StayDestination d) => SizedBox(
        height: _destinationHeight,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              StayPhoto(url: StayAssets.url(d.file), radius: 0),
              ColoredBox(color: Colors.black.withValues(alpha: 0.25)),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Text(
                  d.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: p.bodyBold.copyWith(fontSize: 16, color: Colors.white),
                ),
              ),
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _explore(town: d.name),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _discovery(StayPalette p) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: GridView.count(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 3.2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final g in StayGroup.values) _discoveryChip(p, g),
          ],
        ),
      );

  Widget _discoveryChip(StayPalette p, StayGroup g) => Material(
        color: p.chip,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _explore(group: g),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                StayPhoto(
                  url: StayAssets.url(StayAssets.groupFile(g)),
                  width: 44,
                  height: 44,
                  radius: 22,
                  icon: _groupIcon(g),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    g.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: p.bodyBold.copyWith(fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
