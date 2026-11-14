import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────
//  TALENT SERVICE
//  Data access for the Talent tab: careers row,
//  talent categories, and the mixed jobs/services feed.
//  Columns verified against the live schema
//  (categories, jobs, services).
// ─────────────────────────────────────────

typedef Json = Map<String, dynamic>;

enum TalentKind { all, jobs, services }

/// Jobs shown in the Careers row on the Talent tab.
const int kCareersRowLimit = 10;

/// Rows fetched per source (jobs, services) for the list screen.
const int kFeedLimit = 20;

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

const String _serviceColumns = '''
  id, title, description, price, price_type, currency,
  location, is_remote, images, rating, review_count,
  created_at, category_id,
  provider:users!provider_id ( id, display_name, username, avatar_url ),
  category:categories!category_id ( id, name )
''';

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

Future<List<Json>> _fetchServices({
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
    debugPrint('talent_service: fetching services failed: $e\n$st');
    rethrow;
  }
}

// ─────────────────────────────────────────
//  FEED MODELS
// ─────────────────────────────────────────

/// One row in the mixed feed: either a job or a service.
class TalentItem {
  const TalentItem.job(this.data) : isJob = true;
  const TalentItem.service(this.data) : isJob = false;

  final bool isJob;
  final Json data;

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

/// Jobs and services merged newest-first. Both queries run in parallel.
final talentFeedProvider = FutureProvider.autoDispose
    .family<List<TalentItem>, TalentFeedQuery>((ref, query) async {
  final Future<List<Json>> jobsFuture = query.kind == TalentKind.services
      ? Future.value(<Json>[])
      : _fetchJobs(categoryId: query.categoryId, limit: kFeedLimit);
  final Future<List<Json>> servicesFuture = query.kind == TalentKind.jobs
      ? Future.value(<Json>[])
      : _fetchServices(categoryId: query.categoryId, limit: kFeedLimit);

  final results = await Future.wait([jobsFuture, servicesFuture]);

  final items = <TalentItem>[
    ...results[0].map(TalentItem.job),
    ...results[1].map(TalentItem.service),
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
