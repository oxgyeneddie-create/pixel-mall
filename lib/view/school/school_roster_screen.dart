// lib/view/school/school_roster_screen.dart
//
// The school's roll: every child, their class and their ID.
//
//   Add child      for children already at the school (parents who register
//                  through the app are added when the school accepts them)
//   Tap a child    call the guardian, change the class, release the ID from
//                  the account that claimed it (lost phone), or mark the
//                  child as left (they lose access to every classroom)
//
// One query loads the roll; search filters it on the phone.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/school_models.dart';
import '../../services/school_service.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';

class SchoolRosterScreen extends StatefulWidget {
  const SchoolRosterScreen({super.key, required this.storeId});

  final String storeId;

  @override
  State<SchoolRosterScreen> createState() => _SchoolRosterScreenState();
}

class _SchoolRosterScreenState extends State<SchoolRosterScreen> {
  final _search = TextEditingController();
  List<SchoolStudent>? _students;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await SchoolService.instance.fetchRoster(widget.storeId);
      if (!mounted) return;
      setState(() {
        _students = rows;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _add() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) => _AddChildSheet(storeId: widget.storeId),
    );
    if (code == null) return;
    await _load();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = TalentPalette.of(ctx);
        return AlertDialog(
          backgroundColor: p.background,
          title: Text(
            'Child added',
            style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kClassroomsEnabled
                    ? 'Give this ID to the child or their parent. They use it, '
                        "with the classroom's password, to enter a classroom."
                    : 'Give this ID to the child or their parent to keep.',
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

  Future<void> _open(SchoolStudent s) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) => _StudentSheet(student: s),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final students = _students;
    final query = _search.text.trim().toLowerCase();

    Widget body;
    if (_error != null && students == null) {
      body =
          SchoolMessage(text: _error!, actionLabel: 'Retry', onAction: _load);
    } else if (students == null) {
      body = Center(child: CircularProgressIndicator(color: p.accent));
    } else if (students.isEmpty) {
      body = const SchoolMessage(
        text: 'No children yet. Add the ones already at your school, or '
            'accept registrations from parents.',
      );
    } else {
      final shown = [
        for (final s in students)
          if (query.isEmpty ||
              s.fullName.toLowerCase().contains(query) ||
              s.code.toLowerCase().contains(query) ||
              s.classLabel.toLowerCase().contains(query))
            s,
      ];
      body = RefreshIndicator(
        color: p.accent,
        onRefresh: _load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
          itemCount: shown.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${students.where((s) => s.active).length} on the roll',
                  style: TextStyle(fontSize: 13, color: p.textSecond),
                ),
              );
            }
            return _row(p, shown[i - 1]);
          },
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(context, 'Pupils and students'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add child'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: schoolInput(
                  context,
                  'Search',
                  hint: 'Name, ID or class',
                  suffix: _search.text.isEmpty
                      ? const Icon(Icons.search)
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _row(TalentPalette p, SchoolStudent s) {
    final sub = [
      if (s.classLabel.isNotEmpty) s.classLabel,
      s.code,
    ].join('  ·  ');
    return InkWell(
      onTap: () => _open(s),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.fullName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: s.active ? p.textPrimary : p.textSecond,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(sub,
                      style: TextStyle(fontSize: 13, color: p.textSecond)),
                ],
              ),
            ),
            if (!s.active)
              const SchoolTag('Left')
            else if (s.claimed)
              const SchoolTag('Joined', good: true),
          ],
        ),
      ),
    );
  }
}

// ── Add child ───────────────────────────────────────────────────

class _AddChildSheet extends StatefulWidget {
  const _AddChildSheet({required this.storeId});

  final String storeId;

  @override
  State<_AddChildSheet> createState() => _AddChildSheetState();
}

class _AddChildSheetState extends State<_AddChildSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _class = TextEditingController();
  final _guardian = TextEditingController();
  final _phone = TextEditingController();
  DateTime? _dob;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _class.dispose();
    _guardian.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final code = await SchoolService.instance.addStudent(
        storeId: widget.storeId,
        fullName: _name.text.trim(),
        dateOfBirth: _dob,
        classLabel: _class.text.trim(),
        guardianName: _guardian.text.trim(),
        guardianPhone: _phone.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(code);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      schoolSnack(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add child',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: schoolInput(context, 'Full name'),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Enter the full name.'
                    : null,
              ),
              const SizedBox(height: 14),
              SchoolDateField(
                label: 'Date of birth (optional)',
                value: _dob,
                firstDate: DateTime(1990),
                lastDate: DateTime.now(),
                onPick: (d) => setState(() => _dob = d),
                onClear: () => setState(() => _dob = null),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _class,
                enabled: !_saving,
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                decoration:
                    schoolInput(context, 'Class', hint: 'e.g. P.4 or S.2'),
              ),
              TextFormField(
                controller: _guardian,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration:
                    schoolInput(context, 'Parent or guardian (optional)'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: schoolInput(context, 'Guardian phone (optional)'),
              ),
              const SizedBox(height: 16),
              SchoolButton(
                  label: 'Add and get ID', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

// ── One child ───────────────────────────────────────────────────

class _StudentSheet extends StatefulWidget {
  const _StudentSheet({required this.student});

  final SchoolStudent student;

  @override
  State<_StudentSheet> createState() => _StudentSheetState();
}

class _StudentSheetState extends State<_StudentSheet> {
  late final TextEditingController _class =
      TextEditingController(text: widget.student.classLabel);
  bool _busy = false;

  @override
  void dispose() {
    _class.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      schoolSnack(context, done);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      schoolSnack(context, e.toString());
    }
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = TalentPalette.of(ctx);
        return AlertDialog(
          backgroundColor: p.background,
          title: Text(title, style: TextStyle(color: p.textPrimary)),
          content: Text(message, style: TextStyle(color: p.textSecond)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: TextStyle(color: p.textSecond)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(action, style: TextStyle(color: p.accent)),
            ),
          ],
        );
      },
    );
    return ok == true;
  }

  Future<void> _call() async {
    final phone = widget.student.guardianPhone.replaceAll(' ', '');
    if (phone.isEmpty) return;
    if (!await launchUrl(Uri(scheme: 'tel', path: phone)) && mounted) {
      schoolSnack(context, "Couldn't open the phone app.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final s = widget.student;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.fullName,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Align(
                alignment: Alignment.centerLeft, child: SchoolCodeChip(s.code)),
            const SizedBox(height: 8),
            Text(
              [
                if (s.dateOfBirth != null) 'Born ${schoolDate(s.dateOfBirth!)}',
                if (!s.active)
                  'Left the school'
                else if (kClassroomsEnabled && s.claimed)
                  'Has entered a classroom'
                else if (kClassroomsEnabled)
                  'Has not entered a classroom yet',
              ].join('  ·  '),
              style: TextStyle(fontSize: 13, color: p.textSecond),
            ),
            if (s.guardianName.isNotEmpty || s.guardianPhone.isNotEmpty) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: s.guardianPhone.isEmpty ? null : _call,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.call_outlined, size: 18, color: p.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            if (s.guardianName.isNotEmpty) s.guardianName,
                            if (s.guardianPhone.isNotEmpty) s.guardianPhone,
                          ].join('  ·  '),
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
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _class,
              enabled: !_busy,
              maxLength: 40,
              textCapitalization: TextCapitalization.characters,
              decoration: schoolInput(context, 'Class'),
            ),
            const SizedBox(height: 4),
            SchoolButton(
              label: 'Save class',
              busy: _busy,
              onPressed: () => _run(
                () => SchoolService.instance.setStudent(
                  s.id,
                  classLabel: _class.text.trim(),
                  active: s.active,
                ),
                'Saved.',
              ),
            ),
            if (kClassroomsEnabled && s.active && s.claimed) ...[
              const SizedBox(height: 10),
              SchoolButton(
                label: 'Release ID',
                outlined: true,
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await _confirm(
                          'Release this ID?',
                          '${s.fullName} will leave their classrooms and must '
                              'enter again, from any account. Use this for a '
                              'lost phone or a wrong account.',
                          'Release',
                        );
                        if (ok) {
                          await _run(
                            () => SchoolService.instance.releaseCode(s.id),
                            'ID released.',
                          );
                        }
                      },
              ),
            ],
            const SizedBox(height: 10),
            SchoolButton(
              label: s.active ? 'Mark as left' : 'Return to the roll',
              outlined: true,
              onPressed: _busy
                  ? null
                  : () async {
                      if (s.active) {
                        final ok = await _confirm(
                          'Mark as left?',
                          kClassroomsEnabled
                              ? '${s.fullName} loses access to every classroom. '
                                  'You can return them to the roll later.'
                              : 'You can return ${s.fullName} to the roll later.',
                          'Mark as left',
                        );
                        if (!ok) return;
                      }
                      await _run(
                        () => SchoolService.instance.setStudent(
                          s.id,
                          classLabel: _class.text.trim(),
                          active: !s.active,
                        ),
                        s.active ? 'Marked as left.' : 'Back on the roll.',
                      );
                    },
            ),
          ],
        ),
      ),
    );
  }
}
