// lib/services/talent_profile_service.dart
//
// A person's own "open to work" profile. It is the application: Apply sends
// it to the employer, so nobody has to upload a CV.
//
//   talent_profiles  public while open_to_work is on: name, profession,
//                    skills, summary, city, years of experience
//   talent_private   owner and employers they applied to only: phone,
//                    email, age
//
// Both tables are created by sql/talent_profiles.sql and
// sql/talent_profiles_v2.sql. RLS requires user_id = my_user_id(), so
// callers pass users.id (UserModel.id), not the auth id.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TalentProfileException implements Exception {
  const TalentProfileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The person's own profile and private details, merged for the editor.
class MyTalentProfile {
  const MyTalentProfile({
    required this.fullName,
    required this.profession,
    required this.skills,
    required this.summary,
    required this.openToWork,
    this.categoryId,
    this.city,
    this.experienceYears,
    this.phone,
    this.email,
    this.age,
  });

  final String fullName;
  final String profession;
  final List<String> skills;
  final String summary;
  final bool openToWork;
  final String? categoryId;
  final String? city;
  final int? experienceYears;
  final String? phone; // +2567XXXXXXXX
  final String? email;
  final int? age;
}

class TalentProfileService {
  TalentProfileService._();

  static final TalentProfileService instance = TalentProfileService._();

  static const int maxSkills = 15;
  static const int maxSkillLength = 30;

  SupabaseClient get _db => Supabase.instance.client;

  /// The signed-in person's own profile, or null if they never set one up.
  Future<MyTalentProfile?> fetchMine(String userId) async {
    try {
      final results = await Future.wait([
        _db
            .from('talent_profiles')
            .select(
              'full_name, profession, category_id, skills, summary, '
              'location, experience_years, open_to_work',
            )
            .eq('user_id', userId)
            .maybeSingle(),
        _db
            .from('talent_private')
            .select('phone, email, age')
            .eq('user_id', userId)
            .maybeSingle(),
      ]);
      final profile = results[0];
      final private = results[1];
      if (profile == null) return null;
      return MyTalentProfile(
        fullName: (profile['full_name'] ?? '').toString(),
        profession: (profile['profession'] ?? '').toString(),
        skills: [
          for (final s in (profile['skills'] as List? ?? const []))
            s.toString(),
        ],
        summary: (profile['summary'] ?? '').toString(),
        openToWork: profile['open_to_work'] != false,
        categoryId: profile['category_id'] as String?,
        city: profile['location'] as String?,
        experienceYears: (profile['experience_years'] as num?)?.toInt(),
        phone: private?['phone'] as String?,
        email: private?['email'] as String?,
        age: (private?['age'] as num?)?.toInt(),
      );
    } catch (e, st) {
      throw _wrap(e, st, 'loading your profile');
    }
  }

  /// The signed-in person's own account phone, for "use my number".
  Future<String?> fetchAccountPhone(String userId) async {
    try {
      final row = await _db
          .from('users')
          .select('phone')
          .eq('id', userId)
          .maybeSingle();
      final raw = (row?['phone'] ?? '').toString().trim();
      return raw.isEmpty ? null : raw;
    } catch (e, st) {
      debugPrint('TalentProfileService: account phone unavailable: $e\n$st');
      return null;
    }
  }

  /// The email the person signed up with, for "use my email".
  String? get accountEmail {
    final email = _db.auth.currentUser?.email?.trim();
    return (email == null || email.isEmpty) ? null : email;
  }

  /// Creates or updates both tables. The public profile is written first;
  /// both writes are upserts, so a retry after a failure is safe.
  Future<void> save({
    required String userId,
    required String fullName,
    required String profession,
    required int experienceYears,
    required String city,
    required List<String> skills,
    required String summary,
    required bool openToWork,
    String? categoryId,
    String? phone,
    String? email,
    int? age,
  }) async {
    if (phone == null && email == null) {
      throw const TalentProfileException(
        'Add a phone number or an email so employers can reach you.',
      );
    }
    try {
      await _db.from('talent_profiles').upsert({
        'user_id': userId,
        'full_name': fullName.trim(),
        'profession': profession.trim(),
        'category_id': categoryId,
        'skills': skills,
        'summary': summary.trim(),
        'location': city,
        'experience_years': experienceYears,
        'open_to_work': openToWork,
      }, onConflict: 'user_id');
      await _db.from('talent_private').upsert({
        'user_id': userId,
        'phone': phone,
        'email': email,
        'age': age,
      }, onConflict: 'user_id');
    } catch (e, st) {
      throw _wrap(e, st, 'saving your profile');
    }
  }

  // ── Input helpers ─────────────────────────────────────────────

  /// "0771 234 567", "+256771234567", "256 771234567" -> "+256771234567".
  /// Null when it is not a Ugandan number.
  static String? normalizePhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('256') && digits.length == 12) {
      digits = digits.substring(3);
    } else if (digits.startsWith('0') && digits.length == 10) {
      digits = digits.substring(1);
    }
    if (!RegExp(r'^[1-9]\d{8}$').hasMatch(digits)) return null;
    return '+256$digits';
  }

  /// "+256771234567" -> "+256 771 234 567".
  static String formatPhone(String e164) {
    if (e164.length != 13 || !e164.startsWith('+256')) return e164;
    return '${e164.substring(0, 4)} ${e164.substring(4, 7)} '
        '${e164.substring(7, 10)} ${e164.substring(10)}';
  }

  static bool isValidEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(value.trim());

  /// Adds one skill: trims, drops blanks and case-insensitive duplicates,
  /// and keeps the database limits. Returns the new list.
  static List<String> addSkill(List<String> current, String raw) {
    var skill = raw.trim();
    if (skill.isEmpty || current.length >= maxSkills) return current;
    if (skill.length > maxSkillLength) {
      skill = skill.substring(0, maxSkillLength).trim();
    }
    final exists = current.any((s) => s.toLowerCase() == skill.toLowerCase());
    return exists ? current : [...current, skill];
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
          'Check your details. The phone number must be a Ugandan number '
          'and the other fields must not be too long.',
        );
      }
      if (e.code == '42501') {
        return const TalentProfileException('Sign in to edit your profile.');
      }
    }
    return TalentProfileException("Couldn't finish $doing. Try again.");
  }
}
