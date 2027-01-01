// lib/view/search_view.dart
//
// The Search tab: scope pills, one field, recent searches, audience tabs and
// the "Shoppers pride" category panel. Results are flat rows on the oat.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/search_service.dart';
import '../utils/currency_format.dart';
import '../utils/pm_theme.dart';
import '../utils/service_type.dart';
import '../utils/stay_assets.dart';
import 'market_view.dart' show productCategoriesProvider;
import 'product_detail_screen.dart';
import 'store_public_page.dart';
import 'talent/talent_navigation.dart';

/// Sketch order. Categories not listed here follow in database order.
const _pride = <String, IconData>{
  'electronics': Icons.devices_outlined,
  'fashion': Icons.checkroom_outlined,
  'beauty': Icons.face_retouching_natural,
  'health': Icons.health_and_safety_outlined,
  'stationery': Icons.edit_outlined,
  'baby-care': Icons.child_friendly_outlined,
  'home-living': Icons.chair_outlined,
  'fragrance': Icons.local_florist_outlined,
  'food-drinks': Icons.lunch_dining_outlined,
  'sports': Icons.sports_soccer_outlined,
  'phones': Icons.phone_android_outlined,
  'agriculture': Icons.grass_outlined,
  'auto-parts': Icons.directions_car_outlined,
};

const _recentKey = 'search_recent';

typedef _Row = ({String title, String sub, String? image, VoidCallback open});

class SearchView extends ConsumerStatefulWidget {
  const SearchView({super.key, this.openedFrom = 0});

  /// Bottom-bar index Search was opened from (3 = Talent).
  final int openedFrom;

  @override
  ConsumerState<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends ConsumerState<SearchView> {
  final _field = TextEditingController();
  Timer? _debounce;
  SearchScope? _scope;
  Audience _audience = Audience.all;
  ({String id, String name})? _category;
  List<String> _recent = const [];
  Future<SearchResults>? _results;
  bool _allCategories = false;

  bool get _browsing =>
      SearchService.clean(_field.text).length < 2 &&
      _scope == null &&
      _audience == Audience.all &&
      _category == null;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void didUpdateWidget(SearchView old) {
    super.didUpdateWidget(old);
    if (old.openedFrom != widget.openedFrom && _field.text.isEmpty) {
      _scope = widget.openedFrom == 3 ? SearchScope.talent : null;
      _category = null;
      _audience = Audience.all;
      _run();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() => _recent = prefs.getStringList(_recentKey) ?? const []);
    } catch (e, st) {
      debugPrint('SearchView: loading recents failed: $e\n$st');
    }
  }

  Future<void> _saveRecent(List<String> next) async {
    setState(() => _recent = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, next);
    } catch (e, st) {
      debugPrint('SearchView: saving recents failed: $e\n$st');
    }
  }

  void _remember() {
    final q = _field.text.trim();
    if (q.length < 2) return;
    _saveRecent([
      q,
      ..._recent.where((r) => r.toLowerCase() != q.toLowerCase()),
    ].take(6).toList());
  }

  void _run() {
    _debounce?.cancel();
    if (!mounted) return;
    setState(() {
      if (_browsing) {
        _results = null;
        return;
      }
      // Home and Sports are categories wearing a tab.
      String? categoryId = _category?.id;
      if (_audience.slug != null) {
        for (final c
            in ref.read(productCategoriesProvider).valueOrNull ?? const []) {
          if (c['slug'] == _audience.slug) categoryId = c['id'] as String;
        }
      }
      _results = SearchService.instance.search(
        query: _field.text,
        scope: _scope,
        audience: _audience,
        categoryId: categoryId,
      )..then((_) {}, onError: (Object e, StackTrace st) {
          debugPrint('SearchView: search failed: $e\n$st');
        });
    });
  }

  void _typed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _run);
    setState(() {}); // shows or hides the clear button
  }

  void _reset() {
    _remember();
    _field.clear();
    _scope = null;
    _audience = Audience.all;
    _category = null;
    _run();
  }

  void _push(Widget page) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    // Keeps the categories loaded for the Home and Sports tabs and panel.
    final categories = ref.watch(productCategoriesProvider);
    return Scaffold(
      backgroundColor: PMColors.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(
              top: 12, bottom: MediaQuery.paddingOf(context).bottom + 12),
          children: [
            _pills(),
            const SizedBox(height: 14),
            _searchField(),
            if (_field.text.isEmpty && _category == null) ..._recentBlock(),
            _audienceTabs(),
            if (_category != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text(_category!.name),
                    onDeleted: () {
                      _category = null;
                      _run();
                    },
                  ),
                ),
              ),
            if (_browsing) _panel(categories) else _resultList(),
          ],
        ),
      ),
    );
  }

  Widget _pills() => SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (final s in SearchScope.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s.label),
                  selected: _scope == s,
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  side: BorderSide.none,
                  backgroundColor: PMColors.divider,
                  selectedColor: PMColors.primary,
                  labelStyle: ServiceType.categoryName.copyWith(
                    fontSize: 13,
                    color: _scope == s ? Colors.white : PMColors.textPrimary,
                  ),
                  // Tapping the active pill goes back to everything.
                  onSelected: (on) {
                    _remember();
                    _scope = on ? s : null;
                    _category = null;
                    _audience = Audience.all;
                    _run();
                  },
                ),
              ),
          ],
        ),
      );

  Widget _searchField() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: _field,
          onChanged: _typed,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) {
            _remember();
            _run();
          },
          decoration: InputDecoration(
            hintText: 'Search for anything',
            filled: true,
            fillColor: PMColors.cardLight,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _browsing && _field.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close),
                    onPressed: _reset,
                  ),
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(26),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      );

  List<Widget> _recentBlock() => [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
          child: Row(children: [
            const Expanded(
              child: Text('Recent searches', style: ServiceType.categoryName),
            ),
            TextButton(
              onPressed:
                  _recent.isEmpty ? null : () => _saveRecent(const []),
              child: const Text('Clear'),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, children: [
            if (_recent.isEmpty)
              const Text('Your searches will show here.',
                  style: ServiceType.meta),
            for (final r in _recent)
              ActionChip(
                label: Text(r),
                backgroundColor: PMColors.background,
                side: const BorderSide(color: PMColors.divider),
                shape: const StadiumBorder(),
                onPressed: () {
                  _field.text = r;
                  _run();
                },
              ),
          ]),
        ),
      ];

  Widget _audienceTabs() => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final a in Audience.values)
              InkWell(
                onTap: () {
                  _audience = a;
                  _scope = null; // these tabs filter products only
                  _run();
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Column(children: [
                    Text(
                      a.label,
                      style: ServiceType.categoryName.copyWith(
                        color: _audience == a
                            ? PMColors.textPrimary
                            : PMColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 2,
                      width: 20,
                      color: _audience == a
                          ? PMColors.primary
                          : Colors.transparent,
                    ),
                  ]),
                ),
              ),
          ],
        ),
      );

  Widget _panel(AsyncValue<List<Map<String, dynamic>>> categories) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      decoration: const BoxDecoration(
        color: PMColors.divider,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(children: [
        const Text('Shoppers pride', style: ServiceType.screenHeading),
        const SizedBox(height: 14),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Categories', style: ServiceType.centreName),
        ),
        const SizedBox(height: 12),
        categories.when(
          loading: () => const CircularProgressIndicator(strokeWidth: 2),
          error: (_, __) => TextButton(
            onPressed: () => ref.invalidate(productCategoriesProvider),
            child: const Text("Couldn't load categories. Retry"),
          ),
          data: (list) {
            final order = _pride.keys.toList();
            int rank(Map<String, dynamic> c) {
              final i = order.indexOf(c['slug'] as String);
              return i < 0 ? order.length : i;
            }

            final sorted = [...list]..sort((a, b) => rank(a) - rank(b));
            final more = !_allCategories && sorted.length > 12;
            return GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
              childAspectRatio: 0.64,
              children: [
                for (final c in more ? sorted.take(11) : sorted) _tile(c),
                if (more)
                  _card(
                    'More',
                    const Icon(Icons.more_horiz,
                        color: PMColors.primary, size: 36),
                    () => setState(() => _allCategories = true),
                  ),
              ],
            );
          },
        ),
      ]),
    );
  }

  Widget _tile(Map<String, dynamic> c) {
    final slug = c['slug'] as String;
    final name = c['name'] as String;
    final icon = Icon(_pride[slug] ?? Icons.category_outlined,
        color: PMColors.primary, size: 36);
    return _card(
      name,
      // Upload cat-<slug>.webp to the stay-assets bucket; icon until then.
      CachedNetworkImage(
        imageUrl: StayAssets.url('cat-$slug.webp'),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        memCacheWidth: 400,
        placeholder: (_, __) => icon,
        errorWidget: (_, __, ___) => icon,
      ),
      () {
        _category = (id: c['id'] as String, name: name);
        _run();
      },
    );
  }

  Widget _card(String name, Widget art, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ColoredBox(
                color: PMColors.cardLight,
                child: SizedBox.expand(child: Center(child: art)),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: Text(name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: ServiceType.meta
                    .copyWith(fontSize: 13, color: PMColors.textPrimary)),
          ),
        ]),
      );

  Widget _resultList() => FutureBuilder<SearchResults>(
        future: _results,
        builder: (context, snap) {
          Widget note(Widget child) => Padding(
              padding: const EdgeInsets.all(32), child: Center(child: child));

          if (snap.connectionState != ConnectionState.done) {
            return note(const CircularProgressIndicator(strokeWidth: 2));
          }
          if (snap.hasError) {
            return note(TextButton(
                onPressed: _run,
                child: const Text("Search didn't work. Retry")));
          }
          final r = snap.data;
          if (r == null) return const SizedBox.shrink();

          String text(Object? v) => v?.toString() ?? '';
          final sections = <String, List<_Row>>{
            'Products': [
              for (final p in r.products)
                (
                  title: text(p['title']),
                  sub: '${formatUgx(p['price'] as num)} · '
                      '${text((p['store'] as Map?)?['name'])}',
                  image: (p['images'] as List?)?.firstOrNull as String?,
                  open: () => _push(
                      ProductDetailScreen(productId: p['id'] as String)),
                ),
            ],
            'Stores and places': [
              for (final s in r.stores)
                (
                  title: text(s['name']),
                  sub: text(s['location']),
                  image: s['logo_url'] as String?,
                  open: () =>
                      _push(StorePublicPage(storeId: s['id'] as String)),
                ),
            ],
            'Jobs': [
              for (final j in r.jobs)
                (
                  title: text(j['title']),
                  sub: text(j['location']),
                  image: (j['poster'] as Map?)?['avatar_url'] as String?,
                  open: () => openJobDetail(context, j),
                ),
            ],
            'Services': [
              for (final s in r.services)
                (
                  title: text(s['title']),
                  sub: text(s['location']),
                  image: (s['images'] as List?)?.firstOrNull as String?,
                  open: () => openServiceDetail(context, s),
                ),
            ],
            'People': [
              for (final p in r.people)
                (
                  title: text(p['full_name']),
                  sub: text(p['profession']),
                  image: (p['person'] as Map?)?['avatar_url'] as String?,
                  open: () => openPersonDetail(context, p),
                ),
            ],
          }..removeWhere((_, rows) => rows.isEmpty);

          if (sections.isEmpty) {
            return note(const Text(
                'Nothing matches yet. Try a shorter word.',
                style: ServiceType.body));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final section in sections.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(section.key, style: ServiceType.centreName),
                ),
                for (final row in section.value) _resultRow(row),
              ],
            ],
          );
        },
      );

  Widget _resultRow(_Row row) {
    const blank = ColoredBox(
        color: PMColors.divider,
        child: Icon(Icons.image_outlined, color: PMColors.textSecondary));
    final image = row.image;
    return Column(children: [
      ListTile(
        onTap: () {
          _remember();
          row.open();
        },
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox.square(
            dimension: 48,
            child: image == null || image.isEmpty
                ? blank
                : CachedNetworkImage(
                    imageUrl: image,
                    fit: BoxFit.cover,
                    memCacheWidth: 160,
                    errorWidget: (_, __, ___) => blank,
                  ),
          ),
        ),
        title: Text(row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ServiceType.categoryName),
        subtitle: Text(row.sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ServiceType.meta),
      ),
      const Divider(height: 1, indent: 80, color: PMColors.divider),
    ]);
  }
}