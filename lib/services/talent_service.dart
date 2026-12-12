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
    'category_id, created_at';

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
//  JOBS IN YOUR REGION
//  The nearby_jobs RPC returns only id, title and distance, so the ids it
//  gives are re-read from `jobs` with the same columns the other rows use.
//  Location is never asked for here: the Talent tab is built at app start,
//  so a prompt from this provider would fire before the person opens the
//  tab. If permission isn't already granted the section offers a button
//  instead (see TalentView).
// ─────────────────────────────────────────

/// How far "your region" reaches.
const double kRegionRadiusKm = 25;

/// Cards in the "Jobs in your region" row.
const int kRegionJobsLimit = 10;

enum RegionJobsStatus { ready, needsLocation }

@immutable
class RegionJobs {
  const RegionJobs.ready(this.jobs, this.distanceKm)
      : status = RegionJobsStatus.ready;
  const RegionJobs.needsLocation()
      : status = RegionJobsStatus.needsLocation,
        jobs = const <Json>[],
        distanceKm = const <String, double>{};

  final RegionJobsStatus status;

  /// Nearest first.
  final List<Json> jobs;

  /// Job id to distance in km, from the RPC.
  final Map<String, double> distanceKm;
}

final regionJobsProvider = FutureProvider<RegionJobs>((ref) async {
  try {
    final permission = await Geolocator.checkPermission();
    final granted = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
    if (!granted || !await Geolocator.isLocationServiceEnabled()) {
      return const RegionJobs.needsLocation();
    }

    final fix = await LocationService.instance.getCurrentSnapshot();
    final position = fix.position;
    if (!fix.isSuccess || position == null) {
      return const RegionJobs.needsLocation();
    }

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
        .inFilter('id', [for (final n in nearby) n.id])
        .eq('status', 'open');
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
