// lib/services/talent_applicants_service.dart
//
// What an employer sees for one of their jobs: who applied, each person's
// Open to work profile, and the contact details they chose to share.
//
// Needs sql/talent_profiles_v2.sql: its policies let a job's poster read
// the applications to that job and the profile and contact of each
// applicant. Anyone else gets no rows.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'talent_service.dart' show Json;

class Applicant {
  const Applicant({
    required this.applicationId,
    required this.appliedAt,
    this.note,
    this.profile,
    this.contact,
  });

  final String applicationId;
  final DateTime appliedAt;

  /// The short note sent with the application.
  final String? note;

  /// The applicant's talent_profiles row with `person` and `category`
  /// embedded, in the same shape the Talent tab uses. Null if they have no
  /// profile (applications made before profiles existed).
  final Json? profile;

  /// talent_private row: phone, email, age.
  final Json? contact;
}

class TalentApplicantsException implements Exception {
  const TalentApplicantsException(this.message);

  final String message;

  @override
  String toString() => message;
}

const String _profileColumns = '''
  user_id, full_name, profession, skills, summary, location,
  experience_years, open_to_work, category_id, created_at, updated_at,
  person:users!user_id ( id, display_name, username, avatar_url ),
  category:categories!category_id ( id, name )
''';

Future<List<Applicant>> fetchApplicants(String jobId) async {
  final db = Supabase.instance.client;
  try {
    final apps = List<Json>.from(
      await db
          .from('applications')
          .select('id, applicant_id, cover_letter, created_at')
          .eq('job_id', jobId)
          .order('created_at', ascending: false)
          .limit(100),
    );
    if (apps.isEmpty) return const [];

    final ids = {for (final a in apps) a['applicant_id'] as String}.toList();
    final results = await Future.wait([
      db
          .from('talent_profiles')
          .select(_profileColumns)
          .inFilter('user_id', ids),
      db
          .from('talent_private')
          .select('user_id, phone, email, age')
          .inFilter('user_id', ids),
    ]);
    final profiles = {
      for (final p in List<Json>.from(results[0])) p['user_id'] as String: p,
    };
    final contacts = {
      for (final c in List<Json>.from(results[1])) c['user_id'] as String: c,
    };

    return [
      for (final a in apps)
        Applicant(
          applicationId: a['id'] as String,
          appliedAt: DateTime.parse(a['created_at'] as String),
          note: (a['cover_letter'] as String?)?.trim().isEmpty ?? true
              ? null
              : (a['cover_letter'] as String).trim(),
          profile: profiles[a['applicant_id']],
          contact: contacts[a['applicant_id']],
        ),
    ];
  } catch (e, st) {
    debugPrint('talent_applicants_service: loading applicants failed: $e\n$st');
    throw const TalentApplicantsException("Couldn't load the applicants.");
  }
}
