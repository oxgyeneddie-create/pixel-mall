// lib/services/search_service.dart
//
// One search across shops, places and talent. No new tables: plain filtered
// selects, small limits, only the columns a result row shows.

import 'package:supabase_flutter/supabase_flutter.dart';

import 'talent_service.dart';

/// null scope = search everything.
enum SearchScope {
  stores('Stores'),
  hotels('Hotels & restaurants'),
  rentals('Rentals & apartments'),
  talent('Jobs & people'),
  transport('Delivery & transport');

  const SearchScope(this.label);
  final String label;
}

/// Until sellers can pick an audience, match whole words in product titles.
enum Audience {
  all('All'),
  men('Men', pattern: r'\y(men|mens|gents?)\y'),
  women('Women', pattern: r'\y(women|womens|ladies|lady)\y'),
  kids('Kids', pattern: r'\y(kids?|children|boys?|girls?|baby)\y'),
  home('Home', slug: 'home-living'),
  sports('Sports', slug: 'sports');

  const Audience(this.label, {this.pattern, this.slug});
  final String label;
  final String? pattern;

  /// Tabs that are simply a product category.
  final String? slug;
}

typedef SearchResults = ({
  List<Json> products,
  List<Json> stores,
  List<Json> jobs,
  List<Json> services,
  List<Json> people,
});

class SearchService {
  SearchService._();
  static final SearchService instance = SearchService._();

  static const int _limit = 12;

  SupabaseClient get _db => Supabase.instance.client;

  /// Strips characters that would break a PostgREST filter string.
  static String clean(String raw) =>
      raw.replaceAll(RegExp(r'[,()%*\\"_:]'), ' ').trim();

  Future<SearchResults> search({
    required String query,
    SearchScope? scope,
    Audience audience = Audience.all,
    String? categoryId,
  }) async {
    final term = clean(query);
    // An audience or a category only makes sense for products. A chip shows
    // exactly its own kind: no products under Stores, no rooms under Jobs.
    final productsOnly = audience != Audience.all || categoryId != null;
    final wantProducts = productsOnly || scope == null;
    final wantStores = !productsOnly && scope != SearchScope.talent;
    final wantTalent =
        !productsOnly && (scope == SearchScope.talent || scope == null);

    final productsF = wantProducts
        ? _products(term, audience, categoryId)
        : Future.value(<Json>[]);
    final storesF =
        wantStores ? _stores(term, scope) : Future.value(<Json>[]);
    final talentF = wantTalent
        ? searchTalent(term)
        : Future.value((jobs: <Json>[], services: <Json>[], people: <Json>[]));

    final found = await Future.wait<Object>([productsF, storesF, talentF]);
    final talent = found[2] as ({
      List<Json> jobs,
      List<Json> services,
      List<Json> people
    });
    return (
      products: found[0] as List<Json>,
      stores: found[1] as List<Json>,
      jobs: talent.jobs,
      services: scope == null ? talent.services : <Json>[],
      people: talent.people,
    );
  }

  Future<List<Json>> _products(
      String term, Audience audience, String? categoryId) async {
    var q = _db
        .from('products')
        .select('id, title, price, images, '
            'store:stores!store_id!inner(name, is_active)')
        .eq('is_active', true)
        .eq('store.is_active', true);
    if (categoryId != null) q = q.eq('category_id', categoryId);
    final pattern = audience.pattern;
    if (pattern != null) q = q.filter('title', 'imatch', pattern);
    if (term.isNotEmpty) {
      q = q.or('title.ilike.%$term%,description.ilike.%$term%');
    }
    return List<Json>.from(
        await q.order('created_at', ascending: false).limit(_limit));
  }

  Future<List<Json>> _stores(String term, SearchScope? scope) async {
    switch (scope) {
      case null:
        return _storeQuery(term);
      case SearchScope.stores:
        return _storeQuery(term, storeType: 'product');
      case SearchScope.hotels:
        // Restaurants are a category, hotels are a stay type: two reads.
        final found = await Future.wait([
          _storeQuery(term, category: 'food%'),
          _storeQuery(term, stayTypes: ['hotel', 'lodge', 'motel', 'camp']),
        ]);
        return {
          for (final row in found.expand((rows) => rows)) row['id']: row,
        }.values.toList();
      case SearchScope.rentals:
        return _storeQuery(term, stayTypes: ['rental']);
      case SearchScope.transport:
        return _storeQuery(term, category: 'transport%');
      case SearchScope.talent:
        return [];
    }
  }

  Future<List<Json>> _storeQuery(
    String term, {
    String? storeType,
    String? category,
    List<String>? stayTypes,
  }) async {
    var q = _db
        .from('stores')
        .select('id, name, logo_url, location'
            '${category != null ? ', categories!category_id!inner(name)' : ''}')
        .eq('is_active', true);
    if (storeType != null) q = q.eq('store_type', storeType);
    if (category != null) {
      q = q.eq('store_type', 'service').ilike('categories.name', category);
    }
    if (stayTypes != null) {
      q = q.inFilter('service_details->stay->>type', stayTypes);
    }
    if (term.isNotEmpty) {
      q = q.or('name.ilike.%$term%,location.ilike.%$term%');
    }
    return List<Json>.from(
        await q.order('rating', ascending: false).limit(_limit));
  }
}
