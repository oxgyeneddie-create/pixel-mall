// lib/view/profile/edit_service_centre_screen.dart
//
// The owner's "Edit service centre" screen, opened from the service centre
// card on Profile. A service centre is a `stores` row with
// store_type = 'service', so this reuses StoreService (uploadImage,
// updateStore, deleteImage) and adds no new backend.
//
// Editable:   cover photo, logo, name, description, WhatsApp number,
//             address, map pin, whether the centre is visible, and for
//             Stays the property type and amenities.
//             Workshops have no cover photo, only the profile photo (logo).
// Read-only:  kind of service, city and centre number. The page style
//             depends on the kind, and the centre number is built from the
//             city, so neither can change after the centre is open.
//
// The centre is re-read on open, so a caller holding an old copy cannot show
// old values.
//
// Save order (keeps storage and the row consistent):
//   1. upload any newly picked images
//   2. one update of the row with everything that changed
//   3. on success, delete the replaced images (non-fatal)
//      on failure, delete the images just uploaded
//   4. Stays only: save type and amenities (service_details)
//
// Pops with true once something was saved, so Profile reloads.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/common/confirm_delete.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../services/location_service.dart';
import '../../services/stay_service.dart';
import '../../services/store_service.dart';
import '../../utils/pm_theme.dart';
import '../../utils/photo_crop.dart';
import '../../utils/service_kind.dart';
import '../../utils/workshop_kind.dart';

class EditServiceCentreScreen extends StatefulWidget {
  const EditServiceCentreScreen({super.key, required this.centre});

  /// The centre as Profile last loaded it.
  final StoreModel centre;

  @override
  State<EditServiceCentreScreen> createState() =>
      _EditServiceCentreScreenState();
}

class _EditServiceCentreScreenState extends State<EditServiceCentreScreen> {
  static const _coverBucket = 'store-covers';
  static const _logoBucket = 'store-logos';
  static const double _coverHeight = 200;
  static const double _logoSize = 88;

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCon;
  late final TextEditingController _descCon;
  late final TextEditingController _whatsappCon;
  late final TextEditingController _addressCon;
  final _videoCon = TextEditingController();

  late StoreModel _centre;

  /// A newly captured pin, not yet saved.
  double? _lat;
  double? _lng;
  bool _locating = false;

  /// Stays only. Null until loaded, so a failed load can never overwrite
  /// the saved details with blanks.
  StayDetails? _details;
  StayType? _stayType;
  Set<String> _amenities = {};
  bool _detailsFailed = false;
  bool _savedSomething = false;

  File? _coverFile;
  File? _logoFile;
  late bool _isActive;
  bool _saving = false;

  bool get _isWorkshop => isWorkshopCategory(_centre.categoryName);
  bool get _isStays =>
      serviceKindFor(_centre.categoryName) == ServiceKind.stays;

  @override
  void initState() {
    super.initState();
    _centre = widget.centre;
    _nameCon = TextEditingController(text: _centre.name);
    _descCon = TextEditingController(text: _centre.description);
    _whatsappCon = TextEditingController(text: _centre.whatsapp ?? '');
    _addressCon = TextEditingController(text: _centre.address ?? '');
    _isActive = _centre.isActive;
    for (final c in [_nameCon, _descCon, _whatsappCon, _addressCon]) {
      c.addListener(_refresh);
    }
    unawaited(_reload());
    if (_isStays) unawaited(_loadDetails());
  }

  /// Swaps in the latest row without touching anything already edited.
  Future<void> _reload() async {
    try {
      final fresh = await StoreService.instance.fetchStoreById(_centre.id);
      if (!mounted || _saving) return;
      void sync(TextEditingController c, String before, String after) {
        if (c.text == before) c.text = after;
      }

      sync(_nameCon, _centre.name, fresh.name);
      sync(_descCon, _centre.description, fresh.description);
      sync(_whatsappCon, _centre.whatsapp ?? '', fresh.whatsapp ?? '');
      sync(_addressCon, _centre.address ?? '', fresh.address ?? '');
      setState(() {
        if (_isActive == _centre.isActive) _isActive = fresh.isActive;
        _centre = fresh;
      });
    } catch (e, st) {
      debugPrint('EditServiceCentre: reload failed: $e\n$st');
      _snack("Couldn't refresh your details. Check your connection.",
          isError: true);
    }
  }

  Future<void> _loadDetails() async {
    setState(() => _detailsFailed = false);
    try {
      final d = await StayService.instance.fetchDetails(_centre.id);
      if (!mounted) return;
      setState(() {
        _details = d;
        _stayType = d.type;
        _amenities = {...d.amenities};
        _videoCon.text = d.video;
      });
    } catch (e, st) {
      debugPrint('EditServiceCentre: property details failed: $e\n$st');
      if (mounted) setState(() => _detailsFailed = true);
    }
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    final result = await LocationService.instance.getCurrentSnapshot(precise: true);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (result.isSuccess) {
        _lat = result.position!.latitude;
        _lng = result.position!.longitude;
      }
    });
    if (result.isSuccess) return;
    _snack(
      switch (result.status) {
        LocationStatus.serviceDisabled =>
          'Turn on location on your phone, then try again.',
        LocationStatus.permissionDeniedForever =>
          'Location is blocked. Allow it in your phone settings.',
        LocationStatus.permissionDenied => 'Location permission was declined.',
        _ => "Couldn't get your location. Please try again.",
      },
      isError: true,
    );
  }

  @override
  void dispose() {
    _nameCon.dispose();
    _descCon.dispose();
    _whatsappCon.dispose();
    _addressCon.dispose();
    _videoCon.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // ── Change tracking ───────────────────────────────────────────

  bool get _nameChanged => _nameCon.text.trim() != _centre.name;
  bool get _descChanged => _descCon.text.trim() != _centre.description;
  bool get _whatsappChanged =>
      _whatsappCon.text.trim() != (_centre.whatsapp ?? '').trim();
  bool get _activeChanged => _isActive != _centre.isActive;

  bool get _addressChanged =>
      _addressCon.text.trim() != (_centre.address ?? '').trim();
  bool get _pinChanged => _lat != null && _lng != null;
  bool get _detailsChanged {
    final d = _details;
    if (d == null) return false;
    return _stayType != d.type ||
        _videoCon.text.trim() != d.video ||
        !setEquals(_amenities, d.amenities.toSet());
  }

  bool get _rowDirty =>
      _nameChanged ||
      _descChanged ||
      _whatsappChanged ||
      _activeChanged ||
      _addressChanged ||
      _pinChanged ||
      _coverFile != null ||
      _logoFile != null;

  bool get _dirty => _rowDirty || _detailsChanged;

  // ── Image picking ─────────────────────────────────────────────

  Future<void> _pickCover() async {
    try {
      final x = await pickCropped(PhotoKind.cover);
      if (x != null && mounted) setState(() => _coverFile = File(x.path));
    } catch (e, st) {
      debugPrint('EditServiceCentre: cover pick failed: $e\n$st');
      _snack("Couldn't open your photos. Please try again.", isError: true);
    }
  }

  Future<void> _pickLogo() async {
    try {
      final x = await pickCropped(PhotoKind.logo);
      if (x != null && mounted) setState(() => _logoFile = File(x.path));
    } catch (e, st) {
      debugPrint('EditServiceCentre: logo pick failed: $e\n$st');
      _snack("Couldn't open your photos. Please try again.", isError: true);
    }
  }

  // ── Save ──────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final service = StoreService.instance;
    final messenger = ScaffoldMessenger.of(context);
    String? newCoverUrl;
    String? newLogoUrl;

    setState(() => _saving = true);
    if (_rowDirty) {
      try {
        if (_coverFile != null) {
          newCoverUrl = await service.uploadImage(
            storeId: _centre.id,
            bucket: _coverBucket,
            file: _coverFile!,
          );
        }
        if (_logoFile != null) {
          newLogoUrl = await service.uploadImage(
            storeId: _centre.id,
            bucket: _logoBucket,
            file: _logoFile!,
          );
        }

        final updated = await service.updateStore(
          storeId: _centre.id,
          name: _nameChanged ? _nameCon.text : null,
          description: _descChanged ? _descCon.text : null,
          whatsapp: _whatsappChanged ? _whatsappCon.text : null,
          location: _addressChanged ? _addressCon.text : null,
          lat: _lat,
          lng: _lng,
          coverUrl: newCoverUrl,
          logoUrl: newLogoUrl,
          isActive: _activeChanged ? _isActive : null,
        );

        // The row now points at the new images; the old files are garbage.
        // deleteImage never throws, so this cannot undo a successful save.
        if (newCoverUrl != null) {
          _removeReplaced(_coverBucket, _centre.coverUrl);
        }
        if (newLogoUrl != null) _removeReplaced(_logoBucket, _centre.logoUrl);

        _savedSomething = true;
        _centre = updated;
        _coverFile = null;
        _logoFile = null;
        _lat = null;
        _lng = null;
      } on StoreException catch (e, st) {
        debugPrint('EditServiceCentre: save failed: ${e.message}\n$st');
        await _discardUploads(newCoverUrl, newLogoUrl);
        if (mounted) setState(() => _saving = false);
        _snack(e.message, isError: true);
        return;
      } catch (e, st) {
        debugPrint('EditServiceCentre: save failed: $e\n$st');
        await _discardUploads(newCoverUrl, newLogoUrl);
        if (mounted) setState(() => _saving = false);
        _snack("Couldn't save your changes. Please try again.", isError: true);
        return;
      }
    }

    if (_detailsChanged) {
      try {
        await StayService.instance.saveDetails(
          _centre.id,
          StayDetails(
            type: _stayType,
            video: _videoCon.text.trim(),
            amenities: [
              for (final a in kStayAmenities)
                if (_amenities.contains(a)) a,
            ],
          ),
        );
        _savedSomething = true;
      } catch (e, st) {
        debugPrint('EditServiceCentre: property details not saved: $e\n$st');
        if (mounted) setState(() => _saving = false);
        _snack(
          "Property type and amenities weren't saved. Tap Save to retry.",
          isError: true,
        );
        return;
      }
    }

    if (!mounted) return;
    Navigator.pop(context, true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Service centre updated')));
  }

  /// Removes images uploaded by a save that then failed.
  Future<void> _discardUploads(String? coverUrl, String? logoUrl) async {
    final service = StoreService.instance;
    if (coverUrl != null) {
      await service.deleteImage(bucket: _coverBucket, publicUrl: coverUrl);
    }
    if (logoUrl != null) {
      await service.deleteImage(bucket: _logoBucket, publicUrl: logoUrl);
    }
  }

  void _removeReplaced(String bucket, String? oldUrl) {
    if (oldUrl == null || oldUrl.isEmpty) return;
    unawaited(
      StoreService.instance.deleteImage(bucket: bucket, publicUrl: oldUrl),
    );
  }

  // ── Leaving with unsaved changes ──────────────────────────────

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text("Your edits haven't been saved."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Discard',
              style: TextStyle(color: PMColors.error),
            ),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context, _savedSomething);
  }

  void _snack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? PMColors.error : null,
        ),
      );
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saving) return;
        _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: PMColors.background,
        bottomNavigationBar: _saveBar(),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.zero,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              _header(),
              SizedBox(
                height:
                    _isWorkshop ? PMSpacing.md : _logoSize / 2 + PMSpacing.md,
              ),
              _section(
                'Details',
                Column(
                  children: [
                    _field(
                      controller: _nameCon,
                      label: 'Centre name',
                      maxLength: 60,
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Centre name is required'
                          : null,
                    ),
                    const SizedBox(height: PMSpacing.md),
                    _field(
                      controller: _descCon,
                      label: 'Description',
                      maxLines: 4,
                      maxLength: 300,
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Description is required'
                          : null,
                    ),
                  ],
                ),
              ),
              _section(
                'Contact',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _field(
                      controller: _whatsappCon,
                      label: 'WhatsApp number',
                      keyboardType: TextInputType.phone,
                      validator: _validateWhatsapp,
                    ),
                    const SizedBox(height: PMSpacing.sm),
                    Text(
                      'Customers reach you on this number.',
                      style: PMTextStyles.caption,
                    ),
                  ],
                ),
              ),
              _section('Location', _locationFields()),
              if (_isStays) _section('Property', _propertyFields()),
              _section('Visibility', _visibilityRow()),
              _section('Fixed details', _fixedDetails()),
              TextButton.icon(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  if (await deleteProperty(context, _centre.id, _centre.name)) {
                    navigator.popUntil((r) => r.isFirst);
                  }
                },
                icon: const Icon(Icons.delete_outline, color: PMColors.error),
                label: const Text('Delete',
                    style: TextStyle(color: PMColors.error)),
              ),
              const SizedBox(height: PMSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }

  String? _validateWhatsapp(String? v) {
    if (v == null || v.trim().isEmpty) return 'WhatsApp number is required';
    final digits = v.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 9) return 'Enter a valid phone number';
    return null;
  }

  // ── Header: cover + overlapping logo ──────────────────────────

  Widget _header() {
    if (_isWorkshop) return _workshopHeader();
    final top = MediaQuery.of(context).padding.top;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: _saving ? null : _pickCover,
          child: SizedBox(
            height: _coverHeight + top,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _coverImage(),
                Container(color: Colors.black.withValues(alpha: 0.18)),
                Positioned(
                  right: PMSpacing.md,
                  bottom: PMSpacing.md,
                  child: const _Pill(
                    icon: Icons.photo_camera_outlined,
                    label: 'Change cover',
                  ),
                ),
              ],
            ),
          ),
        ),
        _backButton(top),
        Positioned(
          bottom: -_logoSize / 2,
          left: 0,
          right: 0,
          child: Center(child: _logoPicker()),
        ),
      ],
    );
  }

  Widget _backButton(double top) {
    return Positioned(
      top: top + PMSpacing.sm,
      left: PMSpacing.md - 4,
      child: GestureDetector(
        onTap: () => Navigator.maybePop(context),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.38),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.arrow_back_ios_new,
            color: Colors.white,
            size: 18,
          ),
        ),
      ),
    );
  }

  Widget _logoPicker() {
    return GestureDetector(
      onTap: _saving ? null : _pickLogo,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: _logoSize,
            height: _logoSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: PMColors.cardLight,
              border: Border.all(color: PMColors.cardLight, width: 3),
              boxShadow: PMShadows.avatar,
            ),
            child: ClipOval(child: _logoImage()),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: PMColors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: PMColors.background, width: 2),
              ),
              child: const Icon(
                Icons.edit,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Header for workshops: profile photo only, no cover ────────

  Widget _workshopHeader() {
    final top = MediaQuery.of(context).padding.top;
    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.only(top: top + PMSpacing.md),
          child: Center(child: _logoPicker()),
        ),
        _backButton(top),
      ],
    );
  }

  Widget _coverImage() {
    if (_coverFile != null) return Image.file(_coverFile!, fit: BoxFit.cover);
    if (_centre.hasCover) {
      return Image.network(
        _centre.coverUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _coverPlaceholder(),
      );
    }
    return _coverPlaceholder();
  }

  Widget _coverPlaceholder() => Container(color: const Color(0xFFD1D1D6));

  Widget _logoImage() {
    if (_logoFile != null) return Image.file(_logoFile!, fit: BoxFit.cover);
    if (_centre.hasLogo) {
      return Image.network(
        _centre.logoUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _logoPlaceholder(),
      );
    }
    return _logoPlaceholder();
  }

  Widget _logoPlaceholder() {
    final name = _centre.name.trim();
    return Container(
      color: PMColors.badgeGrey,
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: PMTextStyles.headline1.copyWith(color: PMColors.textSecondary),
      ),
    );
  }

  // ── Sections ──────────────────────────────────────────────────

  Widget _section(String label, Widget child) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.lg,
        PMSpacing.md,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: PMTextStyles.sectionHeader),
          const SizedBox(height: PMSpacing.sm + 2),
          child,
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    OutlineInputBorder border(Color color, [double width = 0.8]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(PMRadius.button),
          borderSide: BorderSide(color: color, width: width),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: PMTextStyles.bodyMedium.copyWith(fontSize: 13)),
        const SizedBox(height: PMSpacing.sm),
        TextFormField(
          controller: controller,
          enabled: !_saving,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          validator: validator,
          style: PMTextStyles.bodyRegular,
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: PMColors.cardLight,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: border(PMColors.divider),
            enabledBorder: border(PMColors.divider),
            disabledBorder: border(PMColors.divider),
            focusedBorder: border(PMColors.primary, 1.5),
            errorBorder: border(PMColors.error, 1.2),
            focusedErrorBorder: border(PMColors.error, 1.5),
          ),
        ),
      ],
    );
  }

  Widget _locationFields() {
    final hasPin = _pinChanged || _centre.hasLocation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field(
          controller: _addressCon,
          label: 'Address or landmark',
          maxLength: 120,
        ),
        const SizedBox(height: PMSpacing.sm),
        TextButton.icon(
          onPressed: _saving || _locating ? null : _useMyLocation,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: PMColors.primary,
          ),
          icon: _locating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: PMColors.primary,
                  ),
                )
              : const Icon(Icons.my_location, size: 18),
          label: Text(
            hasPin ? 'Move pin to where I am now' : 'Set pin where I am now',
          ),
        ),
        Text(
          _pinChanged
              ? 'New pin captured. Save changes to keep it.'
              : 'Stand at your centre when you tap. Directions use this pin.',
          style: PMTextStyles.caption,
        ),
      ],
    );
  }

  Widget _propertyFields() {
    if (_details == null) {
      return _detailsFailed
          ? TextButton(
              onPressed: _loadDetails,
              child: const Text("Couldn't load property details. Retry"),
            )
          : const LinearProgressIndicator(
              minHeight: 2,
              color: PMColors.primary,
            );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Type', style: PMTextStyles.bodyMedium),
        const SizedBox(height: PMSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in StayType.values)
              _chip(t.label, _stayType == t, () => _stayType = t),
          ],
        ),
        const SizedBox(height: PMSpacing.md),
        const Text('Amenities', style: PMTextStyles.bodyMedium),
        const SizedBox(height: PMSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in kStayAmenities)
              _chip(a, _amenities.contains(a), () {
                if (!_amenities.remove(a)) _amenities.add(a);
              }),
          ],
        ),
        const SizedBox(height: PMSpacing.md),
        TextField(
          controller: _videoCon,
          keyboardType: TextInputType.url,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Video tour link (YouTube, TikTok)',
            hintText: 'https://',
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback change) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: _saving ? null : (_) => setState(change),
      labelStyle: PMTextStyles.bodyMedium.copyWith(
        fontSize: 13,
        color: selected ? Colors.white : PMColors.textPrimary,
      ),
      backgroundColor: PMColors.cardLight,
      selectedColor: PMColors.primary,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    );
  }

  Widget _visibilityRow() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Open to customers', style: PMTextStyles.bodyMedium),
              const SizedBox(height: 2),
              Text(
                _isActive
                    ? 'Your centre shows in Market and Talent.'
                    : 'Hidden from Market and Talent until you turn it on.',
                style: PMTextStyles.caption,
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: _isActive,
          activeTrackColor: PMColors.primary,
          onChanged: _saving ? null : (v) => setState(() => _isActive = v),
        ),
      ],
    );
  }

  /// Read-only facts, as flat rows on the page background.
  Widget _fixedDetails() {
    final rows = <(String, String)>[
      ('Kind of service', _centre.categoryName),
      ('City', _centre.cityName),
      if (_centre.storeNumber != null && _centre.storeNumber!.isNotEmpty)
        ('Centre number', _centre.storeNumber!),
    ];
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: PMColors.divider),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: PMSpacing.sm + 4),
            child: Row(
              children: [
                Text(rows[i].$1, style: PMTextStyles.bodyRegular),
                const Spacer(),
                Flexible(
                  child: Text(
                    rows[i].$2,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: PMTextStyles.bodyRegular.copyWith(
                      color: PMColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── Save bar ──────────────────────────────────────────────────

  Widget _saveBar() {
    final enabled = _dirty && !_saving;
    return Container(
      color: PMColors.background,
      padding: EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.sm + 4,
        PMSpacing.md,
        MediaQuery.of(context).padding.bottom + PMSpacing.sm + 4,
      ),
      child: SizedBox(
        height: 52,
        child: ElevatedButton(
          onPressed: enabled ? _save : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: PMColors.primary,
            disabledBackgroundColor: PMColors.primary.withValues(alpha: 0.4),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : const Text(
                  'Save changes',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
        ),
      ),
    );
  }
}

/// Small translucent label on the cover photo.
class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(PMRadius.badge),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}