import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────
//  TALENT APPLY SERVICE
//  Who is viewing, which jobs they already applied to, and
//  submitting an application. Kept apart from talent_service.dart,
//  which is read-only feed data.
// ─────────────────────────────────────────

SupabaseClient get _db => Supabase.instance.client;

/// The signed-in user as the Talent screens need them.
@immutable
class TalentViewer {
  const TalentViewer({required this.id, this.cvUrl});

  /// users.id (not the auth id).
  final String id;
  final String? cvUrl;

  bool get hasCv => cvUrl != null && cvUrl!.isNotEmpty;
}

/// Null when signed out.
final talentViewerProvider = FutureProvider.autoDispose<TalentViewer?>((ref) async {
  final authId = _db.auth.currentUser?.id;
  if (authId == null) return null;
  try {
    final row = await _db
        .from('users')
        .select('id, cv_url')
        .eq('auth_id', authId)
        .maybeSingle();
    if (row == null) return null;
    return TalentViewer(
      id: row['id'] as String,
      cvUrl: row['cv_url'] as String?,
    );
  } catch (e, st) {
    debugPrint('talent_apply_service: loading viewer failed: $e\n$st');
    rethrow;
  }
});

/// Job ids the signed-in user has already applied to. One query, shared by
/// every Apply button on screen.
final appliedJobIdsProvider = FutureProvider.autoDispose<Set<String>>((ref) async {
  final viewer = await ref.watch(talentViewerProvider.future);
  if (viewer == null) return <String>{};
  try {
    final rows = await _db
        .from('applications')
        .select('job_id')
        .eq('applicant_id', viewer.id);
    return {for (final r in rows) r['job_id'] as String};
  } catch (e, st) {
    debugPrint('talent_apply_service: loading applications failed: $e\n$st');
    rethrow;
  }
});

enum ApplyOutcome { applied, alreadyApplied, needsCv, failed }

/// Inserts one application. Maps the two expected database refusals
/// (duplicate application, CV required) to outcomes instead of raw errors.
Future<ApplyOutcome> submitApplication({
  required String jobId,
  required TalentViewer viewer,
  String? coverLetter,
}) async {
  try {
    await _db.from('applications').insert({
      'job_id': jobId,
      'applicant_id': viewer.id,
      'cv_url': viewer.cvUrl,
      'cover_letter': coverLetter,
    });
    return ApplyOutcome.applied;
  } on PostgrestException catch (e) {
    debugPrint('talent_apply_service: apply refused: ${e.code} ${e.message}');
    switch (e.code) {
      case '23505':
        return ApplyOutcome.alreadyApplied;
      case '23502':
        return ApplyOutcome.needsCv;
      default:
        return ApplyOutcome.failed;
    }
  } catch (e, st) {
    debugPrint('talent_apply_service: apply failed: $e\n$st');
    return ApplyOutcome.failed;
  }
}
