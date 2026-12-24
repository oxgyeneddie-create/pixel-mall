// lib/services/school_service.dart
//
// Data access for school pages and classrooms (sql/education.sql).
//
//   profile      fetchProfile(), saveProfile(), uploadGalleryPhoto(),
//                removeGalleryPhoto()
//   parent       submitAdmission(), fetchMyAdmissions(), withdrawAdmission(),
//                fetchMyClassrooms(), enterClassroom()
//   school       fetchAdmissions(), pendingAdmissionCount(), reviewAdmission(),
//                fetchRoster(), addStudent(), setStudent(), releaseCode(),
//                fetchClassrooms(), createClassroom(), setClassroomPassword(),
//                deleteClassroom(), fetchMembers(), post(), deletePost()
//   room         fetchPosts(), fileLink()
//
// Nothing here writes a table directly: every change is an RPC that checks
// who is asking. Classroom files sit in the private `classroom-files` bucket
// and are opened with a one-hour signed link, so no file is ever public.
//
// Cost: one query per screen load, no realtime channels; lists refresh on
// pull-to-refresh. Photos are shrunk to a 1600 px JPEG on the phone before
// upload.

import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/directory_models.dart';
import '../models/school_models.dart';

/// The school's page content (motto, about, agenda, photos).
final schoolProfileProvider =
    FutureProvider.autoDispose.family<SchoolProfile, String>(
  (ref, storeId) => SchoolService.instance.fetchProfile(storeId),
);

/// The signed-in parent's registrations at one school.
final myAdmissionsProvider =
    FutureProvider.autoDispose.family<List<SchoolAdmission>, String>(
  (ref, storeId) => SchoolService.instance.fetchMyAdmissions(storeId),
);

/// The rooms the signed-in person already entered at one school.
final myClassroomsProvider =
    FutureProvider.autoDispose.family<List<Classroom>, String>(
  (ref, storeId) => SchoolService.instance.fetchMyClassrooms(storeId),
);

/// Registrations the school has not answered yet.
final pendingAdmissionsProvider =
    FutureProvider.autoDispose.family<int, String>(
  (ref, storeId) => SchoolService.instance.pendingAdmissionCount(storeId),
);

class SchoolService {
  SchoolService._();
  static final SchoolService instance = SchoolService._();

  static const String _photoBucket = 'school-photos';
  static const String _fileBucket = 'classroom-files';
  static const int _maxFileBytes = 15 * 1024 * 1024;
  static const int _maxRows = 200;

  /// File types a classroom accepts, with the content type each is stored as.
  static const Map<String, String> fileTypes = {
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'txt': 'text/plain',
    'csv': 'text/csv',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  SupabaseClient get _db => Supabase.instance.client;

  // ── Errors ────────────────────────────────────────────────────

  /// Our SQL functions raise plain-English messages (code P0001); anything
  /// else is a network or server problem the person can only retry.
  SchoolException _translate(Object e) {
    if (e is PostgrestException) {
      if (e.code == 'P0001' && e.message.trim().isNotEmpty) {
        return SchoolException(e.message.trim());
      }
      return const SchoolException("Couldn't reach the school. Try again.");
    }
    if (e is StorageException) {
      final m = e.message.toLowerCase();
      if (m.contains('size') ||
          m.contains('too large') ||
          m.contains('exceed')) {
        return const SchoolException(
            'That file is too big. The limit is 15 MB.');
      }
      if (m.contains('mime') || m.contains('type')) {
        return const SchoolException("That kind of file isn't allowed here.");
      }
      return const SchoolException("The upload didn't go through. Try again.");
    }
    if (e is SchoolException) return e;
    return const SchoolException('Something went wrong. Try again.');
  }

  String _uid() {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw const SchoolException('Sign in first.');
    return uid;
  }

  // ── Profile ───────────────────────────────────────────────────

  Future<SchoolProfile> fetchProfile(String storeId) async {
    try {
      final row = await _db
          .from('school_profiles')
          .select('school_code, motto, about, agenda, gallery')
          .eq('store_id', storeId)
          .maybeSingle();
      if (row == null) return SchoolProfile.empty;
      return SchoolProfile.fromMap(Map<String, dynamic>.from(row));
    } catch (e, st) {
      debugPrint('SchoolService.fetchProfile failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> saveProfile(
    String storeId, {
    required String motto,
    required String about,
    required List<AgendaItem> agenda,
    required List<String> gallery,
  }) async {
    try {
      await _db.rpc('save_school_profile', params: {
        'p_store_id': storeId,
        'p_motto': motto,
        'p_about': about,
        'p_agenda': [
          for (final a in agenda)
            if (a.title.trim().isNotEmpty) a.toJson(),
        ],
        'p_gallery': gallery,
      });
    } catch (e, st) {
      debugPrint('SchoolService.saveProfile failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// Shrinks the photo to a JPEG, uploads it under the school's folder and
  /// returns its public link.
  Future<String> uploadGalleryPhoto(String storeId, XFile photo) async {
    try {
      final bytes = await FlutterImageCompress.compressWithFile(
        photo.path,
        minWidth: 1600,
        minHeight: 1600,
        quality: 82,
        format: CompressFormat.jpeg,
      );
      if (bytes == null) {
        throw const SchoolException(
          'That photo could not be processed. Try a different one.',
        );
      }
      final path = '$storeId/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _db.storage.from(_photoBucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      return _db.storage.from(_photoBucket).getPublicUrl(path);
    } catch (e, st) {
      debugPrint('SchoolService.uploadGalleryPhoto failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// Best effort: a leftover file is harmless, so this never throws.
  Future<void> removeGalleryPhoto(String url) async {
    final marker = '/$_photoBucket/';
    final i = url.indexOf(marker);
    if (i < 0) return;
    final path = Uri.decodeComponent(url.substring(i + marker.length));
    try {
      await _db.storage.from(_photoBucket).remove([path]);
    } catch (e, st) {
      debugPrint('SchoolService.removeGalleryPhoto failed: $e\n$st');
    }
  }

  // ── Parent: registrations ─────────────────────────────────────

  Future<void> submitAdmission({
    required String storeId,
    required String childName,
    required DateTime dateOfBirth,
    required SchoolLevel level,
    required String classWanted,
    required String previousSchool,
    required String guardianName,
    required String guardianPhone,
    required String note,
  }) async {
    try {
      await _db.rpc('submit_admission', params: {
        'p_store_id': storeId,
        'p_child_name': childName,
        'p_date_of_birth': isoDate(dateOfBirth),
        'p_level': level.value,
        'p_class_wanted': classWanted,
        'p_previous_school': previousSchool,
        'p_guardian_name': guardianName,
        'p_guardian_phone': guardianPhone,
        'p_note': note,
      });
    } catch (e, st) {
      debugPrint('SchoolService.submitAdmission failed: $e\n$st');
      throw _translate(e);
    }
  }

  static const String _admissionColumns =
      'id, store_id, child_name, date_of_birth, level, class_wanted, '
      'previous_school, guardian_name, guardian_phone, note, status, '
      'student_code, decline_reason, created_at';

  Future<List<SchoolAdmission>> fetchMyAdmissions(String storeId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final rows = await _db
          .from('school_admissions')
          .select(_admissionColumns)
          .eq('store_id', storeId)
          .eq('applicant_id', uid)
          .neq('status', 'withdrawn')
          .order('created_at', ascending: false)
          .limit(20);
      return [
        for (final r in rows)
          SchoolAdmission.fromMap(Map<String, dynamic>.from(r)),
      ];
    } catch (e, st) {
      debugPrint('SchoolService.fetchMyAdmissions failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> withdrawAdmission(String admissionId) async {
    try {
      await _db
          .rpc('withdraw_admission', params: {'p_admission_id': admissionId});
    } catch (e, st) {
      debugPrint('SchoolService.withdrawAdmission failed: $e\n$st');
      throw _translate(e);
    }
  }

  // ── School: registrations ─────────────────────────────────────

  Future<List<SchoolAdmission>> fetchAdmissions(String storeId) async {
    try {
      final rows = await _db
          .from('school_admissions')
          .select(_admissionColumns)
          .eq('store_id', storeId)
          .neq('status', 'withdrawn')
          .order('created_at', ascending: false)
          .limit(_maxRows);
      return [
        for (final r in rows)
          SchoolAdmission.fromMap(Map<String, dynamic>.from(r)),
      ];
    } catch (e, st) {
      debugPrint('SchoolService.fetchAdmissions failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<int> pendingAdmissionCount(String storeId) async {
    try {
      final rows = await _db
          .from('school_admissions')
          .select('id')
          .eq('store_id', storeId)
          .eq('status', 'pending')
          .limit(100);
      return rows.length;
    } catch (e, st) {
      debugPrint('SchoolService.pendingAdmissionCount failed: $e\n$st');
      return 0;
    }
  }

  /// Approving returns the new child's ID; declining returns null.
  Future<String?> reviewAdmission(
    String admissionId, {
    required bool approve,
    String classLabel = '',
    String reason = '',
  }) async {
    try {
      final res = await _db.rpc('review_admission', params: {
        'p_admission_id': admissionId,
        'p_approve': approve,
        'p_class_label': classLabel,
        'p_reason': reason,
      });
      return res is Map ? res['student_code'] as String? : null;
    } catch (e, st) {
      debugPrint('SchoolService.reviewAdmission failed: $e\n$st');
      throw _translate(e);
    }
  }

  // ── School: roll ──────────────────────────────────────────────

  Future<List<SchoolStudent>> fetchRoster(String storeId) async {
    try {
      final rows = await _db
          .from('school_students')
          .select(
            'id, store_id, student_code, full_name, date_of_birth, '
            'class_label, guardian_name, guardian_phone, user_id, status',
          )
          .eq('store_id', storeId)
          .order('full_name', ascending: true)
          .limit(1000);
      return [
        for (final r in rows)
          SchoolStudent.fromMap(Map<String, dynamic>.from(r)),
      ];
    } catch (e, st) {
      debugPrint('SchoolService.fetchRoster failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// Returns the new child's ID.
  Future<String> addStudent({
    required String storeId,
    required String fullName,
    DateTime? dateOfBirth,
    String classLabel = '',
    String guardianName = '',
    String guardianPhone = '',
  }) async {
    try {
      final res = await _db.rpc('add_school_student', params: {
        'p_store_id': storeId,
        'p_full_name': fullName,
        'p_date_of_birth': dateOfBirth == null ? null : isoDate(dateOfBirth),
        'p_class_label': classLabel,
        'p_guardian_name': guardianName,
        'p_guardian_phone': guardianPhone,
      });
      final code = res is Map ? res['student_code'] as String? : null;
      if (code == null) {
        throw const SchoolException('The child was added but no ID came back.');
      }
      return code;
    } catch (e, st) {
      debugPrint('SchoolService.addStudent failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> setStudent(
    String studentId, {
    required String classLabel,
    required bool active,
  }) async {
    try {
      await _db.rpc('set_school_student', params: {
        'p_student_id': studentId,
        'p_class_label': classLabel,
        'p_status': active ? 'active' : 'left',
      });
    } catch (e, st) {
      debugPrint('SchoolService.setStudent failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> releaseCode(String studentId) async {
    try {
      await _db
          .rpc('release_student_code', params: {'p_student_id': studentId});
    } catch (e, st) {
      debugPrint('SchoolService.releaseCode failed: $e\n$st');
      throw _translate(e);
    }
  }

  // ── Classrooms ────────────────────────────────────────────────

  Future<List<Classroom>> fetchClassrooms(String storeId) async {
    try {
      final rows = await _db
          .from('school_classrooms')
          .select('id, store_id, name, level_label')
          .eq('store_id', storeId)
          .order('name', ascending: true)
          .limit(100);
      return [
        for (final r in rows) Classroom.fromMap(Map<String, dynamic>.from(r)),
      ];
    } catch (e, st) {
      debugPrint('SchoolService.fetchClassrooms failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<List<Classroom>> fetchMyClassrooms(String storeId) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final rows = await _db
          .from('classroom_members')
          .select(
              'classroom_id, school_classrooms!inner(id, store_id, name, level_label)')
          .eq('user_id', uid)
          .eq('school_classrooms.store_id', storeId);
      final seen = <String>{};
      final rooms = <Classroom>[];
      for (final r in rows) {
        final room = r['school_classrooms'];
        if (room is! Map) continue;
        final c = Classroom.fromMap(Map<String, dynamic>.from(room));
        if (seen.add(c.id)) rooms.add(c);
      }
      rooms
          .sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return rooms;
    } catch (e, st) {
      debugPrint('SchoolService.fetchMyClassrooms failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> createClassroom({
    required String storeId,
    required String name,
    required String levelLabel,
    required String password,
  }) async {
    try {
      await _db.rpc('create_classroom', params: {
        'p_store_id': storeId,
        'p_name': name,
        'p_level_label': levelLabel,
        'p_password': password,
      });
    } catch (e, st) {
      debugPrint('SchoolService.createClassroom failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> setClassroomPassword(String classroomId, String password) async {
    try {
      await _db.rpc('set_classroom_password', params: {
        'p_classroom_id': classroomId,
        'p_password': password,
      });
    } catch (e, st) {
      debugPrint('SchoolService.setClassroomPassword failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// Removes the room's files from storage, then the room itself.
  Future<void> deleteClassroom(String classroomId) async {
    try {
      final bucket = _db.storage.from(_fileBucket);
      for (var round = 0; round < 20; round++) {
        final files = await bucket.list(
          path: classroomId,
          searchOptions: const SearchOptions(limit: 100),
        );
        if (files.isEmpty) break;
        await bucket.remove([for (final f in files) '$classroomId/${f.name}']);
        if (files.length < 100) break;
      }
      await _db
          .rpc('delete_classroom', params: {'p_classroom_id': classroomId});
    } catch (e, st) {
      debugPrint('SchoolService.deleteClassroom failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// A child enters a room. Returns the message to show; throws when the ID
  /// or password is wrong, so the screen can keep the form open.
  Future<String> enterClassroom({
    required String classroomId,
    required String studentCode,
    required String password,
  }) async {
    try {
      final res = await _db.rpc('enter_classroom', params: {
        'p_classroom_id': classroomId,
        'p_student_code': studentCode,
        'p_password': password,
      });
      if (res is Map && res['ok'] == true) {
        return (res['message'] as String?) ?? 'Welcome.';
      }
      throw SchoolException(
        (res is Map ? res['message'] as String? : null) ??
            'That did not work. Try again.',
      );
    } catch (e, st) {
      debugPrint('SchoolService.enterClassroom failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<List<ClassroomMember>> fetchMembers(String classroomId) async {
    try {
      final rows = await _db
          .from('classroom_members')
          .select('student_id, school_students(full_name, student_code)')
          .eq('classroom_id', classroomId)
          .limit(1000);
      final out = <ClassroomMember>[];
      for (final r in rows) {
        final s = r['school_students'];
        if (s is! Map) continue;
        out.add(ClassroomMember(
          studentId: r['student_id'] as String,
          fullName: (s['full_name'] as String?) ?? '',
          code: (s['student_code'] as String?) ?? '',
        ));
      }
      out.sort((a, b) =>
          a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
      return out;
    } catch (e, st) {
      debugPrint('SchoolService.fetchMembers failed: $e\n$st');
      throw _translate(e);
    }
  }

  // ── Posts ─────────────────────────────────────────────────────

  Future<List<ClassroomPost>> fetchPosts(String classroomId) async {
    try {
      final rows = await _db
          .from('classroom_posts')
          .select(
            'id, classroom_id, kind, title, body, due_date, file_path, '
            'file_name, file_size, created_at',
          )
          .eq('classroom_id', classroomId)
          .order('created_at', ascending: false)
          .limit(_maxRows);
      return [
        for (final r in rows)
          ClassroomPost.fromMap(Map<String, dynamic>.from(r)),
      ];
    } catch (e, st) {
      debugPrint('SchoolService.fetchPosts failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// Uploads the attachment (if any), then creates the post. If the post
  /// fails, the uploaded file is removed again.
  Future<void> post({
    required String classroomId,
    required PostKind kind,
    required String title,
    required String body,
    DateTime? dueDate,
    String? filePath,
    String? fileName,
  }) async {
    String? storagePath;
    int? size;
    String? mime;
    try {
      _uid();
      if (filePath != null) {
        final name = fileName ?? filePath.split(Platform.pathSeparator).last;
        final ext =
            name.contains('.') ? name.split('.').last.toLowerCase() : '';
        mime = fileTypes[ext];
        if (mime == null) {
          throw const SchoolException(
            'Attach a PDF, Word, Excel, PowerPoint, text, CSV or picture file.',
          );
        }
        final file = File(filePath);
        size = await file.length();
        if (size > _maxFileBytes) {
          throw const SchoolException(
              'That file is too big. The limit is 15 MB.');
        }
        final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        storagePath =
            '$classroomId/${DateTime.now().millisecondsSinceEpoch}_$safe';
        await _db.storage.from(_fileBucket).uploadBinary(
              storagePath,
              await file.readAsBytes(),
              fileOptions: FileOptions(contentType: mime),
            );
      }

      try {
        await _db.rpc('post_to_classroom', params: {
          'p_classroom_id': classroomId,
          'p_kind': kind.value,
          'p_title': title,
          'p_body': body,
          'p_due_date': dueDate == null ? null : isoDate(dueDate),
          'p_file_path': storagePath,
          'p_file_name': fileName,
          'p_file_size': size,
          'p_file_mime': mime,
        });
      } catch (_) {
        if (storagePath != null) {
          try {
            await _db.storage.from(_fileBucket).remove([storagePath]);
          } catch (e, st) {
            debugPrint('SchoolService.post cleanup failed: $e\n$st');
          }
        }
        rethrow;
      }
    } catch (e, st) {
      debugPrint('SchoolService.post failed: $e\n$st');
      throw _translate(e);
    }
  }

  Future<void> deletePost(String postId) async {
    try {
      final path =
          await _db.rpc('delete_classroom_post', params: {'p_post_id': postId});
      if (path is String && path.isNotEmpty) {
        try {
          await _db.storage.from(_fileBucket).remove([path]);
        } catch (e, st) {
          debugPrint('SchoolService.deletePost file cleanup failed: $e\n$st');
        }
      }
    } catch (e, st) {
      debugPrint('SchoolService.deletePost failed: $e\n$st');
      throw _translate(e);
    }
  }

  /// A one-hour link to open a classroom file.
  Future<String> fileLink(String filePath) async {
    try {
      return await _db.storage
          .from(_fileBucket)
          .createSignedUrl(filePath, 3600);
    } catch (e, st) {
      debugPrint('SchoolService.fileLink failed: $e\n$st');
      throw _translate(e);
    }
  }
}
