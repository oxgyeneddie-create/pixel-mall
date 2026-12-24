// lib/view/profile/post_job_screen.dart
//
// Opened from the Career screen. Anyone can post a job - no store needed.
// poster_id is users.id (UserModel.id), which is what RLS checks.
//
// Pops with `true` once the job is posted.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/location_service.dart';
import '../../services/store_service.dart';
import '../../services/talent_posting_service.dart';
import '../../services/talent_service.dart' show careersProvider;
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/profile/talent_form_widgets.dart';

class PostJobScreen extends StatefulWidget {
  const PostJobScreen({super.key, required this.userId});

  /// users.id of the signed-in user.
  final String userId;

  @override
  State<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends State<PostJobScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCon = TextEditingController();
  final _descCon = TextEditingController();
  final _reqCon = TextEditingController();
  final _minCon = TextEditingController();
  final _maxCon = TextEditingController();

  String? _categoryId;
  String? _cityName;
  String _jobType = 'full_time';
  bool _isRemote = false;

  // GPS snapshot captured silently; stays null if denied. Never blocks posting.
  double? _lat;
  double? _lng;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _cities = [];

  bool _dataLoading = true;
  bool _dataFailed = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _captureLocationSilently();
  }

  @override
  void dispose() {
    _titleCon.dispose();
    _descCon.dispose();
    _reqCon.dispose();
    _minCon.dispose();
    _maxCon.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _dataLoading = true;
      _dataFailed = false;
    });
    try {
      final results = await Future.wait([
        TalentPostingService.instance.fetchTalentCategories(),
        StoreService.instance.fetchActiveCities(),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = results[0];
        _cities = results[1];
        _dataLoading = false;
      });
    } catch (e, st) {
      debugPrint('PostJobScreen: loading form data failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _dataLoading = false;
        _dataFailed = true;
      });
    }
  }

  Future<void> _captureLocationSilently() async {
    final result = await LocationService.instance.getCurrentSnapshot();
    if (!mounted || !result.isSuccess) return;
    setState(() {
      _lat = result.position!.latitude;
      _lng = result.position!.longitude;
    });
  }

  int? _parseAmount(String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    return digits.isEmpty ? null : int.parse(digits);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    if (_categoryId == null) {
      showTalentSnack(context, 'Please choose a category.', isError: true);
      return;
    }
    if (!_isRemote && _cityName == null) {
      showTalentSnack(
        context,
        'Choose a city, or mark the job as remote.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await TalentPostingService.instance.postJob(
        posterId: widget.userId,
        categoryId: _categoryId!,
        title: _titleCon.text,
        description: _descCon.text,
        requirements: _reqCon.text,
        jobType: _jobType,
        isRemote: _isRemote,
        location: _cityName,
        budgetMin: _parseAmount(_minCon.text),
        budgetMax: _parseAmount(_maxCon.text),
        lat: _lat,
        lng: _lng,
      );

      if (!mounted) return;
      // The Talent tab caches its Careers row; refresh it so the new job shows.
      ProviderScope.containerOf(context, listen: false)
          .invalidate(careersProvider);
      showTalentSnack(context, 'Job posted.');
      Navigator.pop(context, true);
    } on TalentPostingException catch (e) {
      if (!mounted) return;
      showTalentSnack(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('Post a job', style: PMTextStyles.headline2),
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_dataLoading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.orange),
      );
    }
    if (_dataFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Couldn't load the form. Check your connection.",
                textAlign: TextAlign.center,
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
              const SizedBox(height: PMSpacing.md),
              PMOrangeButton(label: 'Try Again', onTap: _loadData),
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
            label: 'Job details',
            child: Column(
              children: [
                TalentTextField(
                  controller: _titleCon,
                  label: 'Job title',
                  hint: 'e.g. Front desk receptionist',
                  maxLength: 80,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Job title is required'
                      : null,
                ),
                const SizedBox(height: 16),
                TalentDropdown(
                  label: 'Category',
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
                  controller: _descCon,
                  label: 'Description',
                  hint: 'What will the person do?',
                  maxLines: 5,
                  maxLength: 1000,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Description is required'
                      : null,
                ),
                const SizedBox(height: 16),
                TalentTextField(
                  controller: _reqCon,
                  label: 'Requirements (optional)',
                  hint: 'Skills, experience, documents',
                  maxLines: 3,
                  maxLength: 500,
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'Job type',
            child: TalentChoiceChips(
              options: kJobTypes,
              selected: _jobType,
              onSelected: (v) => setState(() => _jobType = v),
            ),
          ),
          TalentFormSection(
            label: 'Location',
            child: Column(
              children: [
                TalentSwitchRow(
                  label: 'This job is remote',
                  value: _isRemote,
                  onChanged: (v) => setState(() => _isRemote = v),
                ),
                const SizedBox(height: 12),
                TalentDropdown(
                  label: _isRemote ? 'City (optional)' : 'City',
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
              ],
            ),
          ),
          TalentFormSection(
            label: 'Pay (UGX)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TalentTextField(
                        controller: _minCon,
                        label: 'Minimum',
                        hint: '300000',
                        maxLength: 12,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TalentTextField(
                        controller: _maxCon,
                        label: 'Maximum',
                        hint: '500000',
                        maxLength: 12,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        validator: (v) {
                          final max = _parseAmount(v ?? '');
                          final min = _parseAmount(_minCon.text);
                          if (max != null && min != null && max < min) {
                            return 'Must be at least the minimum';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Leave both blank if the pay is negotiable.',
                  style: TextStyle(fontSize: 12, color: PMColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          TalentSubmitButton(
            label: 'Post job',
            submitting: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
