// lib/widgets/school/school_panel.dart
//
// The school block on the page of an Education centre (other kinds of centre
// get an empty box).
//
//   Everyone   motto, about the school, photos, agenda
//   Parents    Register a child and their registrations (with the child's ID
//              once accepted)
//   The school School page (edit), Registrations (red dot while some wait),
//              Pupils and students
//
// Classroom rows show only while kClassroomsEnabled is true.
//
// All of it loads with a handful of small queries when the page opens.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/directory_models.dart';
import '../../models/school_models.dart';
import '../../models/store_model.dart';
import '../../services/directory_service.dart';
import '../../services/school_service.dart';
import '../../utils/directory_kind.dart';
import '../../view/school/admissions_inbox_screen.dart';
import '../../view/school/classroom_screen.dart';
import '../../view/school/classrooms_screen.dart';
import '../../view/school/enter_classroom_screen.dart';
import '../../view/school/register_child_screen.dart';
import '../../view/school/school_profile_editor_screen.dart';
import '../../view/school/school_roster_screen.dart';
import '../store/image_viewer.dart';
import '../talent/talent_cards.dart';
import 'school_widgets.dart';

class SchoolPanel extends ConsumerWidget {
  const SchoolPanel({super.key, required this.store, required this.isOwn});

  final StoreModel store;
  final bool isOwn;

  bool _signedIn() => Supabase.instance.client.auth.currentUser != null;

  Future<void> _go(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (directoryKindFor(store.categoryName) != DirectoryKind.education) {
      return const SizedBox.shrink();
    }

    final p = TalentPalette.of(context);
    final profile = ref.watch(schoolProfileProvider(store.id)).valueOrNull ??
        SchoolProfile.empty;
    final levels = EducationDetails.fromServiceDetails(
      ref.watch(centreDetailsProvider(store.id)).valueOrNull,
    ).ordered;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (profile.motto.isNotEmpty) _motto(p, profile.motto),
          if (profile.about.isNotEmpty) ...[
            _title(p, 'About the school'),
            Text(
              profile.about,
              style:
                  TextStyle(fontSize: 15, height: 1.45, color: p.textPrimary),
            ),
          ],
          if (profile.gallery.isNotEmpty) ...[
            _title(p, 'Photos'),
            _gallery(context, p, profile.gallery),
          ],
          if (profile.agenda.isNotEmpty) ...[
            _title(p, 'Agenda'),
            for (final a in profile.agenda) _agendaRow(p, a),
          ],
          const SizedBox(height: 8),
          Divider(height: 1, thickness: 1, color: p.border),
          if (isOwn)
            ..._owner(context, ref, p, profile)
          else
            ..._parent(context, ref, p, levels),
        ],
      ),
    );
  }

  // ── Everyone ──────────────────────────────────────────────────

  Widget _title(TalentPalette p, String text) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      );

  Widget _motto(TalentPalette p, String motto) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Container(width: 3, height: 30, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                motto,
                style: TextStyle(
                  fontSize: 17,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  color: p.textPrimary,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _gallery(BuildContext context, TalentPalette p, List<String> urls) {
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final tag = 'school-photo-${store.id}-$i';
          return GestureDetector(
            onTap: () => showImageViewer(
              context,
              imageUrl: urls[i],
              heroTag: tag,
            ),
            child: Hero(
              tag: tag,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    imageUrl: urls[i],
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(color: p.border),
                    errorWidget: (_, __, ___) => Container(
                      color: p.border,
                      child: Icon(Icons.broken_image_outlined,
                          color: p.textSecond),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _agendaRow(TalentPalette p, AgendaItem a) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              a.date.isEmpty ? '' : a.date,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.accent,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                if (a.note.isNotEmpty)
                  Text(
                    a.note,
                    style: TextStyle(fontSize: 13, color: p.textSecond),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Parents and children ──────────────────────────────────────

  List<Widget> _parent(
    BuildContext context,
    WidgetRef ref,
    TalentPalette p,
    List<SchoolLevel> levels,
  ) {
    final admissions =
        ref.watch(myAdmissionsProvider(store.id)).valueOrNull ?? const [];
    final rooms =
        ref.watch(myClassroomsProvider(store.id)).valueOrNull ?? const [];

    return [
      SchoolRow(
        icon: Icons.how_to_reg_outlined,
        title: 'Register a child',
        subtitle: 'Apply for a place at this school',
        onTap: () async {
          if (!_signedIn()) {
            schoolSnack(context, 'Sign in to register a child.');
            return;
          }
          final sent = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => RegisterChildScreen(store: store, levels: levels),
            ),
          );
          if (sent == true && context.mounted) {
            schoolSnack(context, 'Sent. The school will review it.');
          }
        },
      ),
      if (kClassroomsEnabled) ...[
        Divider(height: 1, thickness: 1, color: p.border),
        SchoolRow(
          icon: Icons.meeting_room_outlined,
          title: 'Enter classroom',
          subtitle: 'With your ID and the classroom password',
          onTap: () async {
            if (!_signedIn()) {
              schoolSnack(context, 'Sign in to enter a classroom.');
              return;
            }
            await _go(context, EnterClassroomScreen(store: store));
            ref.invalidate(myClassroomsProvider(store.id));
          },
        ),
        if (rooms.isNotEmpty) ...[
          _title(p, 'Your classrooms'),
          for (final r in rooms)
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.border)),
              ),
              child: SchoolRow(
                icon: Icons.groups_2_outlined,
                title: r.name,
                subtitle: r.levelLabel.isEmpty ? null : r.levelLabel,
                onTap: () =>
                    _go(context, ClassroomScreen(room: r, isSchool: false)),
              ),
            ),
        ],
      ],
      if (admissions.isNotEmpty) ...[
        _title(p, 'Your registrations'),
        for (final a in admissions) _admissionRow(context, ref, p, a),
      ],
    ];
  }

  Widget _admissionRow(
    BuildContext context,
    WidgetRef ref,
    TalentPalette p,
    SchoolAdmission a,
  ) {
    final pending = a.status == AdmissionStatus.pending;
    final approved = a.status == AdmissionStatus.approved;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  a.childName,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              SchoolTag(a.status.label, good: approved),
            ],
          ),
          if (approved && a.studentCode != null) ...[
            const SizedBox(height: 10),
            Text(
              kClassroomsEnabled
                  ? "${a.childName}'s ID. Keep it safe: they need it to enter a classroom."
                  : "${a.childName}'s ID. Keep it safe for school records.",
              style: TextStyle(fontSize: 13, height: 1.4, color: p.textSecond),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SchoolCodeChip(a.studentCode!),
            ),
          ],
          if (a.status == AdmissionStatus.declined &&
              a.declineReason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                a.declineReason,
                style: TextStyle(fontSize: 13, color: p.textSecond),
              ),
            ),
          if (pending)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  try {
                    await SchoolService.instance.withdrawAdmission(a.id);
                    ref.invalidate(myAdmissionsProvider(store.id));
                  } catch (e) {
                    if (context.mounted) schoolSnack(context, e.toString());
                  }
                },
                child: Text(
                  'Withdraw',
                  style: TextStyle(
                      fontWeight: FontWeight.w600, color: p.textSecond),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── The school ────────────────────────────────────────────────

  List<Widget> _owner(
    BuildContext context,
    WidgetRef ref,
    TalentPalette p,
    SchoolProfile profile,
  ) {
    final waiting =
        ref.watch(pendingAdmissionsProvider(store.id)).valueOrNull ?? 0;

    Widget rule() => Divider(height: 1, thickness: 1, color: p.border);

    return [
      SchoolRow(
        icon: Icons.edit_outlined,
        title: 'School page',
        subtitle: 'Motto, about, photos and agenda',
        onTap: () async {
          // Read the latest copy so the editor never starts from stale text.
          final fresh =
              await ref.refresh(schoolProfileProvider(store.id).future);
          if (!context.mounted) return;
          await _go(
            context,
            SchoolProfileEditorScreen(storeId: store.id, initial: fresh),
          );
        },
      ),
      rule(),
      SchoolRow(
        icon: Icons.how_to_reg_outlined,
        title: 'Registrations',
        subtitle: waiting == 0
            ? 'Parents who applied for a place'
            : '$waiting waiting for your answer',
        dot: waiting > 0,
        onTap: () async {
          await _go(context, AdmissionsInboxScreen(storeId: store.id));
          ref.invalidate(pendingAdmissionsProvider(store.id));
        },
      ),
      rule(),
      SchoolRow(
        icon: Icons.badge_outlined,
        title: 'Pupils and students',
        subtitle: 'The roll, with each child\'s ID',
        onTap: () => _go(context, SchoolRosterScreen(storeId: store.id)),
      ),
      if (kClassroomsEnabled) ...[
        rule(),
        SchoolRow(
          icon: Icons.groups_2_outlined,
          title: 'Classrooms',
          subtitle: 'Homework, notes and results for each class',
          onTap: () => _go(context, ClassroomsScreen(storeId: store.id)),
        ),
      ],
    ];
  }
}
