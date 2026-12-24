// lib/view/school/classrooms_screen.dart
//
// The school's classrooms: S1, S2, P5, "Debate club" ... Each has a password
// the school sets. Tapping a room opens it, where the school posts homework,
// notes, results and notices, sees who joined, changes the password or
// deletes the room.
//
// The password is stored hashed, so it cannot be shown again: the school
// chooses it here once and can set a new one any time from inside the room.

import 'package:flutter/material.dart';

import '../../models/school_models.dart';
import '../../services/school_service.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';
import 'classroom_screen.dart';

class ClassroomsScreen extends StatefulWidget {
  const ClassroomsScreen({super.key, required this.storeId});

  final String storeId;

  @override
  State<ClassroomsScreen> createState() => _ClassroomsScreenState();
}

class _ClassroomsScreenState extends State<ClassroomsScreen> {
  List<Classroom>? _rooms;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rooms =
          await SchoolService.instance.fetchClassrooms(widget.storeId);
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _create() async {
    final made = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) => _CreateSheet(storeId: widget.storeId),
    );
    if (made == true) await _load();
  }

  Future<void> _open(Classroom room) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClassroomScreen(room: room, isSchool: true),
      ),
    );
    // The room may have been deleted.
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final rooms = _rooms;

    Widget body;
    if (_error != null && rooms == null) {
      body =
          SchoolMessage(text: _error!, actionLabel: 'Retry', onAction: _load);
    } else if (rooms == null) {
      body = Center(child: CircularProgressIndicator(color: p.accent));
    } else if (rooms.isEmpty) {
      body = const SchoolMessage(
        text: 'No classrooms yet. Make one for each class, set a password, '
            'and give the password to your pupils and students.',
      );
    } else {
      body = RefreshIndicator(
        color: p.accent,
        onRefresh: _load,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
          itemCount: rooms.length,
          itemBuilder: (context, i) {
            final r = rooms[i];
            return Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.border)),
              ),
              child: SchoolRow(
                icon: Icons.groups_2_outlined,
                title: r.name,
                subtitle: r.levelLabel.isEmpty ? null : r.levelLabel,
                onTap: () => _open(r),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(context, 'Classrooms'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        icon: const Icon(Icons.add),
        label: const Text('New classroom'),
      ),
      body: SafeArea(child: body),
    );
  }
}

class _CreateSheet extends StatefulWidget {
  const _CreateSheet({required this.storeId});

  final String storeId;

  @override
  State<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends State<_CreateSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _level = TextEditingController();
  final _password = TextEditingController();
  bool _show = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _level.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await SchoolService.instance.createClassroom(
        storeId: widget.storeId,
        name: _name.text.trim(),
        levelLabel: _level.text.trim(),
        password: _password.text,
      );
      if (mounted) Navigator.of(context).pop(true);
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
                'New classroom',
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
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                decoration:
                    schoolInput(context, 'Name', hint: 'e.g. S3 or P.5 Blue'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Give the classroom a name.'
                    : null,
              ),
              TextFormField(
                controller: _level,
                enabled: !_saving,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: schoolInput(
                  context,
                  'Level (optional)',
                  hint: 'e.g. Secondary, O-Level',
                ),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _password,
                enabled: !_saving,
                obscureText: !_show,
                maxLength: 40,
                autocorrect: false,
                enableSuggestions: false,
                decoration: schoolInput(
                  context,
                  'Classroom password',
                  hint: 'Pupils and students need this to enter',
                  suffix: IconButton(
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
                validator: (v) => (v == null || v.length < 4)
                    ? 'Use at least 4 characters.'
                    : null,
              ),
              const SizedBox(height: 4),
              Text(
                'Write the password down before you save: it cannot be shown '
                'again. You can set a new one any time.',
                style:
                    TextStyle(fontSize: 13, height: 1.4, color: p.textSecond),
              ),
              const SizedBox(height: 16),
              SchoolButton(
                  label: 'Create classroom', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
