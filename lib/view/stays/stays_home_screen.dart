// lib/view/stays/stays_home_screen.dart
//
// Home of Stays: opened from the "Real Estate & Accommodation" card on the
// Market tab.
//
//   - search card (name or place; applied with the Search button)
//   - type chips (All, Hotels, Lodges, Rentals, Beaches)
//   - one list of stays, best rated first; tap opens the stay's page
//   - the person icon opens My bookings
//
// The list is one query; searching and filtering happen on that list, so
// typing never costs a request. Popular destinations arrive with Places.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/stay_models.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import '../store_public_page.dart';
import 'my_stay_bookings_screen.dart';
import 'stay_widgets.dart';

class StaysHomeScreen extends ConsumerStatefulWidget {
  const StaysHomeScreen({super.key});

  @override
  ConsumerState<StaysHomeScreen> createState() => _StaysHomeScreenState();
}

class _StaysHomeScreenState extends ConsumerState<StaysHomeScreen> {
  final _search = TextEditingController();
  String _query = '';
  StayType? _type;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _applySearch() {
    FocusScope.of(context).unfocus();
    setState(() => _query = _search.text.trim().toLowerCase());
  }

  List<StayListing> _visible(List<StayListing> all) => [
        for (final l in all)
          if ((_type == null || l.details.type == _type) &&
              (_query.isEmpty ||
                  l.name.toLowerCase().contains(_query) ||
                  l.location.toLowerCase().contains(_query)))
            l,
      ];

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final listings = ref.watch(stayListingsProvider);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: p.accent,
          onRefresh: () => ref.refresh(stayListingsProvider.future),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _header(p)),
              SliverToBoxAdapter(child: _searchCard(p)),
              SliverToBoxAdapter(child: _chips(p)),
              ...listings.when<List<Widget>>(
                loading: () => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: CircularProgressIndicator(color: p.accent),
                    ),
                  ),
                ],
                error: (e, _) => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _message(
                      p,
                      e is StayException ? e.message : 'Could not load stays.',
                      action: 'Retry',
                      onAction: () => ref.invalidate(stayListingsProvider),
                    ),
                  ),
                ],
                data: (all) {
                  final shown = _visible(all);
                  if (shown.isEmpty) {
                    return [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _message(
                          p,
                          all.isEmpty
                              ? 'No stays yet. Check back soon.'
                              : 'No stays match your search.',
                        ),
                      ),
                    ];
                  }
                  return [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          _type == null ? 'Stays' : _type!.label,
                          style: p.h2,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                      sliver: SliverList.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _StayCard(listing: shown[i]),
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

  Widget _header(StayPalette p) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back, color: p.text),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Pixel Mall ', style: p.h2),
                    TextSpan(
                      text: 'Stays',
                      style: p.h2.copyWith(color: p.accent),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'My bookings',
              icon: Icon(Icons.person_outline, color: p.text),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MyStayBookingsScreen(),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _searchCard(StayPalette p) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: StayCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _applySearch(),
                style: p.body,
                decoration: InputDecoration(
                  hintText: 'Search hotels, lodges, places...',
                  hintStyle: p.body.copyWith(color: p.muted),
                  prefixIcon: Icon(Icons.search, color: p.muted),
                  filled: true,
                  fillColor: p.chip,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              StayButton(label: 'Search', onPressed: _applySearch),
            ],
          ),
        ),
      );

  Widget _chips(StayPalette p) {
    final options = <(String, StayType?)>[
      ('All', null),
      for (final t in StayType.values) (t.chipLabel, t),
    ];
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (label, type) = options[i];
          final on = _type == type;
          return ChoiceChip(
            label: Text(label),
            selected: on,
            showCheckmark: false,
            onSelected: (_) => setState(() => _type = type),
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

  Widget _message(
    StayPalette p,
    String text, {
    String? action,
    VoidCallback? onAction,
  }) =>
      Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, style: p.meta.copyWith(fontSize: 15), textAlign: TextAlign.center),
            if (action != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onAction,
                child: Text(action, style: TextStyle(color: p.accent)),
              ),
            ],
          ],
        ),
      );
}

class _StayCard extends StatelessWidget {
  const _StayCard({required this.listing});

  final StayListing listing;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final rated = listing.rating > 0;
    return StayCard(
      padding: const EdgeInsets.all(10),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StorePublicPage(storeId: listing.storeId),
        ),
      ),
      child: Row(
        children: [
          StayPhoto(url: listing.coverUrl, width: 112, height: 100),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.star_rounded, size: 18, color: p.accent),
                    const SizedBox(width: 4),
                    Text(
                      rated ? listing.rating.toStringAsFixed(1) : 'New',
                      style: p.bodyBold.copyWith(fontSize: 14),
                    ),
                    if (listing.details.type != null) ...[
                      Text('  ·  ', style: p.meta),
                      Flexible(
                        child: Text(
                          listing.details.type!.label,
                          style: p.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  listing.name,
                  style: p.bodyBold.copyWith(fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (listing.location.isNotEmpty)
                  Text(
                    listing.location,
                    style: p.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatUgx(listing.fromPrice ?? 0),
                        style: p.bodyBold,
                      ),
                      TextSpan(text: ' / night', style: p.meta),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
