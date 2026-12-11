// lib/view/profile/talent_profile_screen.dart
//
// "Open to work" profile, opened from the Careers screen.
//
// This profile IS the application: tapping Apply sends it to the employer,
// so nobody needs a CV. It also appears as a row under "People open to work"
// on the Talent tab while the switch is on.
//
//   Public (Talent tab):   name, profession, years, city, skills, summary
//   Private (employers you apply to only):  phone, email, age
//
// A CV file stays optional and is not built yet; see the last section.
//
// Pops with `true` after a save so the caller can refresh.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/user_model.dart';
import '../../services/store_service.dart';
import '../../services/talent_posting_service.dart';
import '../../services/talent_profile_service.dart';
import '../../services/talent_service.dart' show openToWorkProvider;
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/profile/talent_form_widgets.dart';

/// Where a contact detail comes from.
enum _Source { account, other, skip }

class TalentProfileScreen extends StatefulWidget {
  const TalentProfileScreen({super.key, required this.user});

  final UserModel user;

  @override
  State<TalentProfileScreen> createState() => _TalentProfileScreenState();
}

class _TalentProfileScreenState extends State<TalentProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCon = TextEditingController();
  final _ageCon = TextEditingController();
  final _professionCon = TextEditingController();
  final _yearsCon = TextEditingController();
  final _skillCon = TextEditingController();
  final _summaryCon = TextEditingController();
  final _phoneCon = TextEditingController();
  final _emailCon = TextEditingController();

  String? _categoryId;
  String? _cityName;
  bool _openToWork = true;
  List<String> _skills = [];

  String? _accountPhone; // +256..., null when the account has none
  String? _accountEmail;
  _Source _phoneSource = _Source.other;
  _Source _emailSource = _Source.other;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _cities = [];

  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _nameCon,
      _ageCon,
      _professionCon,
      _yearsCon,
      _skillCon,
      _summaryCon,
      _phoneCon,
      _emailCon,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final service = TalentProfileService.instance;
      final results = await Future.wait([
        TalentPostingService.instance.fetchTalentCategories(),
        StoreService.instance.fetchActiveCities(),
        service.fetchMine(widget.user.id),
        service.fetchAccountPhone(widget.user.id),
      ]);
      if (!mounted) return;
      final categories = results[0] as List<Map<String, dynamic>>;
      final cities = results[1] as List<Map<String, dynamic>>;
      final mine = results[2] as MyTalentProfile?;
      final rawAccountPhone = results[3] as String?;

      final accountPhone = rawAccountPhone == null
          ? null
          : TalentProfileService.normalizePhone(rawAccountPhone);
      final accountEmail = service.accountEmail;

      String? matchCity(String? name) {
        if (name == null) return null;
        for (final c in cities) {
          if ((c['name'] as String).toLowerCase() == name.toLowerCase()) {
            return c['name'] as String;
          }
        }
        return null;
      }

      setState(() {
        _categories = categories;
        _cities = cities;
        _accountPhone = accountPhone;
        _accountEmail = accountEmail;
        _nameCon.text = (mine?.fullName.isNotEmpty ?? false)
            ? mine!.fullName
            : widget.user.fullName;
        _cityName = matchCity(mine?.city) ?? matchCity(widget.user.city);

        if (mine != null) {
          _professionCon.text = mine.profession;
          _summaryCon.text = mine.summary;
          _yearsCon.text = mine.experienceYears?.toString() ?? '';
          _ageCon.text = mine.age?.toString() ?? '';
          _skills = [...mine.skills];
          _openToWork = mine.openToWork;
          _categoryId = categories.any((c) => c['id'] == mine.categoryId)
              ? mine.categoryId
              : null;

          if (mine.phone == null) {
            _phoneSource = _Source.skip;
          } else if (mine.phone == accountPhone) {
            _phoneSource = _Source.account;
          } else {
            _phoneSource = _Source.other;
            _phoneCon.text = mine.phone!;
          }
          if (mine.email == null) {
            _emailSource = _Source.skip;
          } else if (mine.email!.toLowerCase() == accountEmail?.toLowerCase()) {
            _emailSource = _Source.account;
          } else {
            _emailSource = _Source.other;
            _emailCon.text = mine.email!;
          }
        } else {
          // First time: offer the account's own details, phone first.
          _phoneSource =
              accountPhone != null ? _Source.account : _Source.other;
          _emailSource = _Source.skip;
        }
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('TalentProfileScreen: load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _addSkill() {
    final updated = TalentProfileService.addSkill(_skills, _skillCon.text);
    setState(() {
      _skills = updated;
      _skillCon.clear();
    });
  }

  /// The phone to store, or null for "don't share". A typed number has
  /// already passed the field's validator by the time this runs.
  String? _resolvePhone() => switch (_phoneSource) {
        _Source.account => _accountPhone,
        _Source.other => TalentProfileService.normalizePhone(_phoneCon.text),
        _Source.skip => null,
      };

  String? _resolveEmail() => switch (_emailSource) {
        _Source.account => _accountEmail,
        _Source.other => _emailCon.text.trim(),
        _Source.skip => null,
      };

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_cityName == null) {
      showTalentSnack(context, 'Select your city.', isError: true);
      return;
    }

    final phone = _resolvePhone();
    final email = _resolveEmail();
    if (phone == null && email == null) {
      showTalentSnack(
        context,
        'Add a phone number or an email so employers can reach you.',
        isError: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await TalentProfileService.instance.save(
        userId: widget.user.id,
        fullName: _nameCon.text,
        profession: _professionCon.text,
        experienceYears: int.parse(_yearsCon.text.trim()),
        city: _cityName!,
        skills: _skills,
        summary: _summaryCon.text,
        openToWork: _openToWork,
        categoryId: _categoryId,
        phone: phone,
        email: email,
        age: int.tryParse(_ageCon.text.trim()),
      );
      if (!mounted) return;
      ProviderScope.containerOf(context, listen: false)
          .invalidate(openToWorkProvider);
      showTalentSnack(
        context,
        _openToWork ? 'Saved. You are visible on the Talent tab.' : 'Saved.',
      );
      Navigator.pop(context, true);
    } on TalentProfileException catch (e) {
      if (!mounted) return;
      showTalentSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('Open to work', style: PMTextStyles.headline2),
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.orange),
      );
    }
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Couldn't load your profile. Check your connection.",
                textAlign: TextAlign.center,
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
              const SizedBox(height: PMSpacing.md),
              PMOrangeButton(label: 'Try Again', onTap: _load),
            ],
          ),
        ),
      );
    }

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          TalentFormSection(
            label: 'Visibility',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TalentSwitchRow(
                  label: 'Show me under "People open to work"',
                  value: _openToWork,
                  onChanged: (v) => setState(() => _openToWork = v),
                ),
                const SizedBox(height: 6),
                Text(
                  'This profile is also what employers receive when you '
                  'apply for a job. No CV needed.',
                  style: PMTextStyles.caption.copyWith(
                    color: PMColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'About you',
            child: Column(
              children: [
                TalentTextField(
                  controller: _nameCon,
                  label: 'Full name',
                  hint: 'e.g. Brian Kayiwa',
                  maxLength: 80,
                  validator: (v) => (v?.trim().length ?? 0) < 2
                      ? 'Enter your full name'
                      : null,
                ),
                const SizedBox(height: 16),
                TalentDropdown(
                  label: 'City',
                  hint: 'Select a city',
                  value: _cityName,
                  items: [
                    for (final c in _cities)
                      DropdownMenuItem<String>(
                        value: c['name'] as String,
                        child: Text(c['name'] as String),
                      ),
                  ],
                  onChanged: (v) => setState(() => _cityName = v),
                ),
                const SizedBox(height: 16),
                TalentTextField(
                  controller: _ageCon,
                  label: 'Age (optional)',
                  hint: '27',
                  maxLength: 2,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return null;
                    final n = int.tryParse(t);
                    if (n == null || n < 16 || n > 80) {
                      return 'Enter an age from 16 to 80';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'What you do',
            child: Column(
              children: [
                TalentTextField(
                  controller: _professionCon,
                  label: 'Profession',
                  hint: 'e.g. Mechanic, Housekeeping supervisor',
                  maxLength: 80,
                  validator: (v) => (v?.trim().length ?? 0) < 2
                      ? 'Enter what you do'
                      : null,
                ),
                const SizedBox(height: 16),
                TalentDropdown(
                  label: 'Category (optional)',
                  hint: 'Select a category',
                  value: _categoryId,
                  items: [
                    for (final c in _categories)
                      DropdownMenuItem<String>(
                        value: c['id'] as String,
                        child: Text(c['name'] as String),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                const SizedBox(height: 16),
                TalentTextField(
                  controller: _yearsCon,
                  label: 'Experience',
                  hint: '5',
                  suffixText: 'years',
                  maxLength: 2,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null) return 'Enter your years of experience';
                    if (n > 60) return 'Enter a number up to 60';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TalentTextField(
                  controller: _summaryCon,
                  label: 'Describe what you can do',
                  hint: 'e.g. I fix cars and motorbikes. I worked in a garage '
                      'in Kampala for 5 years.',
                  maxLines: 4,
                  maxLength: 300,
                  validator: (v) => (v?.trim().length ?? 0) < 10
                      ? 'Write a short description (at least 10 letters)'
                      : null,
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'Skills (optional)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TalentTextField(
                        controller: _skillCon,
                        label: 'Add a skill',
                        hint: 'e.g. Welding',
                        maxLength: TalentProfileService.maxSkillLength,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addSkill(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(top: 26),
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed:
                              _skills.length >= TalentProfileService.maxSkills
                                  ? null
                                  : _addSkill,
                          child: const Text('Add'),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_skills.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final skill in _skills)
                        Chip(
                          label: Text(skill),
                          onDeleted: () =>
                              setState(() => _skills.remove(skill)),
                          backgroundColor:
                              PMColors.orange.withValues(alpha: 0.10),
                          side: BorderSide.none,
                          labelStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${_skills.length} of ${TalentProfileService.maxSkills}',
                  style: PMTextStyles.caption.copyWith(
                    color: PMColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'How employers reach you',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add at least one. Only employers you apply to can see '
                  'these. They are not shown on the Talent tab.',
                  style: PMTextStyles.caption.copyWith(
                    color: PMColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                _contactBlock(
                  title: 'Phone',
                  accountLabel: _accountPhone == null
                      ? null
                      : 'Use ${TalentProfileService.formatPhone(_accountPhone!)}',
                  otherLabel: 'Use another number',
                  source: _phoneSource,
                  onSource: (v) => setState(() => _phoneSource = v),
                  controller: _phoneCon,
                  hint: '0771 234 567',
                  keyboardType: TextInputType.phone,
                  validator: (v) =>
                      TalentProfileService.normalizePhone(v ?? '') == null
                          ? 'Enter a Ugandan number, e.g. 0771 234 567'
                          : null,
                ),
                const SizedBox(height: 18),
                _contactBlock(
                  title: 'Email',
                  accountLabel:
                      _accountEmail == null ? null : 'Use $_accountEmail',
                  otherLabel: 'Use another email',
                  source: _emailSource,
                  onSource: (v) => setState(() => _emailSource = v),
                  controller: _emailCon,
                  hint: 'name@example.com',
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => TalentProfileService.isValidEmail(v ?? '')
                      ? null
                      : 'Enter a valid email',
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'CV (optional)',
            child: Row(
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 22,
                  color: PMColors.textTertiary,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Adding a CV file is coming soon. You do not need one: '
                    'your profile above is what employers get.',
                    style: PMTextStyles.caption.copyWith(
                      color: PMColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: PMSpacing.lg),
          TalentSubmitButton(
            label: 'Save profile',
            submitting: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }

  /// One contact method: use the account's own, type another, or skip.
  Widget _contactBlock({
    required String title,
    required String? accountLabel,
    required String otherLabel,
    required _Source source,
    required ValueChanged<_Source> onSource,
    required TextEditingController controller,
    required String hint,
    required TextInputType keyboardType,
    required String? Function(String?) validator,
  }) {
    final options = <String, String>{
      if (accountLabel != null) _Source.account.name: accountLabel,
      _Source.other.name: otherLabel,
      _Source.skip.name: "Don't share",
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        TalentChoiceChips(
          options: options,
          selected: source.name,
          onSelected: (v) =>
              onSource(_Source.values.firstWhere((s) => s.name == v)),
        ),
        if (source == _Source.other) ...[
          const SizedBox(height: 12),
          TalentTextField(
            controller: controller,
            label: otherLabel,
            hint: hint,
            keyboardType: keyboardType,
            maxLength: 120,
            validator: validator,
          ),
        ],
      ],
    );
  }
}
