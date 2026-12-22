// lib/view/education/education_home_screen.dart
//
// Home of Education: opened from the Education banner on the Talent tab and
// from the Education card on the Market tab.
//
//   picture header                the art says it (see ArtHeaderSliver)
//   search                        by name or place
//   All, Near me, Nursery ...     level chips; Near me sorts by distance
//   List of schools               flat rows, details left, picture right
//   "Is your school missing?"     note under the list
//
// Each school is an organization service centre. Tapping one opens its
// centre page, where a parent can message it with the Enquire button.
//
// One query loads the list (see DirectoryService); search, chips and the
// distance sort all work on the phone. Distance is a straight line from one
// GPS reading, the same as Rides; a refusal just means no distances.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../models/directory_models.dart';
import '../../services/directory_service.dart';
import '../../services/location_service.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/art_header.dart';
import '../../widgets/service/directory_widgets.dart';
import '../../widgets/service/school_row.dart';
import '../store_public_page.dart';

class EducationHomeScreen extends ConsumerStatefulWidget {
  const EducationHomeScreen({super.key});

  @override
  ConsumerState<EducationHomeScreen> createState() =>
      _EducationHomeScreenState();
}

class _EducationHomeScreenState extends ConsumerState<EducationHomeScreen> {
  final _search = TextEditingController();
  SchoolLevel? _level;
  bool _nearFirst = false;
  Position? _me;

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

  /// One GPS reading, never a stream. Returns whether a position was found.
  Future<bool> _locate() async {
    try {
      final result = await LocationService.instance.getCurrentSnapshot();
      if (!mounted || !result.isSuccess) return false;
      setState(() => _me = result.position);
      return _me != null;
    } catch (e, st) {
      debugPrint('EducationHomeScreen._locate failed: $e\n$st');
      return false;
    }
  }

  Future<void> _toggleNear() async {
    if (_nearFirst) {
      setState(() => _nearFirst = false);
      return;
    }
    if (_me == null && !await _locate()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Turn on location to sort schools by distance.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _nearFirst = true);
  }

  /// Straight-line km from the person to each school that has a location.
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

  /// Nearest first when "Near me" is on. Schools without a saved location go
  /// last, and ties keep the incoming order (best rated first). List.sort is
  /// not stable, so ties are broken by index.
  List<DirectoryListing> _ordered(
    List<DirectoryListing> shown,
    Map<String, double> km,
  ) {
    if (!_nearFirst || km.isEmpty) return shown;
    final indexed = [for (var i = 0; i < shown.length; i++) (i, shown[i])];
    indexed.sort((a, b) {
      final da = km[a.$2.storeId];
      final db = km[b.$2.storeId];
      if (da != null && db != null && da != db) return da.compareTo(db);
      if (da != null && db == null) return -1;
      if (da == null && db != null) return 1;
      return a.$1 - b.$1;
    });
    return [for (final e in indexed) e.$2];
  }

  Future<void> _refresh() async {
    ref.invalidate(schoolsProvider);
    try {
      await ref.read(schoolsProvider.future);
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
    final async = ref.watch(schoolsProvider);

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
              const ArtHeaderSliver(
                title: 'Education',
                art: ArtHeader.education,
              ),
              SliverToBoxAdapter(
                child: DirectorySearch(
                  hint: 'Search by school name or place',
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SliverToBoxAdapter(
                child: DirectoryChipRow(
                  chips: [
                    DirectoryChip(
                      label: 'All',
                      selected: _level == null,
                      onTap: () => setState(() => _level = null),
                    ),
                    DirectoryChip(
                      label: 'Near me',
                      icon: Icons.near_me_outlined,
                      selected: _nearFirst,
                      onTap: _toggleNear,
                    ),
                    for (final l in SchoolLevel.values)
                      DirectoryChip(
                        label: l.label,
                        selected: _level == l,
                        onTap: () => setState(() => _level = l),
                      ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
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
                          : "Couldn't load schools.",
                      actionLabel: 'Retry',
                      onAction: _refresh,
                    ),
                  ),
                ],
                data: (all) {
                  final km = _distances(all);
                  final shown = _ordered(
                    DirectoryFilter.schools(
                      all,
                      level: _level,
                      query: _search.text,
                    ),
                    km,
                  );
                  if (shown.isEmpty) {
                    return [
                      SliverToBoxAdapter(
                        child: DirectoryMessage(
                          text: all.isEmpty
                              ? 'No schools yet. Run a school? Open an '
                                  'Education centre from your Profile.'
                              : 'No schools match. Try another level or '
                                  'search.',
                        ),
                      ),
                    ];
                  }
                  return [
                    SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        thickness: 1,
                        indent: 20,
                        endIndent: 20,
                        color: p.border,
                      ),
                      itemBuilder: (context, i) {
                        final l = shown[i];
                        return SchoolRow(
                          listing: l,
                          distanceKm: km[l.storeId],
                          onTap: () => _open(l),
                        );
                      },
                    ),
                    const SliverToBoxAdapter(child: _MissingSchoolNote()),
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

/// Under the list: tells a school owner where to put their school on the app.
class _MissingSchoolNote extends StatelessWidget {
  const _MissingSchoolNote();

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.add_business_outlined, size: 20, color: p.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Is your school missing?', style: p.bodyBold),
                const SizedBox(height: 2),
                Text(
                  'Open an Education centre from your Profile and it will '
                  'show up here.',
                  style: p.meta,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}