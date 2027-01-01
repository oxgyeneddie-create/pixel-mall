import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'location_service.dart';

// ─────────────────────────────────────────
//  TALENT SERVICE
//  Data access for the Talent tab: careers row,
//  talent categories, and the mixed jobs/services feed.
//
//  Services come from two places and appear together:
//    - service centres: `stores` rows with store_type = 'service',
//      the same source as the Market tab's "Pick your service" row
//    - posted services: rows in `services`, offered by a person
// ─────────────────────────────────────────

typedef Json = Map<String, dynamic>;

enum TalentKind { all, jobs, services }

/// Jobs shown in the Careers list on the Talent tab; "See more" opens the
/// full list.
const int kCareersRowLimit = 6;

/// Rows fetched per source (jobs, services) for the list screen.
const int kFeedLimit = 20;

/// People shown under "People open to work" on the Talent tab.
const int kPeopleRowLimit = 6;

SupabaseClient get _db => Supabase.instance.client;

const String _jobColumns = '''
  id, title, location, is_remote, job_type,
  budget_min, budget_max, currency, status,
  application_count, created_at, category_id,
  poster:users!poster_id ( id, display_name, username, avatar_url ),
  category:categories!category_id ( id, name )
''';

/// Everything the job detail screen shows. The list queries leave out
/// description and requirements to keep rows small.
const String _jobDetailColumns = 'description, requirements, $_jobColumns';

/// Columns the posted-service card and detail screen need.
const String _serviceColumns = '''
  id, title, description, price, price_type, currency,
  location, is_remote, images, rating, review_count,
  created_at, category_id,
  provider:users!provider_id ( id, display_name, username, avatar_url ),
  category:categories!category_id ( id, name )
''';

/// Columns a service centre card needs, plus created_at for the
/// newest-first merge with jobs.
const String _serviceCentreColumns = 'id, name, store_slug, logo_url, '
    'cover_url, rating, review_count, location, starting_price, '
    'category_id, created_at, lat, lng, service_details, '
    'menu_items(section, is_available)';

/// What a person row and the person detail screen show. The CV file
/// (users.cv_url) is deliberately not read here.
const String _personColumns = '''
  user_id, full_name, profession, skills, summary, location,
  experience_years, open_to_work, category_id, created_at, updated_at,
  person:users!user_id ( id, display_name, username, avatar_url ),
  category:categories!category_id ( id, name )
''';

Future<List<Json>> _fetchPeople({required int limit}) async {
  try {
    final rows = await _db
        .from('talent_profiles')
        .select(_personColumns)
        .eq('open_to_work', true)
        .order('updated_at', ascending: false)
        .limit(limit);
    return List<Json>.from(rows);
  } catch (e, st) {
    debugPrint('talent_service: fetching people failed: $e\n$st');
    rethrow;
  }
}

Future<List<Json>> _fetchJobs({String? categoryId, required int limit}) async {
  try {
    var query = _db.from('jobs').select(_jobColumns).eq('status', 'open');
    if (categoryId != null) {
      query = query.eq('category_id', categoryId);
    }
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return List<Json>.from(rows);
  } catch (e, st) {
    debugPrint('talent_service: fetching jobs failed: $e\n$st');
    rethrow;
  }
}

Future<List<Json>> _fetchPostedServices({
  String? categoryId,
  required int limit,
}) async {
  try {
    var query =
        _db.from('services').select(_serviceColumns).eq('is_active', true);
    if (categoryId != null) {
      query = query.eq('category_id', categoryId);
    }
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return List<Json>.from(rows);
  } catch (e, st) {
    debugPrint('talent_service: fetching posted services failed: $e\n$st');
    rethrow;
  }
}

Future<List<Json>> _fetchServiceCentres({
  String? categoryId,
  required int limit,
}) async {
  try {
    var query = _db
        .from('stores')
        .select(_serviceCentreColumns)
        .eq('store_type', 'service')
        .eq('is_active', true);
    if (categoryId != null) {
      query = query.eq('category_id', categoryId);
    }
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return List<Json>.from(rows);
  } catch (e, st) {
    debugPrint('talent_service: fetching service centres failed: $e\n$st');
    rethrow;
  }
}

// ─────────────────────────────────────────
//  FEED MODELS
// ─────────────────────────────────────────

enum TalentItemType { job, post, centre }

/// One row in the mixed feed: a job, a posted service or a service centre.
class TalentItem {
  const TalentItem.job(this.data) : type = TalentItemType.job;
  const TalentItem.post(this.data) : type = TalentItemType.post;
  const TalentItem.centre(this.data) : type = TalentItemType.centre;

  final TalentItemType type;
  final Json data;

  bool get isJob => type == TalentItemType.job;

  DateTime get createdAt =>
      DateTime.tryParse(data['created_at']?.toString() ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

/// Provider key for the list screen. Needs value equality so the
/// family reuses the same provider for identical filters.
@immutable
class TalentFeedQuery {
  const TalentFeedQuery({this.kind = TalentKind.all, this.categoryId});

  final TalentKind kind;
  final String? categoryId;

  @override
  bool operator ==(Object other) =>
      other is TalentFeedQuery &&
      other.kind == kind &&
      other.categoryId == categoryId;

  @override
  int get hashCode => Object.hash(kind, categoryId);
}

// ─────────────────────────────────────────
//  PROVIDERS
// ─────────────────────────────────────────

/// Talent categories only (categories.type = 'talent'), in admin order.
/// Product categories live in the same table and must never appear here.
final talentCategoriesProvider = FutureProvider<List<Json>>((ref) async {
  try {
    final rows = await _db
        .from('categories')
        .select('id, name, slug, sort_order')
        .eq('type', 'talent')
        .order('sort_order', ascending: true);
    return List<Json>.from(rows);
  } catch (e, st) {
    debugPrint('talent_service: fetching categories failed: $e\n$st');
    rethrow;
  }
});

/// Newest open jobs for the Careers row.
final careersProvider = FutureProvider<List<Json>>(
  (ref) => _fetchJobs(limit: kCareersRowLimit),
);

/// People who switched on "open to work", most recently updated first.
final openToWorkProvider = FutureProvider<List<Json>>(
  (ref) => _fetchPeople(limit: kPeopleRowLimit),
);

/// The full list behind "See more" on the people section.
final openToWorkFeedProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) => _fetchPeople(limit: kFeedLimit),
);

/// Jobs, posted services and service centres merged newest-first.
/// The queries run in parallel.
final talentFeedProvider = FutureProvider.autoDispose
    .family<List<TalentItem>, TalentFeedQuery>((ref, query) async {
  final Future<List<Json>> jobsFuture = query.kind == TalentKind.services
      ? Future.value(<Json>[])
      : _fetchJobs(categoryId: query.categoryId, limit: kFeedLimit);
  final bool wantServices = query.kind != TalentKind.jobs;
  final Future<List<Json>> postsFuture = wantServices
      ? _fetchPostedServices(categoryId: query.categoryId, limit: kFeedLimit)
      : Future.value(<Json>[]);
  final Future<List<Json>> centresFuture = wantServices
      ? _fetchServiceCentres(categoryId: query.categoryId, limit: kFeedLimit)
      : Future.value(<Json>[]);

  final results = await Future.wait([jobsFuture, postsFuture, centresFuture]);

  final items = <TalentItem>[
    ...results[0].map(TalentItem.job),
    ...results[1].map(TalentItem.post),
    ...results[2].map(TalentItem.centre),
  ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  return items;
});

/// One job with its full text, for the detail screen.
final jobDetailProvider =
    FutureProvider.autoDispose.family<Json?, String>((ref, jobId) async {
  try {
    return await _db
        .from('jobs')
        .select(_jobDetailColumns)
        .eq('id', jobId)
        .maybeSingle();
  } catch (e, st) {
    debugPrint('talent_service: fetching job $jobId failed: $e\n$st');
    rethrow;
  }
});

// ─────────────────────────────────────────
//  NEARBY: JOBS IN YOUR REGION, WORKSHOPS NEAR YOU
//  Both rows use the person's position and the same radius.
//
//  Location is never asked for here: the Talent tab is built at app start,
//  so a prompt from a provider would fire before the person opens the tab.
//  If permission isn't already granted the providers report needsLocation
//  and the tab offers a button instead.
// ─────────────────────────────────────────

/// How far "your region" reaches.
const double kRegionRadiusKm = 25;

/// Cards in the "Jobs in your region" row.
const int kRegionJobsLimit = 10;

/// Cards in the "Workshops near you" row.
const int kNearbyWorkshopsLimit = 10;

/// The Workshops category. Its row in `categories` was the Engineering
/// category, renamed; the slug stayed.
const String kWorkshopsSlug = 'engineering';

enum NearbyStatus { ready, needsLocation }

/// The current position if location is already allowed and switched on,
/// otherwise null. Never shows a permission prompt.
Future<Position?> _grantedPosition() async {
  final permission = await Geolocator.checkPermission();
  final granted = permission == LocationPermission.always ||
      permission == LocationPermission.whileInUse;
  if (!granted || !await Geolocator.isLocationServiceEnabled()) return null;
  final fix = await LocationService.instance.getCurrentSnapshot();
  return fix.isSuccess ? fix.position : null;
}

@immutable
class RegionJobs {
  const RegionJobs.ready(this.jobs, this.distanceKm)
      : status = NearbyStatus.ready;
  const RegionJobs.needsLocation()
      : status = NearbyStatus.needsLocation,
        jobs = const <Json>[],
        distanceKm = const <String, double>{};

  final NearbyStatus status;

  /// Nearest first.
  final List<Json> jobs;

  /// Job id to distance in km, from the RPC.
  final Map<String, double> distanceKm;
}

/// The nearby_jobs RPC returns only id, title and distance, so the ids it
/// gives are re-read from `jobs` with the same columns the other rows use.
final regionJobsProvider = FutureProvider<RegionJobs>((ref) async {
  try {
    final position = await _grantedPosition();
    if (position == null) return const RegionJobs.needsLocation();

    final nearby = (await LocationService.instance.nearbyJobs(
      lat: position.latitude,
      lng: position.longitude,
      radiusKm: kRegionRadiusKm,
    ))
        .take(kRegionJobsLimit)
        .toList();
    if (nearby.isEmpty) {
      return const RegionJobs.ready(<Json>[], <String, double>{});
    }

    final rows = await _db
        .from('jobs')
        .select(_jobColumns)
        .inFilter('id', [for (final n in nearby) n.id]).eq('status', 'open');
    final byId = {
      for (final r in rows) (r['id'] as String): Json.from(r as Map),
    };

    final jobs = <Json>[];
    final distances = <String, double>{};
    for (final n in nearby) {
      final row = byId[n.id];
      if (row == null) continue;
      jobs.add(row);
      distances[n.id] = n.distanceKm;
    }
    return RegionJobs.ready(jobs, distances);
  } catch (e, st) {
    debugPrint('talent_service: fetching region jobs failed: $e\n$st');
    rethrow;
  }
});

@immutable
class NearbyWorkshops {
  const NearbyWorkshops.ready(this.centres, this.distanceKm)
      : status = NearbyStatus.ready;
  const NearbyWorkshops.needsLocation()
      : status = NearbyStatus.needsLocation,
        centres = const <Json>[],
        distanceKm = const <String, double>{};

  final NearbyStatus status;

  /// Service centres in the Workshops category, nearest first.
  final List<Json> centres;

  /// Store id to distance in km, from the RPC.
  final Map<String, double> distanceKm;
}

/// Workshops are service centres (stores with store_type = 'service') in
/// the Workshops category. The workshop list is small, so it is read first
/// and then matched against the stores near the person (nearby_stores),
/// which keeps the distance order without a new SQL function.
final nearbyWorkshopsProvider = FutureProvider<NearbyWorkshops>((ref) async {
  try {
    final categoriesFuture = ref.watch(talentCategoriesProvider.future);

    final position = await _grantedPosition();
    if (position == null) return const NearbyWorkshops.needsLocation();

    final categories = await categoriesFuture;
    String? categoryId;
    for (final row in categories) {
      if (row['slug'] == kWorkshopsSlug) categoryId = row['id'] as String?;
    }
    if (categoryId == null) {
      return const NearbyWorkshops.ready(<Json>[], <String, double>{});
    }

    final centres = await _fetchServiceCentres(
      categoryId: categoryId,
      limit: 200,
    );
    if (centres.isEmpty) {
      return const NearbyWorkshops.ready(<Json>[], <String, double>{});
    }

    final nearby = await LocationService.instance.nearbyStores(
      lat: position.latitude,
      lng: position.longitude,
      radiusKm: kRegionRadiusKm,
    );
    final byId = {for (final c in centres) (c['id'] as String): c};

    final found = <Json>[];
    final distances = <String, double>{};
    for (final n in nearby) {
      final centre = byId[n.id];
      if (centre == null) continue;
      found.add(centre);
      distances[n.id] = n.distanceKm;
      if (found.length == kNearbyWorkshopsLimit) break;
    }
    return NearbyWorkshops.ready(found, distances);
  } catch (e, st) {
    debugPrint('talent_service: fetching nearby workshops failed: $e\n$st');
    rethrow;
  }
});

/// Open jobs, posted services and people open to work that match [term]
/// (already sanitised; empty means newest). Same columns as the Talent tab,
/// so the detail screens get everything they expect.
Future<({List<Json> jobs, List<Json> services, List<Json> people})>
    searchTalent(String term, {int limit = 8}) async {
  var jobs = _db.from('jobs').select(_jobColumns).eq('status', 'open');
  var services =
      _db.from('services').select(_serviceColumns).eq('is_active', true);
  var people = _db
      .from('talent_profiles')
      .select(_personColumns)
      .eq('open_to_work', true);
  if (term.isNotEmpty) {
    jobs = jobs.or('title.ilike.%$term%,location.ilike.%$term%');
    services = services.or('title.ilike.%$term%,description.ilike.%$term%');
    people = people.or('full_name.ilike.%$term%,profession.ilike.%$term%');
  }
  final rows = await Future.wait([
    jobs.order('created_at', ascending: false).limit(limit),
    services.order('created_at', ascending: false).limit(limit),
    people.order('updated_at', ascending: false).limit(limit),
  ]);
  return (
    jobs: List<Json>.from(rows[0]),
    services: List<Json>.from(rows[1]),
    people: List<Json>.from(rows[2]),
  );
}
