// lib/view/profile/post_service_screen.dart
//
// Opened from the Service managers screen. Anyone can offer a service -
// no store needed. provider_id is users.id (UserModel.id), which is what
// RLS checks.
//
// Photos are optional (up to 4), converted to resized JPEGs before upload.
// Pops with `true` once the service is posted.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/location_service.dart';
import '../../services/store_service.dart';
import '../../services/talent_posting_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/profile/talent_form_widgets.dart';

class PostServiceScreen extends StatefulWidget {
  const PostServiceScreen({super.key, required this.userId});

  /// users.id of the signed-in user.
  final String userId;

  @override
  State<PostServiceScreen> createState() => _PostServiceScreenState();
}

class _PostServiceScreenState extends State<PostServiceScreen> {
  static const _maxPhotos = 4;

  final _formKey = GlobalKey<FormState>();
  final _titleCon = TextEditingController();
  final _descCon = TextEditingController();
  final _priceCon = TextEditingController();
  final _picker = ImagePicker();

  String? _categoryId;
  String? _cityName;
  String _priceType = 'fixed';
  bool _isRemote = false;
  final List<File> _photos = [];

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
    _priceCon.dispose();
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
      debugPrint('PostServiceScreen: loading form data failed: $e\n$st');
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

  Future<void> _pickPhoto() async {
    if (_photos.length >= _maxPhotos) return;
    try {
      // Resizing and JPEG conversion happen at upload time.
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked != null && mounted) {
        setState(() => _photos.add(File(picked.path)));
      }
    } catch (e, st) {
      debugPrint('PostServiceScreen: picking a photo failed: $e\n$st');
      if (mounted) {
        showTalentSnack(context, "Couldn't open your photos.", isError: true);
      }
    }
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
        'Choose a city, or mark the service as remote.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await TalentPostingService.instance.postService(
        providerId: widget.userId,
        categoryId: _categoryId!,
        title: _titleCon.text,
        description: _descCon.text,
        priceType: _priceType,
        price: _priceType == 'negotiable' ? null : _parseAmount(_priceCon.text),
        isRemote: _isRemote,
        location: _cityName,
        photos: List<File>.from(_photos),
        lat: _lat,
        lng: _lng,
      );

      if (!mounted) return;
      showTalentSnack(context, 'Service posted.');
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
        title: const Text('Offer a service', style: PMTextStyles.headline2),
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
            label: 'Service details',
            child: Column(
              children: [
                TalentTextField(
                  controller: _titleCon,
                  label: 'Service title',
                  hint: 'e.g. Wedding photography',
                  maxLength: 80,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Service title is required'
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
                  hint: 'What do you offer, and what makes you a good choice?',
                  maxLines: 5,
                  maxLength: 1000,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Description is required'
                      : null,
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'Photos (optional)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < _photos.length; i++)
                      _PhotoTile(
                        file: _photos[i],
                        onRemove: () => setState(() => _photos.removeAt(i)),
                      ),
                    if (_photos.length < _maxPhotos)
                      _AddPhotoTile(onTap: _pickPhoto),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Up to 4 photos of your work.',
                  style: TextStyle(fontSize: 12, color: PMColors.textSecondary),
                ),
              ],
            ),
          ),
          TalentFormSection(
            label: 'Price (UGX)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TalentChoiceChips(
                  options: kPriceTypes,
                  selected: _priceType,
                  onSelected: (v) => setState(() => _priceType = v),
                ),
                if (_priceType != 'negotiable') ...[
                  const SizedBox(height: 16),
                  TalentTextField(
                    controller: _priceCon,
                    label: 'Price',
                    hint: '50000',
                    maxLength: 12,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) =>
                        _parseAmount(v ?? '') == null ? 'Enter a price' : null,
                  ),
                ],
              ],
            ),
          ),
          TalentFormSection(
            label: 'Location',
            child: Column(
              children: [
                TalentSwitchRow(
                  label: 'I can do this remotely',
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
          const SizedBox(height: 32),
          TalentSubmitButton(
            label: 'Post service',
            submitting: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  PHOTO TILES
// ─────────────────────────────────────────

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.file, required this.onRemove});

  final File file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(file, fit: BoxFit.cover, cacheWidth: 200),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          color: PMColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PMColors.divider, width: 0.8),
        ),
        child: const Icon(
          Icons.add_photo_alternate_outlined,
          color: PMColors.textSecondary,
        ),
      ),
    );
  }
}