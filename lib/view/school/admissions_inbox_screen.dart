// lib/view/school/admissions_inbox_screen.dart
//
// The school's list of registrations ("Register a child" requests).
//
//   Waiting     Accept (choose the class, the child gets an ID) or Decline
//               (with an optional reason the parent can read)
//   Answered    accepted ones show the child's ID; declined ones the reason
//
// Accepting creates the child on the roll. The parent sees the ID on the
// school's page straight away, and the school can read it out too.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/school_models.dart';
import '../../services/school_service.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';
import '../../models/directory_models.dart';

class AdmissionsInboxScreen extends ConsumerStatefulWidget {
  const AdmissionsInboxScreen({super.key, required this.storeId});

  final String storeId;

  @override
  ConsumerState<AdmissionsInboxScreen> createState() =>
      _AdmissionsInboxScreenState();
}

class _AdmissionsInboxScreenState extends ConsumerState<AdmissionsInboxScreen> {
  List<SchoolAdmission>? _items;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await SchoolService.instance.fetchAdmissions(widget.storeId);
      if (!mounted) return;
      setState(() {
        _items = rows;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone.replaceAll(' ', ''));
    if (!await launchUrl(uri) && mounted) {
      schoolSnack(context, "Couldn't open the phone app.");
    }
  }

  Future<void> _accept(SchoolAdmission a) async {
    final controller = TextEditingController(text: a.classWanted);
    final classLabel = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (ctx) {
        final p = TalentPalette.of(ctx);
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Accept ${a.childName}',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'They get an ID straight away. Which class are they joining?',
                  style: TextStyle(fontSize: 14, color: p.textSecond),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  maxLength: 40,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  decoration:
                      schoolInput(context, 'Class', hint: 'e.g. P.4 or S.1'),
                ),
                const SizedBox(height: 8),
                SchoolButton(
                  label: 'Accept',
                  onPressed: () =>
                      Navigator.of(ctx).pop(controller.text.trim()),
                ),
              ],
            ),
          ),
        );
      },
    );
    // The sheet is still animating out here, so the controller is left for
    // the garbage collector rather than disposed under its TextField.
    if (classLabel == null) return;
    await _review(a, approve: true, classLabel: classLabel);
  }

  Future<void> _decline(SchoolAdmission a) async {
    final controller = TextEditingController();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (ctx) {
        final p = TalentPalette.of(ctx);
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Decline ${a.childName}',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'The parent sees your reason, so keep it kind and short.',
                  style: TextStyle(fontSize: 14, color: p.textSecond),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  maxLength: 200,
                  maxLines: 2,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: schoolInput(
                    context,
                    'Reason (optional)',
                    hint: 'e.g. That class is full this term',
                  ),
                ),
                const SizedBox(height: 8),
                SchoolButton(
                  label: 'Decline',
                  outlined: true,
                  onPressed: () =>
                      Navigator.of(ctx).pop(controller.text.trim()),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (reason == null) return;
    await _review(a, approve: false, reason: reason);
  }

  Future<void> _review(
    SchoolAdmission a, {
    required bool approve,
    String classLabel = '',
    String reason = '',
  }) async {
    if (_busy.contains(a.id)) return;
    setState(() => _busy.add(a.id));
    try {
      final code = await SchoolService.instance.reviewAdmission(
        a.id,
        approve: approve,
        classLabel: classLabel,
        reason: reason,
      );
      ref.invalidate(pendingAdmissionsProvider(widget.storeId));
      await _load();
      if (!mounted) return;
      if (approve && code != null) {
        await _showCode(a, code);
      } else {
        schoolSnack(context, 'Declined.');
      }
    } catch (e) {
      if (mounted) schoolSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy.remove(a.id));
    }
  }

  Future<void> _showCode(SchoolAdmission a, String code) {
    return showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = TalentPalette.of(ctx);
        return AlertDialog(
          backgroundColor: p.background,
          title: Text(
            '${a.childName} is in',
            style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "This is ${a.childName}'s ID. The parent can see it on your "
                'school page; you can read it out too.',
                style:
                    TextStyle(fontSize: 14, height: 1.4, color: p.textSecond),
              ),
              const SizedBox(height: 14),
              SchoolCodeChip(code),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Done', style: TextStyle(color: p.accent)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final items = _items;

    Widget body;
    if (_error != null && items == null) {
      body =
          SchoolMessage(text: _error!, actionLabel: 'Retry', onAction: _load);
    } else if (items == null) {
      body = Center(child: CircularProgressIndicator(color: p.accent));
    } else if (items.isEmpty) {
      body = const SchoolMessage(
        text: 'No registrations yet. When a parent registers a child at your '
            'school, it shows up here.',
      );
    } else {
      final waiting =
          items.where((a) => a.status == AdmissionStatus.pending).toList();
      final answered =
          items.where((a) => a.status != AdmissionStatus.pending).toList();
      body = RefreshIndicator(
        color: p.accent,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            if (waiting.isNotEmpty) _header(p, 'Waiting (${waiting.length})'),
            for (final a in waiting) _card(p, a),
            if (answered.isNotEmpty) _header(p, 'Answered'),
            for (final a in answered) _card(p, a),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(context, 'Registrations'),
      body: SafeArea(child: body),
    );
  }

  Widget _header(TalentPalette p, String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
          ),
        ),
      );

  Widget _card(TalentPalette p, SchoolAdmission a) {
    final pending = a.status == AdmissionStatus.pending;
    final busy = _busy.contains(a.id);
    final meta = [
      a.level.label,
      if (a.classWanted.isNotEmpty) a.classWanted,
      if (a.dateOfBirth != null) 'Born ${schoolDate(a.dateOfBirth!)}',
    ].join('  ·  ');

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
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
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
              if (!pending)
                SchoolTag(
                  a.status == AdmissionStatus.approved
                      ? 'Accepted'
                      : 'Declined',
                  good: a.status == AdmissionStatus.approved,
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(meta, style: TextStyle(fontSize: 13, color: p.textSecond)),
          if (a.previousSchool.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Previous school: ${a.previousSchool}',
                style: TextStyle(fontSize: 13, color: p.textSecond),
              ),
            ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => _call(a.guardianPhone),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.call_outlined, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${a.guardianName}  ·  ${a.guardianPhone}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (a.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                a.note,
                style:
                    TextStyle(fontSize: 14, height: 1.4, color: p.textPrimary),
              ),
            ),
          if (a.status == AdmissionStatus.approved && a.studentCode != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SchoolCodeChip(a.studentCode!),
              ),
            ),
          if (a.status == AdmissionStatus.declined &&
              a.declineReason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Reason: ${a.declineReason}',
                style: TextStyle(fontSize: 13, color: p.textSecond),
              ),
            ),
          if (pending)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: SchoolButton(
                      label: 'Accept',
                      busy: busy,
                      onPressed: busy ? null : () => _accept(a),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SchoolButton(
                      label: 'Decline',
                      outlined: true,
                      onPressed: busy ? null : () => _decline(a),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
