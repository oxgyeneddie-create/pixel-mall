// lib/services/talent_profile_service.dart
//
// A person's own "open to work" profile (table talent_profiles, created by
// sql/talent_profiles.sql). The public read side lives in
// talent_service.dart; this file is the owner's read and write.
//
// RLS: insert and update require user_id = my_user_id(), so callers pass
// users.id (UserModel.id), not the auth id.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TalentProfileException implements Exception {
  const TalentProfileException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TalentProfileService {
  TalentProfileService._();

  static final TalentProfileService instance = TalentProfileService._();

  static const int maxSkills = 15;
  static const int maxSkillLength = 30;

  SupabaseClient get _db => Supabase.instance.client;

  /// The signed-in person's own profile, or null if they never set one up.
  Future<Map<String, dynamic>?> fetchMine(String userId) async {
    try {
      return await _db
          .from('talent_profiles')
          .select(
            'user_id, profession, category_id, skills, summary, location, '
            'experience_years, open_to_work',
          )
          .eq('user_id', userId)
          .maybeSingle();
    } catch (e, st) {
      throw _wrap(e, st, 'loading your profile');
    }
  }

  /// Creates or updates the profile in one call.
  Future<void> save({
    required String userId,
    required String profession,
    required List<String> skills,
    required String summary,
    required bool openToWork,
    String? categoryId,
    String? location,
    int? experienceYears,
  }) async {
    try {
      await _db.from('talent_profiles').upsert({
        'user_id': userId,
        'profession': profession.trim(),
        'category_id': categoryId,
        'skills': skills,
        'summary': summary.trim(),
        'location': (location == null || location.trim().isEmpty)
            ? null
            : location.trim(),
        'experience_years': experienceYears,
        'open_to_work': openToWork,
      }, onConflict: 'user_id');
    } catch (e, st) {
      throw _wrap(e, st, 'saving your profile');
    }
  }

  /// Switches visibility on the Talent tab without touching the details.
  Future<void> setOpenToWork({
    required String userId,
    required bool value,
  }) async {
    try {
      await _db
          .from('talent_profiles')
          .update({'open_to_work': value}).eq('user_id', userId);
    } catch (e, st) {
      throw _wrap(e, st, 'updating your profile');
    }
  }

  /// "Cleaning, Laundry,  guest service" -> [Cleaning, Laundry, guest service]
  /// Trims, drops blanks and duplicates, and keeps the database limits.
  static List<String> parseSkills(String text) {
    final seen = <String>{};
    final skills = <String>[];
    for (final raw in text.split(RegExp(r'[,\n]'))) {
      var skill = raw.trim();
      if (skill.isEmpty) continue;
      if (skill.length > maxSkillLength) {
        skill = skill.substring(0, maxSkillLength).trim();
      }
      if (seen.add(skill.toLowerCase())) skills.add(skill);
      if (skills.length == maxSkills) break;
    }
    return skills;
  }

  TalentProfileException _wrap(Object e, StackTrace st, String doing) {
    debugPrint('TalentProfileService: $doing failed: $e\n$st');
    if (e is PostgrestException) {
      if (e.code == '42P01') {
        return const TalentProfileException(
          'Open to work is not available yet. Try again later.',
        );
      }
      if (e.code == '23514') {
        return const TalentProfileException(
          'Check your details: the profession needs 2 to 80 letters and the '
          'summary is at most 600.',
        );
      }
      if (e.code == '42501') {
        return const TalentProfileException('Sign in to edit your profile.');
      }
    }
    return TalentProfileException("Couldn't finish $doing. Try again.");
  }
}
