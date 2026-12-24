// lib/view/school/enter_classroom_screen.dart
//
// A child (or their parent) enters a classroom: pick the classroom, type the
// child's ID, type the classroom's password. Both are checked on the server;
// after three wrong tries in a row the form says so, and after eight in
// fifteen minutes the server refuses for a while.
//
// Entering once is enough: the school's page then lists the room under
// "Your classrooms" and opens it directly.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/school_models.dart';
import '../../models/store_model.dart';
import '../../services/school_service.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';
import 'classroom_screen.dart';

class EnterClassroomScreen extends ConsumerStatefulWidget {
  const EnterClassroomScreen({super.key, required this.store});

  final StoreModel store;

  @override
  ConsumerState<EnterClassroomScreen> createState() =>
      _EnterClassroomScreenState();
}

class _EnterClassroomScreenState extends ConsumerState<EnterClassroomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();

  List<Classroom>? _rooms;
  String? _error;
  Classroom? _room;
  bool _show = false;
  bool _entering = false;
  int _misses = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rooms =
          await SchoolService.instance.fetchClassrooms(widget.store.id);
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _error = null;
        if (rooms.length == 1) _room = rooms.first;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _enter() async {
    if (_entering) return;
    if (_room == null) {
      schoolSnack(context, 'Choose a classroom first.');
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _entering = true);
    try {
      final welcome = await SchoolService.instance.enterClassroom(
        classroomId: _room!.id,
        studentCode: _code.text.trim(),
        password: _password.text,
      );
      ref.invalidate(myClassroomsProvider(widget.store.id));
      if (!mounted) return;
      schoolSnack(context, welcome);
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ClassroomScreen(room: _room!, isSchool: false),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _entering = false;
        _misses++;
      });
      schoolSnack(context, e.toString());
    }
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
        text: 'This school has not opened any classrooms yet. Check again '
            'soon.',
      );
    } else {
      body = Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Text(
              'Enter the classroom with your ID and the classroom password '
              'from ${widget.store.name}.',
              style: TextStyle(fontSize: 14, height: 1.4, color: p.textSecond),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<Classroom>(
              value: _room,
              isExpanded: true,
              decoration: schoolInput(context, 'Classroom'),
              dropdownColor: p.surface,
              items: [
                for (final r in rooms)
                  DropdownMenuItem(
                    value: r,
                    child: Text(
                      r.levelLabel.isEmpty
                          ? r.name
                          : '${r.name}  ·  ${r.levelLabel}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _entering ? null : (r) => setState(() => _room = r),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _code,
              enabled: !_entering,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              decoration: schoolInput(context, 'Pupil or student ID',
                  hint: 'e.g. KING-0427'),
              validator: (v) =>
                  (v == null || v.trim().length < 4) ? 'Enter the ID.' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              enabled: !_entering,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: schoolInput(
                context,
                'Classroom password',
                suffix: IconButton(
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Enter the password.' : null,
              onFieldSubmitted: (_) => _enter(),
            ),
            if (_misses >= 3)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Still not working? Ask the school for the ID and the '
                  'password again.',
                  style:
                      TextStyle(fontSize: 13, height: 1.4, color: p.textSecond),
                ),
              ),
            const SizedBox(height: 20),
            SchoolButton(
                label: 'Enter classroom', busy: _entering, onPressed: _enter),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(context, 'Enter classroom'),
      body: SafeArea(child: body),
    );
  }
}
