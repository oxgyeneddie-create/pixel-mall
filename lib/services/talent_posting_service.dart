// lib/services/talent_posting_service.dart
//
// Creating and managing jobs and services from the Profile tab.
// Display-side reads for the Talent tab live in talent_service.dart.
//
// Verified against the live schema:
//   jobs      poster_id / category_id / title / description NOT NULL rules,
//             job_type and status CHECK constraints
//   services  provider_id, price_type CHECK constraint
//   RLS       INSERT requires poster_id / provider_id = my_user_id(),
//             so callers pass users.id (UserModel.id), not the auth id.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Allowed jobs.job_type values (label shown in the app).
/// 'freelance' needs talent_posting_setup.sql to have been run.
const Map<String, String> kJobTypes = {
  'full_time': 'Full time',
  'part_time': 'Part time',
  'contract': 'Contract',
  'freelance': 'Freelance',
  'internship': 'Internship',
  'volunteer': 'Volunteer',
};

/// Allowed services.price_type values.
const Map<String, String> kPriceTypes = {
  'fixed': 'Fixed',
  'hourly': 'Hourly',
  'daily': 'Daily',
  'negotiable': 'Negotiable',
};

/// Allowed jobs.status values.
class JobStatus {
  JobStatus._();

  static const open = 'open';
  static const paused = 'paused';
  static const closed = 'closed';
  static const filled = 'filled';
}

const String _serviceBucket = 'service-images';

class TalentPostingException implements Exception {
  const TalentPostingException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TalentPostingService {
  TalentPostingService._();

  static final TalentPostingService instance = TalentPostingService._();

  SupabaseClient get _db => Supabase.instance.client;

  // ─────────────────────────────────────────────
  // CATEGORIES
  // ─────────────────────────────────────────────

  /// Talent categories only (categories.type = 'talent'), in admin order.
  Future<List<Map<String, dynamic>>> fetchTalentCategories() async {
    try {
      final rows = await _db
          .from('categories')
          .select('id, name')
          .eq('type', 'talent')
          .order('sort_order', ascending: true);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e, st) {
      throw _wrap(e, st, 'loading categories');
    }
  }

  // ─────────────────────────────────────────────
  // JOBS
  // ─────────────────────────────────────────────

  Future<void> postJob({
    required String posterId,
    required String categoryId,
    required String title,
    required String description,
    required String jobType,
    required bool isRemote,
    String? requirements,
    String? location,
    num? budgetMin,
    num? budgetMax,
    double? lat,
    double? lng,
  }) async {
    try {
      await _db.from('jobs').insert({
        'poster_id': posterId,
        'category_id': categoryId,
        'title': title.trim(),
        'description': description.trim(),
        'requirements': _blankToNull(requirements),
        'job_type': jobType,
        'is_remote': isRemote,
        'location': _blankToNull(location),
        'budget_min': budgetMin,
        'budget_max': budgetMax,
        'lat': lat,
        'lng': lng,
      });
    } catch (e, st) {
      throw _wrap(e, st, 'posting a job');
    }
  }

  Future<void> setJobStatus({
    required String jobId,
    required String status,
  }) async {
    try {
      await _db.from('jobs').update({'status': status}).eq('id', jobId);
    } catch (e, st) {
      throw _wrap(e, st, 'changing a job status');
    }
  }

  // ─────────────────────────────────────────────
  // SERVICES
  // ─────────────────────────────────────────────

  /// Uploads [photos] first, then inserts the service with their public URLs.
  /// If anything fails, photos uploaded so far are removed again so storage
  /// doesn't collect orphaned files.
  Future<void> postService({
    required String providerId,
    required String categoryId,
    required String title,
    required String description,
    required String priceType,
    required bool isRemote,
    num? price,
    String? location,
    List<File> photos = const [],
    double? lat,
    double? lng,
  }) async {
    final uploadedPaths = <String>[];
    try {
      final urls = <String>[];
      for (var i = 0; i < photos.length; i++) {
        final path = await _uploadServiceImage(
          providerId: providerId,
          file: photos[i],
          index: i,
        );
        uploadedPaths.add(path);
        urls.add(_db.storage.from(_serviceBucket).getPublicUrl(path));
      }

      await _db.from('services').insert({
        'provider_id': providerId,
        'category_id': categoryId,
        'title': title.trim(),
        'description': description.trim(),
        'price_type': priceType,
        'price': priceType == 'negotiable' ? null : price,
        'is_remote': isRemote,
        'location': _blankToNull(location),
        'images': urls,
        'lat': lat,
        'lng': lng,
      });
    } catch (e, st) {
      await _removeUploaded(uploadedPaths);
      throw _wrap(e, st, 'posting a service');
    }
  }

  Future<void> setServiceActive({
    required String serviceId,
    required bool isActive,
  }) async {
    try {
      await _db
          .from('services')
          .update({'is_active': isActive}).eq('id', serviceId);
    } catch (e, st) {
      throw _wrap(e, st, 'changing a service status');
    }
  }

  // ─────────────────────────────────────────────
  // STORAGE
  // ─────────────────────────────────────────────

  /// Converts the photo to a resized JPEG on the phone, uploads it, and
  /// returns the storage path. Phones often hand over HEIC/HEIF photos, which
  /// the bucket rejects (and other devices can't display), so every photo goes
  /// through the same conversion. Folder = provider's users.id, which is what
  /// the bucket policy checks.
  Future<String> _uploadServiceImage({
    required String providerId,
    required File file,
    required int index,
  }) async {
    final bytes = await FlutterImageCompress.compressWithFile(
      file.path,
      minWidth: 1280,
      minHeight: 1280,
      quality: 80,
      format: CompressFormat.jpeg,
    );
    if (bytes == null) {
      throw const TalentPostingException(
        'That photo could not be processed. Try a different one.',
      );
    }

    final path =
        '$providerId/${DateTime.now().millisecondsSinceEpoch}_$index.jpg';
    await _db.storage.from(_serviceBucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return path;
  }

  Future<void> _removeUploaded(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(_serviceBucket).remove(paths);
    } catch (e, st) {
      debugPrint('TalentPostingService: cleaning up photos failed: $e\n$st');
    }
  }

  // ─────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Logs the real error, returns a message that is safe to show.
  TalentPostingException _wrap(Object error, StackTrace st, String action) {
    debugPrint('TalentPostingService: $action failed: $error\n$st');

    if (error is TalentPostingException) return error;

    if (error is PostgrestException) {
      final msg = error.message.toLowerCase();
      if (error.code == '42501' || msg.contains('row-level security')) {
        return const TalentPostingException(
          "You don't have permission to do that. Please sign in again.",
        );
      }
      if (msg.contains('jobs_job_type_check')) {
        return const TalentPostingException(
          "That job type isn't available yet.",
        );
      }
      if (msg.contains('check constraint')) {
        return const TalentPostingException(
          'Some details are not valid. Please review the form.',
        );
      }
    }
    if (error is StorageException) {
      return const TalentPostingException(
        'A photo could not be uploaded. Please try again.',
      );
    }
    return const TalentPostingException(
      'Something went wrong. Please try again.',
    );
  }
}
