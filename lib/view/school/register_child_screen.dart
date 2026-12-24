// lib/view/school/register_child_screen.dart
//
// A parent registers a child at a school. The school then accepts or
// declines it from its Registrations list; on accept the child gets an ID
// that the parent sees on the school's page.
//
// The wording follows the level: "pupil" for nursery and primary, "student"
// for everything older. Levels offered are the ones the school ticked in its
// School details (all levels if it ticked none).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/directory_models.dart';
import '../../models/school_models.dart';
import '../../models/store_model.dart';
import '../../services/school_service.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';

class RegisterChildScreen extends ConsumerStatefulWidget {
  const RegisterChildScreen({
    super.key,
    required this.store,
    required this.levels,
  });

  final StoreModel store;
  final List<SchoolLevel> levels;

  @override
  ConsumerState<RegisterChildScreen> createState() =>
      _RegisterChildScreenState();
}

class _RegisterChildScreenState extends ConsumerState<RegisterChildScreen> {
  final _formKey = GlobalKey<FormState>();
  final _child = TextEditingController();
  final _classWanted = TextEditingController();
  final _previous = TextEditingController();
  final _guardian = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();

  late final List<SchoolLevel> _levels =
      widget.levels.isEmpty ? SchoolLevel.values : widget.levels;
  late SchoolLevel _level = _levels.first;
  DateTime? _dob;
  bool _dobMissing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    _child.dispose();
    _classWanted.dispose();
    _previous.dispose();
    _guardian.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Fills the parent's own name and phone from their account. Quietly does
  /// nothing if it cannot.
  Future<void> _prefill() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final row = await Supabase.instance.client
          .from('users')
          .select('display_name, username, phone')
          .eq('auth_id', uid)
          .maybeSingle();
      if (row == null || !mounted) return;
      final name =
          ((row['display_name'] as String?)?.trim().isNotEmpty ?? false)
              ? (row['display_name'] as String).trim()
              : ((row['username'] as String?) ?? '').trim();
      final phone = ((row['phone'] as String?) ?? '').trim();
      if (_guardian.text.isEmpty && name.isNotEmpty) _guardian.text = name;
      if (_phone.text.isEmpty && phone.isNotEmpty) _phone.text = phone;
    } catch (_) {
      // The parent can type them.
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    final valid = _formKey.currentState?.validate() ?? false;
    setState(() => _dobMissing = _dob == null);
    if (!valid || _dob == null) return;

    setState(() => _saving = true);
    try {
      await SchoolService.instance.submitAdmission(
        storeId: widget.store.id,
        childName: _child.text.trim(),
        dateOfBirth: _dob!,
        level: _level,
        classWanted: _classWanted.text.trim(),
        previousSchool: _previous.text.trim(),
        guardianName: _guardian.text.trim(),
        guardianPhone: _phone.text.trim(),
        note: _note.text.trim(),
      );
      ref.invalidate(myAdmissionsProvider(widget.store.id));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      schoolSnack(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final word = learnerWord(_level);
    final cap = learnerWord(_level, capital: true);
    final now = DateTime.now();

    Widget gap([double h = 14]) => SizedBox(height: h);

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(context, 'Register a child'),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              Text(
                'Register at ${widget.store.name}. The school will review it '
                "and, if it accepts, give your $word an ID.",
                style:
                    TextStyle(fontSize: 14, height: 1.4, color: p.textSecond),
              ),
              gap(20),
              Text(
                'Level',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.textSecond,
                ),
              ),
              gap(8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in _levels)
                    ChoiceChip(
                      label: Text(l.label),
                      selected: _level == l,
                      onSelected:
                          _saving ? null : (_) => setState(() => _level = l),
                      selectedColor: p.accent,
                      backgroundColor: p.surface,
                      side:
                          BorderSide(color: _level == l ? p.accent : p.border),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _level == l ? p.onAccent : p.textPrimary,
                      ),
                      showCheckmark: false,
                    ),
                ],
              ),
              gap(20),
              TextFormField(
                controller: _child,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: schoolInput(context, "$cap's full name"),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? "Enter the $word's full name."
                    : null,
              ),
              gap(),
              SchoolDateField(
                label: 'Date of birth',
                value: _dob,
                firstDate: DateTime(1990),
                lastDate: now,
                onPick: (d) => setState(() {
                  _dob = d;
                  _dobMissing = false;
                }),
              ),
              if (_dobMissing)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 12),
                  child: Text(
                    'Choose the date of birth.',
                    style: TextStyle(fontSize: 12, color: Colors.red.shade400),
                  ),
                ),
              gap(),
              TextFormField(
                controller: _classWanted,
                enabled: !_saving,
                maxLength: 40,
                textCapitalization: TextCapitalization.characters,
                decoration: schoolInput(
                  context,
                  'Class applying for (optional)',
                  hint: 'e.g. P.4 or S.1',
                ),
              ),
              TextFormField(
                controller: _previous,
                enabled: !_saving,
                maxLength: 120,
                textCapitalization: TextCapitalization.words,
                decoration: schoolInput(context, 'Previous school (optional)'),
              ),
              gap(10),
              Text(
                'Parent or guardian',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              gap(10),
              TextFormField(
                controller: _guardian,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: schoolInput(context, 'Your name'),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Enter your name.'
                    : null,
              ),
              gap(),
              TextFormField(
                controller: _phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: schoolInput(
                  context,
                  'Phone the school can call',
                  hint: 'e.g. 0772 123 456',
                ),
                validator: (v) {
                  final digits = (v ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
                  return digits.length < 7 ? 'Enter a phone number.' : null;
                },
              ),
              gap(),
              TextFormField(
                controller: _note,
                enabled: !_saving,
                maxLength: 300,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: schoolInput(
                  context,
                  'Anything the school should know (optional)',
                ),
              ),
              gap(16),
              SchoolButton(
                label: 'Send registration',
                busy: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
