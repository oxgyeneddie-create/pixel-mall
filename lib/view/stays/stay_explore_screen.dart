// lib/view/stays/stay_explore_screen.dart
//
// Explore all: every stay in one list, filtered by search, a Discovery chip
// and optionally one destination (opened from Popular destinations).
//
// One query loads the list (stayListingsProvider); search, chips and the
// destination filter all work on that list on the phone, so typing never
// costs a request. Pull down to refresh.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/stay_models.dart';
import '../../services/stay_service.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/list_your_service.dart';
import '../store_public_page.dart';
import 'stay_listing_card.dart';

class StayExploreScreen extends ConsumerStatefulWidget {
  const StayExploreScreen({
    super.key,
    this.group,
    this.town,
    this.initialQuery = '',
  });

  /// Preselected Discovery chip, or null for All.
  final StayGroup? group;

  /// Preselected destination, e.g. "Jinja", or null for every town.
  final String? town;

  final String initialQuery;

  @override
  ConsumerState<StayExploreScreen> createState() => _StayExploreScreenState();
}

class _StayExploreScreenState extends ConsumerState<StayExploreScreen> {
  late final _search = TextEditingController(text: widget.initialQuery);
  late StayGroup? _group = widget.group;
  late String? _town = widget.town;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _title => _town ?? _group?.label ?? 'Explore all';

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final listings = ref.watch(stayListingsProvider);
    final cityNames = ref.watch(stayCityNamesProvider).valueOrNull ??
        const <String, String>{};

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: Icon(Icons.arrow_back, color: p.text),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(child: Text(_title, style: p.h2)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                style: p.body,
                decoration: InputDecoration(
                  hintText: 'Find your stay',
                  hintStyle: p.body.copyWith(color: p.muted),
                  prefixIcon: Icon(Icons.search, color: p.muted),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: Icon(Icons.close, color: p.muted),
                          onPressed: () => setState(_search.clear),
                        ),
                  filled: true,
                  fillColor: p.chip,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            _chips(p),
            Expanded(
              child: RefreshIndicator(
                color: p.accent,
                onRefresh: () => ref.refresh(stayListingsProvider.future),
                child: listings.when(
                  loading: () => Center(
                    child: CircularProgressIndicator(color: p.accent),
                  ),
                  error: (e, _) => _scrollableMessage(
                    p,
                    e is StayException ? e.message : 'Could not load stays.',
                    action: 'Retry',
                    onAction: () => ref.invalidate(stayListingsProvider),
                  ),
                  data: (all) {
                    List<StayListing> pick(StayGroup? group) => [
                          for (final l in all)
                            if (StayFilter.matches(
                              l,
                              group: group,
                              town: _town,
                              query: _search.text,
                              cityNames: cityNames,
                            ))
                              l,
                        ];
                    final shown = pick(_group);
                    // Tour places offers hotels underneath, to sleep nearby.
                    final hotels = _group == StayGroup.tours
                        ? pick(StayGroup.hotels)
                        : const <StayListing>[];

                    Widget card(StayListing l) => Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                          child: StayListingCard(
                            listing: l,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    StorePublicPage(storeId: l.storeId),
                              ),
                            ),
                          ),
                        );

                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(top: 8),
                      children: [
                        if (shown.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(32, 40, 32, 16),
                            child: Text(
                              _search.text.trim().isNotEmpty
                                  ? 'No stays match your search.'
                                  : _group != null
                                      ? 'Nothing listed under ${_group!.label} yet.'
                                      : 'No stays here yet.',
                              style: p.meta.copyWith(fontSize: 15),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        for (final l in shown) card(l),
                        if (hotels.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                            child: Text(
                              'Hotels to stay at',
                              style: p.h2.copyWith(fontSize: 20),
                            ),
                          ),
                          for (final l in hotels) card(l),
                        ],
                        ListYourService(
                          categoryName: 'real estate',
                          stayType: _typeFor(_group),
                          title: 'Own a property?',
                          message: 'Register it so guests can find it here.',
                          button: _group == null
                              ? 'Register your property'
                              : 'Register under ${_group!.label}',
                          onCreated: () => ref.invalidate(stayListingsProvider),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The sign-up type that matches a chip; All leaves the choice open.
  static StayType? _typeFor(StayGroup? group) => switch (group) {
        null => null,
        StayGroup.hotels => StayType.hotel,
        StayGroup.beaches => StayType.beach,
        StayGroup.spas => StayType.spa,
        StayGroup.rentals => StayType.rental,
        StayGroup.clubs => StayType.club,
        StayGroup.tours => StayType.tour,
      };

  Widget _chips(StayPalette p) {
    final options = <(String, StayGroup?)>[
      ('All', null),
      for (final g in StayGroup.values) (g.label, g),
    ];
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        itemCount: options.length + (_town == null ? 0 : 1),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          if (_town != null && i == 0) {
            return InputChip(
              label: Text(_town!),
              onDeleted: () => setState(() => _town = null),
              deleteIconColor: p.onAccent,
              labelStyle: p.bodyBold.copyWith(fontSize: 14, color: p.onAccent),
              backgroundColor: p.accent,
              side: BorderSide.none,
              shape: const StadiumBorder(),
            );
          }
          final (label, group) = options[_town == null ? i : i - 1];
          final on = _group == group;
          return ChoiceChip(
            label: Text(label),
            selected: on,
            showCheckmark: false,
            onSelected: (_) => setState(() => _group = group),
            labelStyle: p.bodyBold.copyWith(
              fontSize: 14,
              color: on ? p.onAccent : p.text,
            ),
            backgroundColor: p.chip,
            selectedColor: p.accent,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            materialTapTargetSize: MaterialTapTargetSize.padded,
          );
        },
      ),
    );
  }

  /// A message that can still be pulled to refresh.
  Widget _scrollableMessage(
    StayPalette p,
    String text, {
    String? action,
    VoidCallback? onAction,
  }) =>
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 32),
        children: [
          const SizedBox(height: 40),
          Text(
            text,
            style: p.meta.copyWith(fontSize: 15),
            textAlign: TextAlign.center,
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(action, style: TextStyle(color: p.accent)),
            ),
        ],
      );
}
