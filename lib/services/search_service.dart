// lib/services/search_service.dart
//
// One search across shops, places and talent. No new tables: plain filtered
// selects, small limits, only the columns a result row shows.

import 'package:supabase_flutter/supabase_flutter.dart';

import 'talent_service.dart';

/// null scope = search everything.
enum SearchScope {
  shops('Stores & grocery'),
  stays('Hotels & restaurants'),
  venues('Clubs & bars'),
  talent('Jobs & people');

  const SearchScope(this.label);
  final String label;
}

/// Until sellers can pick an audience, match whole words in product titles.
enum Audience {
  all('All', null),
  men('Men', r'\y(men|mens|gents?)\y'),
  women('Women', r'\y(women|womens|ladies|lady)\y'),
  kids('Kids', r'\y(kids?|children|boys?|girls?|baby)\y'),
  homes('Homes', null); // uses the Home & Living category instead

  const Audience(this.label, this.pattern);
  final String label;
  final String? pattern;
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
    // An audience or a category only makes sense for products.
    final productsOnly = audience != Audience.all || categoryId != null;

    final wantProducts =
        productsOnly || scope == null || scope == SearchScope.shops;
    final wantStores = !productsOnly;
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
      services: talent.services,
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
    final byCategory = scope == SearchScope.stays;
    var q = _db
        .from('stores')
        .select('id, name, logo_url, location, store_type'
            '${byCategory ? ', categories!category_id!inner(name)' : ''}')
        .eq('is_active', true);
    switch (scope) {
      case SearchScope.shops:
        q = q.eq('store_type', 'product');
      case SearchScope.stays:
        q = q.eq('store_type', 'service').or(
            'name.ilike.real estate%,name.ilike.food%',
            referencedTable: 'categories');
      case SearchScope.venues:
        q = q.eq('service_details->stay->>type', 'club');
      case SearchScope.talent:
        q = q.eq('store_type', 'service');
      case null:
        break;
    }
    if (term.isNotEmpty) {
      q = q.or('name.ilike.%$term%,location.ilike.%$term%');
    }
    return List<Json>.from(
        await q.order('rating', ascending: false).limit(_limit));
  }
}
