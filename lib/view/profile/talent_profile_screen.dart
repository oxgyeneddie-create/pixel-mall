// lib/view/profile/talent_profile_screen.dart
//
// "Open to work" profile editor, opened from the Careers screen.
// What someone fills in here appears as a row under "People open to work"
// on the Talent tab, while the switch is on. The CV file is separate and
// is not shown publicly.
//
// Pops with `true` after a save so the caller can refresh.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/store_service.dart';
import '../../services/talent_posting_service.dart';
import '../../services/talent_profile_service.dart';
import '../../services/talent_service.dart' show openToWorkProvider;
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/profile/talent_form_widgets.dart';

class TalentProfileScreen extends StatefulWidget {
  const TalentProfileScreen({
    super.key,
    required this.userId,
    this.defaultCity = '',
  });

  /// users.id of the signed-in user.
  final String userId;

  /// Pre-selected city for a first-time profile.
  final String defaultCity;

  @override
  State<TalentProfileScreen> createState() => _TalentProfileScreenState();
}

class _TalentProfileScreenState extends State<TalentProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _professionCon = TextEditingController();
  final _yearsCon = TextEditingController();
  final _skillsCon = TextEditingController();
  final _summaryCon = TextEditingController();

  String? _categoryId;
  String? _cityName;
  bool _openToWork = true;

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
    _professionCon.dispose();
    _yearsCon.dispose();
    _skillsCon.dispose();
    _summaryCon.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await Future.wait([
        TalentPostingService.instance.fetchTalentCategories(),
        StoreService.instance.fetchActiveCities(),
        TalentProfileService.instance.fetchMine(widget.userId),
      ]);
      if (!mounted) return;
      final categories = results[0] as List<Map<String, dynamic>>;
      final cities = results[1] as List<Map<String, dynamic>>;
      final mine = results[2] as Map<String, dynamic>?;

      String? cityName;
      final saved = (mine?['location'] ?? widget.defaultCity).toString();
      for (final c in cities) {
        if ((c['name'] as String).toLowerCase() == saved.toLowerCase()) {
          cityName = c['name'] as String;
        }
      }

      final categoryId = mine?['category_id'] as String?;
      setState(() {
        _categories = categories;
        _cities = cities;
        _cityName = cityName;
        _categoryId = categories.any((c) => c['id'] == categoryId)
            ? categoryId
            : null;
        if (mine != null) {
          _professionCon.text = (mine['profession'] ?? '').toString();
          _summaryCon.text = (mine['summary'] ?? '').toString();
          final years = mine['experience_years'];
          _yearsCon.text = years == null ? '' : years.toString();
          _skillsCon.text = [
            for (final s in (mine['skills'] as List? ?? const [])) s.toString(),
          ].join(', ');
          _openToWork = mine['open_to_work'] != false;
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

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await TalentProfileService.instance.save(
        userId: widget.userId,
        profession: _professionCon.text,
        categoryId: _categoryId,
        skills: TalentProfileService.parseSkills(_skillsCon.text),
        summary: _summaryCon.text,
        location: _cityName,
        experienceYears: int.tryParse(_yearsCon.text.trim()),
        openToWork: _openToWork,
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
                  'Employers and customers can see your name, photo and the '
                  'details below, and message you. Your CV stays private.',
                  style: PMTextStyles.caption.copyWith(
                    color: PMColors.textSecondary,
                  ),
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
                  hint: 'e.g. Housekeeping supervisor, Mechanic',
                  maxLength: 80,
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return 'Profession is required';
                    if (t.length < 2) return 'Use at least 2 letters';
                    return null;
                  },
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
                  label: 'Years of experience (optional)',
                  hint: '5',
                  maxLength: 2,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'Where',
            child: TalentDropdown(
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
          ),
          TalentFormSection(
            label: 'About you',
            child: Column(
              children: [
                TalentTextField(
                  controller: _skillsCon,
                  label: 'Skills (optional)',
                  hint: 'Cleaning, Laundry, Guest service',
                  maxLines: 2,
                  maxLength: 300,
                ),
                const SizedBox(height: 16),
                TalentTextField(
                  controller: _summaryCon,
                  label: 'Short summary (optional)',
                  hint: 'Where you have worked and what you are good at',
                  maxLines: 5,
                  maxLength: 600,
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
}
