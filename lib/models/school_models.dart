// lib/models/school_models.dart
//
// Models for the Education infrastructure (sql/education.sql).
//
//   SchoolProfile     motto, about, agenda, photos and the school's code
//   SchoolAdmission   a parent's "Register a child" request
//   SchoolStudent     a child on the school's roll, with their ID
//   Classroom         a class group (S3, P5 ...)
//   ClassroomPost     homework, notes, results, research or a notice
//
// Dates are kept as DateTime at local midnight; schoolDate() writes them as
// "5 Mar 2026" without needing the intl package.

import 'package:flutter/material.dart';

import 'directory_models.dart';

class SchoolException implements Exception {
  const SchoolException(this.message);
  final String message;

  @override
  String toString() => message;
}

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String schoolDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// "2026-03-05" for the database.
String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime? _parseDate(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  return DateTime(parsed.year, parsed.month, parsed.day);
}

DateTime _parseStamp(Object? raw) =>
    (raw is String ? DateTime.tryParse(raw)?.toLocal() : null) ??
    DateTime.now();

/// Nursery and primary children are pupils; everyone older is a student.
String learnerWord(SchoolLevel level, {bool capital = false}) {
  final word = (level == SchoolLevel.nursery || level == SchoolLevel.primary)
      ? 'pupil'
      : 'student';
  return capital ? '${word[0].toUpperCase()}${word.substring(1)}' : word;
}

SchoolLevel? _levelFrom(Object? raw) {
  for (final l in SchoolLevel.values) {
    if (l.value == raw) return l;
  }
  return null;
}

// ── Profile ─────────────────────────────────────────────────────

class AgendaItem {
  const AgendaItem({required this.title, this.date = '', this.note = ''});

  final String title;

  /// Free text ("Mon 12 Jan", "Term 1, week 3"): schools write dates their
  /// own way.
  final String date;
  final String note;

  factory AgendaItem.fromJson(Object? raw) {
    if (raw is! Map) return const AgendaItem(title: '');
    return AgendaItem(
      title: (raw['title'] as String?)?.trim() ?? '',
      date: (raw['date'] as String?)?.trim() ?? '',
      note: (raw['note'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title.trim(),
        'date': date.trim(),
        'note': note.trim(),
      };
}

class SchoolProfile {
  const SchoolProfile({
    this.schoolCode,
    this.motto = '',
    this.about = '',
    this.agenda = const [],
    this.gallery = const [],
  });

  static const SchoolProfile empty = SchoolProfile();

  final String? schoolCode;
  final String motto;
  final String about;
  final List<AgendaItem> agenda;
  final List<String> gallery;

  bool get isEmpty =>
      motto.isEmpty && about.isEmpty && agenda.isEmpty && gallery.isEmpty;

  factory SchoolProfile.fromMap(Map<String, dynamic> map) {
    final agenda = map['agenda'];
    final gallery = map['gallery'];
    return SchoolProfile(
      schoolCode: map['school_code'] as String?,
      motto: (map['motto'] as String?)?.trim() ?? '',
      about: (map['about'] as String?)?.trim() ?? '',
      agenda: agenda is List
          ? [
              for (final a in agenda)
                if (AgendaItem.fromJson(a).title.isNotEmpty)
                  AgendaItem.fromJson(a),
            ]
          : const [],
      gallery: gallery is List
          ? [
              for (final g in gallery)
                if (g is String && g.isNotEmpty) g
            ]
          : const [],
    );
  }
}

// ── Admissions ──────────────────────────────────────────────────

enum AdmissionStatus { pending, approved, declined, withdrawn }

extension AdmissionStatusX on AdmissionStatus {
  String get label => switch (this) {
        AdmissionStatus.pending => 'Waiting for the school',
        AdmissionStatus.approved => 'Accepted',
        AdmissionStatus.declined => 'Not accepted',
        AdmissionStatus.withdrawn => 'Withdrawn',
      };

  static AdmissionStatus parse(Object? raw) {
    for (final s in AdmissionStatus.values) {
      if (s.name == raw) return s;
    }
    return AdmissionStatus.pending;
  }
}

class SchoolAdmission {
  const SchoolAdmission({
    required this.id,
    required this.storeId,
    required this.childName,
    required this.dateOfBirth,
    required this.level,
    required this.classWanted,
    required this.previousSchool,
    required this.guardianName,
    required this.guardianPhone,
    required this.note,
    required this.status,
    required this.studentCode,
    required this.declineReason,
    required this.createdAt,
  });

  final String id;
  final String storeId;
  final String childName;
  final DateTime? dateOfBirth;
  final SchoolLevel level;
  final String classWanted;
  final String previousSchool;
  final String guardianName;
  final String guardianPhone;
  final String note;
  final AdmissionStatus status;

  /// Set once the school accepted: the ID the child enters classrooms with.
  final String? studentCode;
  final String declineReason;
  final DateTime createdAt;

  /// "pupil" or "student", for the wording on screen.
  String get learner => learnerWord(level);

  factory SchoolAdmission.fromMap(Map<String, dynamic> m) => SchoolAdmission(
        id: m['id'] as String,
        storeId: m['store_id'] as String,
        childName: (m['child_name'] as String?) ?? '',
        dateOfBirth: _parseDate(m['date_of_birth']),
        level: _levelFrom(m['level']) ?? SchoolLevel.primary,
        classWanted: (m['class_wanted'] as String?) ?? '',
        previousSchool: (m['previous_school'] as String?) ?? '',
        guardianName: (m['guardian_name'] as String?) ?? '',
        guardianPhone: (m['guardian_phone'] as String?) ?? '',
        note: (m['note'] as String?) ?? '',
        status: AdmissionStatusX.parse(m['status']),
        studentCode: m['student_code'] as String?,
        declineReason: (m['decline_reason'] as String?) ?? '',
        createdAt: _parseStamp(m['created_at']),
      );
}

// ── Roll ────────────────────────────────────────────────────────

class SchoolStudent {
  const SchoolStudent({
    required this.id,
    required this.storeId,
    required this.code,
    required this.fullName,
    required this.dateOfBirth,
    required this.classLabel,
    required this.guardianName,
    required this.guardianPhone,
    required this.claimed,
    required this.active,
  });

  final String id;
  final String storeId;

  /// The child's ID, e.g. KING-0427.
  final String code;
  final String fullName;
  final DateTime? dateOfBirth;
  final String classLabel;
  final String guardianName;
  final String guardianPhone;

  /// True once an account has entered a classroom with this ID.
  final bool claimed;
  final bool active;

  factory SchoolStudent.fromMap(Map<String, dynamic> m) => SchoolStudent(
        id: m['id'] as String,
        storeId: m['store_id'] as String,
        code: (m['student_code'] as String?) ?? '',
        fullName: (m['full_name'] as String?) ?? '',
        dateOfBirth: _parseDate(m['date_of_birth']),
        classLabel: (m['class_label'] as String?) ?? '',
        guardianName: (m['guardian_name'] as String?) ?? '',
        guardianPhone: (m['guardian_phone'] as String?) ?? '',
        claimed: m['user_id'] != null,
        active: m['status'] != 'left',
      );
}

// ── Classrooms ──────────────────────────────────────────────────

class Classroom {
  const Classroom({
    required this.id,
    required this.storeId,
    required this.name,
    required this.levelLabel,
  });

  final String id;
  final String storeId;
  final String name;
  final String levelLabel;

  factory Classroom.fromMap(Map<String, dynamic> m) => Classroom(
        id: m['id'] as String,
        storeId: m['store_id'] as String,
        name: (m['name'] as String?) ?? '',
        levelLabel: (m['level_label'] as String?) ?? '',
      );
}

/// A child in a room, as the school sees the member list.
class ClassroomMember {
  const ClassroomMember({
    required this.studentId,
    required this.fullName,
    required this.code,
  });

  final String studentId;
  final String fullName;
  final String code;
}

enum PostKind { announcement, homework, notes, results, research }

extension PostKindX on PostKind {
  String get value => name;

  String get label => switch (this) {
        PostKind.announcement => 'Notice',
        PostKind.homework => 'Homework',
        PostKind.notes => 'Notes',
        PostKind.results => 'Results',
        PostKind.research => 'Research',
      };

  IconData get icon => switch (this) {
        PostKind.announcement => Icons.campaign_outlined,
        PostKind.homework => Icons.edit_note_outlined,
        PostKind.notes => Icons.menu_book_outlined,
        PostKind.results => Icons.fact_check_outlined,
        PostKind.research => Icons.science_outlined,
      };

  static PostKind parse(Object? raw) {
    for (final k in PostKind.values) {
      if (k.value == raw) return k;
    }
    return PostKind.announcement;
  }
}

class ClassroomPost {
  const ClassroomPost({
    required this.id,
    required this.classroomId,
    required this.kind,
    required this.title,
    required this.body,
    required this.dueDate,
    required this.filePath,
    required this.fileName,
    required this.fileSize,
    required this.createdAt,
  });

  final String id;
  final String classroomId;
  final PostKind kind;
  final String title;
  final String body;
  final DateTime? dueDate;
  final String? filePath;
  final String fileName;
  final int fileSize;
  final DateTime createdAt;

  bool get hasFile => filePath != null && filePath!.isNotEmpty;

  /// "2.4 MB", "310 KB".
  String get sizeLabel {
    if (fileSize <= 0) return '';
    if (fileSize >= 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(fileSize / 1024).ceil()} KB';
  }

  factory ClassroomPost.fromMap(Map<String, dynamic> m) => ClassroomPost(
        id: m['id'] as String,
        classroomId: m['classroom_id'] as String,
        kind: PostKindX.parse(m['kind']),
        title: (m['title'] as String?) ?? '',
        body: (m['body'] as String?) ?? '',
        dueDate: _parseDate(m['due_date']),
        filePath: m['file_path'] as String?,
        fileName: (m['file_name'] as String?) ?? '',
        fileSize: (m['file_size'] as num?)?.toInt() ?? 0,
        createdAt: _parseStamp(m['created_at']),
      );
}
