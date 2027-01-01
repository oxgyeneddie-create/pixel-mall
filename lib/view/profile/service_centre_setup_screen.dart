// lib/view/profile/service_centre_setup_screen.dart
//
// "Open your service centre": a three-step setup that replaces the single
// long form for service centres. (Product stores keep CreateStoreScreen.)
//
//   Step 1  About      cover photo, logo, name, description (Stays also
//                      pick the property type here; it is required).
//                      Workshops have no cover: profile photo only.
//   Step 2  Location   city, address / landmark, map location, WhatsApp
//   Step 3  Hours      open days and opening / closing time (optional)
//
// Nothing about what the centre sells is asked here. The menu is added
// afterwards from the centre's dashboard and customers only see it when they
// tap Menu on the centre's page.
//
// Pops `true` once the centre exists, which is what the category picker and
// service manager expect. For Food & Beverages the owner is first taken to
// the F&B dashboard so the next thing they see is "Menu".

import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../models/working_hours.dart';
import '../../services/location_service.dart';
import '../../services/stay_service.dart';
import '../../utils/directory_kind.dart';
import '../../widgets/service/kind_fields.dart';
import '../../services/store_service.dart';
import '../../services/working_hours_service.dart';
import '../../utils/pm_theme.dart';
import '../../utils/provider_type.dart';
import '../../utils/service_kind.dart';
import '../../utils/service_type.dart';
import '../../utils/workshop_kind.dart';
import '../store_public_page.dart';
import '../../utils/photo_crop.dart';

class ServiceCentreSetupScreen extends StatefulWidget {
  const ServiceCentreSetupScreen({
    super.key,
    required this.serviceCategoryId,
    required this.serviceCategoryName,
    this.providerType = ProviderType.organization,
    this.initialStayType,
  });

  /// Ticked already when the person came from a Stays chip.
  final StayType? initialStayType;

  final String serviceCategoryId;
  final String serviceCategoryName;

  /// Chosen on the step before this one.
  final ProviderType providerType;

  @override
  State<ServiceCentreSetupScreen> createState() =>
      _ServiceCentreSetupScreenState();
}

class _ServiceCentreSetupScreenState extends State<ServiceCentreSetupScreen> {
  static const int _steps = 3;
  static const double _coverHeight = 168;
  static const double _logoSize = 84;
  static const double _profilePhotoSize = 112;

  final _aboutKey = GlobalKey<FormState>();
  final _whereKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _whatsapp = TextEditingController();

  int _step = 0;
  bool _submitting = false;

  // Step 1
  File? _cover;
  File? _logo;
  late StayType? _stayType = widget.initialStayType;

  // Rides and Education: the extra fields on step 1 (see kind_fields.dart).
  final _kindFields = KindFieldsController();
  DirectoryKind? get _directoryKind =>
      directoryKindFor(widget.serviceCategoryName);

  bool get _isStays =>
      serviceKindFor(widget.serviceCategoryName) == ServiceKind.stays;

  bool get _isWorkshop => isWorkshopCategory(widget.serviceCategoryName);

  // Step 2
  List<Map<String, dynamic>> _cities = [];
  bool _citiesLoading = true;
  String? _cityCode;
  String? _cityName;
  double? _lat;
  double? _lng;
  bool _locating = false;
  String? _locationNote;

  // Step 3: one opening and closing time for every open day; the owner can
  // fine-tune single days later from Opening hours on the dashboard.
  final Set<String> _openDays = {'mon', 'tue', 'wed', 'thu', 'fri', 'sat'};
  int _open = 8 * 60;
  int _close = 18 * 60;

  @override
  void initState() {
    super.initState();
    _loadCities();
    _prefillWhatsApp();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _address.dispose();
    _whatsapp.dispose();
    _kindFields.dispose();
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────────

  Future<void> _loadCities() async {
    try {
      final cities = await StoreService.instance.fetchActiveCities();
      if (!mounted) return;
      setState(() {
        _cities = cities;
        _citiesLoading = false;
      });
    } catch (e, st) {
      debugPrint('ServiceCentreSetup: cities failed: $e\n$st');
      if (!mounted) return;
      setState(() => _citiesLoading = false);
      _snack("Couldn't load the list of cities. Please go back and try again.",
          error: true);
    }
  }

  void _prefillWhatsApp() {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      final phone = user?.phone ?? user?.userMetadata?['phone'] as String?;
      if (phone != null && phone.isNotEmpty) _whatsapp.text = phone;
    } catch (_) {
      // Optional convenience only; the field is validated on Continue.
    }
  }

  // ── Helpers ───────────────────────────────────────────────────

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? PMColors.error : null,
        ),
      );
  }

  Future<void> _pickCover() async {
    final x = await pickCropped(PhotoKind.cover);
    if (x != null && mounted) setState(() => _cover = File(x.path));
  }

  Future<void> _pickLogo() async {
    final x = await pickCropped(PhotoKind.logo);
    if (x != null && mounted) setState(() => _logo = File(x.path));
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationNote = null;
    });
    final result = await LocationService.instance.getCurrentSnapshot(precise: true);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (result.isSuccess) {
        _lat = result.position!.latitude;
        _lng = result.position!.longitude;
        _locationNote = null;
      } else {
        _locationNote = switch (result.status) {
          LocationStatus.serviceDisabled =>
            'Turn on location on your phone, then try again.',
          LocationStatus.permissionDeniedForever =>
            'Location is blocked. Allow it for Pixel Mall in your phone settings.',
          LocationStatus.permissionDenied =>
            'Location permission was declined.',
          _ =>
            "Couldn't get your location. You can skip this and add it later.",
        };
      }
    });
  }

  Future<void> _pickTime({
    required int current,
    required ValueChanged<int> onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null && mounted) {
      setState(() => onPicked(picked.hour * 60 + picked.minute));
    }
  }

  /// "Mon – Sat", "Every day", or "Mon, Wed, Fri".
  String get _daysLabel {
    final indexes = [
      for (var i = 0; i < kDayKeys.length; i++)
        if (_openDays.contains(kDayKeys[i])) i,
    ];
    if (indexes.isEmpty) return 'No days selected';
    if (indexes.length == 7) return 'Every day';
    String short(int i) => kDayNames[kDayKeys[i]]!.substring(0, 3);
    final contiguous = indexes.last - indexes.first == indexes.length - 1;
    if (contiguous && indexes.length >= 3) {
      return '${short(indexes.first)} – ${short(indexes.last)}';
    }
    return indexes.map(short).join(', ');
  }

  String? get _hoursError {
    if (_openDays.isEmpty) return 'Choose at least one open day.';
    if (_close <= _open) return 'Closing time must be after opening time.';
    return null;
  }

  WorkingHours get _hours => WorkingHours({
        for (final k in kDayKeys)
          k: _openDays.contains(k)
              ? DaySchedule(open: _open, close: _close)
              : null,
      });

  // ── Navigation ────────────────────────────────────────────────

  void _next() {
    FocusScope.of(context).unfocus();
    if (_step == 0 && !_aboutKey.currentState!.validate()) return;
    if (_step == 1) {
      if (!_whereKey.currentState!.validate()) return;
      if (_cityCode == null) {
        _snack('Please choose your city.', error: true);
        return;
      }
    }
    if (_step < _steps - 1) {
      setState(() => _step++);
      return;
    }
    final error = _hoursError;
    if (error != null) {
      _snack(error, error: true);
      return;
    }
    _submit(withHours: true);
  }

  void _back() {
    if (_submitting) return;
    if (_step == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() => _step--);
    }
  }

  // ── Submit ────────────────────────────────────────────────────

  Future<void> _submit({required bool withHours}) async {
    if (_submitting) return;
    setState(() => _submitting = true);

    final StoreModel store;
    try {
      store = await StoreService.instance.createStore(
        name: _name.text,
        description: _description.text,
        categoryId: widget.serviceCategoryId,
        cityCode: _cityCode!,
        whatsappNumber: _whatsapp.text,
        coverImageFile: _cover,
        logoFile: _logo,
        location: _address.text.trim().isEmpty ? null : _address.text.trim(),
        lat: _lat,
        lng: _lng,
        storeType: 'service',
        providerType: widget.providerType.value,
      );
    } on StoreException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _snack(e.message, error: true);
      return;
    } catch (e, st) {
      debugPrint('ServiceCentreSetup: create failed: $e\n$st');
      if (!mounted) return;
      setState(() => _submitting = false);
      _snack("Couldn't open your centre. Please try again.", error: true);
      return;
    }

    // The centre exists from here on. Hours are a bonus: a failure must not
    // make the owner think the centre was not created.
    var hoursSaved = true;
    if (withHours) {
      try {
        await WorkingHoursService.instance.save(store.id, _hours);
      } catch (e, st) {
        hoursSaved = false;
        debugPrint('ServiceCentreSetup: hours failed: $e\n$st');
      }
    }
    if (!mounted) return;

    // The property type is chosen on step 1 and is required for Stays. It is
    // kept in service_details, which a plain create does not write, so it is
    // saved right after. If that fails the centre still exists and the type
    // can be set from Property details on the owner's page.
    var typeSaved = true;
    if (_isStays && _stayType != null) {
      try {
        await StayService.instance.saveDetails(
          store.id,
          StayDetails(type: _stayType),
        );
      } catch (e, st) {
        typeSaved = false;
        debugPrint('ServiceCentreSetup: property type failed: $e\n$st');
      }
    }
    if (!mounted) return;
    if (!typeSaved) {
      _snack('Your property is open, but its type was not saved. Set it from '
          'Property details on your page.');
    }

    if (!hoursSaved) {
      _snack('Your centre is open. Opening hours were not saved, so set them '
          'from Settings on your page.');
    }

    // Rides and Education keep their extra details in service_details, which a
    // plain create does not write. The centre exists by now, so a failure here
    // only asks the owner to add them from the centre page.
    final directory = _directoryKind;
    if (directory != null) {
      try {
        await _kindFields.saveFor(directory, store.id);
      } catch (e, st) {
        debugPrint('ServiceCentreSetup: details failed: $e\n$st');
        if (mounted) {
          _snack('Your centre is open, but its details were not saved. Add '
              'them from your centre page.');
        }
      }
    }
    if (!mounted) return;

    final kind = serviceKindFor(store.categoryName);
    if (kind == ServiceKind.fnb || kind == ServiceKind.stays) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StorePublicPage(storeId: store.id)),
      );
      if (!mounted) return;
    }
    Navigator.of(context).pop(true);
  }

  // ── UI ────────────────────────────────────────────────────────

  static const _titles = [
    'About your centre',
    'Where to find you',
    'Opening hours'
  ];
  static const _subtitles = [
    'This is the first thing customers see.',
    'Help customers find and contact you.',
    'Let customers know when you are open.',
  ];

  @override
  Widget build(BuildContext context) {
    final isLast = _step == _steps - 1;

    return PopScope(
      canPop: _step == 0 && !_submitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: PMColors.background,
        appBar: AppBar(
          backgroundColor: PMColors.background,
          foregroundColor: PMColors.textPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _back,
          ),
          title: Text(
            'Step ${_step + 1} of $_steps',
            style: ServiceType.meta,
          ),
          centerTitle: true,
        ),
        body: Column(
          children: [
            LinearProgressIndicator(
              value: (_step + 1) / _steps,
              minHeight: 3,
              backgroundColor: PMColors.divider,
              color: PMColors.primary,
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  PMSpacing.md,
                  PMSpacing.lg,
                  PMSpacing.md,
                  PMSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_titles[_step], style: ServiceType.screenHeading),
                    const SizedBox(height: 6),
                    Text(_subtitles[_step], style: ServiceType.body),
                    const SizedBox(height: PMSpacing.lg),
                    switch (_step) {
                      0 => _aboutStep(),
                      1 => _whereStep(),
                      _ => _hoursStep(),
                    },
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  PMSpacing.md,
                  PMSpacing.sm,
                  PMSpacing.md,
                  PMSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _next,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: PMColors.primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              PMColors.primary.withAlpha(140),
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(PMRadius.button),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                isLast ? 'Open my centre' : 'Continue',
                                style: ServiceType.button,
                              ),
                      ),
                    ),
                    if (isLast)
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => _submit(withHours: false),
                        child: const Text('Skip for now'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Step 1: About ─────────────────────────────────────────────

  Widget _aboutStep() {
    return Form(
      key: _aboutKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _KindPill(
            label:
                '${widget.serviceCategoryName} · ${widget.providerType.label}',
          ),
          const SizedBox(height: PMSpacing.lg),
          if (_isStays) ...[
            const _Label('Type of property'),
            FormField<StayType>(
              validator: (_) => _stayType == null
                  ? 'Choose what kind of property this is'
                  : null,
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in StayType.values.where((t) =>
                          widget.initialStayType == null ||
                          t.group == widget.initialStayType!.group))
                        ChoiceChip(
                          label: Text(t.label),
                          selected: _stayType == t,
                          showCheckmark: false,
                          onSelected: _submitting
                              ? null
                              : (_) {
                                  setState(() => _stayType = t);
                                  field.didChange(t);
                                },
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _stayType == t
                                ? Colors.white
                                : PMColors.textPrimary,
                          ),
                          backgroundColor: PMColors.primaryLight,
                          selectedColor: PMColors.primary,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                        ),
                    ],
                  ),
                  if (field.hasError)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 4),
                      child: Text(
                        field.errorText!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: PMColors.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: PMSpacing.lg),
          ],
          if (_directoryKind != null) ...[
            KindFields(
              kind: _directoryKind!,
              controller: _kindFields,
              enabled: !_submitting,
            ),
            const SizedBox(height: PMSpacing.lg),
          ],
          if (_isWorkshop) ...[
            const _Label('Profile photo'),
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: _profilePhotoSize,
                height: _profilePhotoSize,
                child: _PhotoBox(
                  file: _logo,
                  radius: 28,
                  icon: Icons.add_a_photo_outlined,
                  hint: 'Add a profile photo',
                  compact: true,
                  onTap: _submitting ? null : _pickLogo,
                ),
              ),
            ),
          ] else ...[
            const _Label('Photos'),
            SizedBox(
              height: _coverHeight + _logoSize / 2,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: _coverHeight,
                    child: _PhotoBox(
                      file: _cover,
                      radius: PMRadius.card,
                      icon: Icons.add_photo_alternate_outlined,
                      hint: 'Add a cover photo',
                      onTap: _submitting ? null : _pickCover,
                    ),
                  ),
                  Positioned(
                    left: PMSpacing.md,
                    bottom: 0,
                    width: _logoSize,
                    height: _logoSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: PMColors.background,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: _PhotoBox(
                          file: _logo,
                          radius: 23,
                          icon: Icons.storefront_outlined,
                          hint: 'Logo',
                          compact: true,
                          onTap: _submitting ? null : _pickLogo,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: PMSpacing.md),
          const _Label('Name'),
          TextFormField(
            controller: _name,
            enabled: !_submitting,
            textCapitalization: TextCapitalization.words,
            maxLength: 60,
            decoration: _decoration(
              widget.providerType == ProviderType.individual
                  ? 'Your professional name'
                  : 'e.g. Sanyu Restaurant',
            ),
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty) return 'Enter the name of your centre';
              if (value.length < 2) return 'The name is too short';
              return null;
            },
          ),
          const SizedBox(height: PMSpacing.sm),
          const _Label('Description'),
          TextFormField(
            controller: _description,
            enabled: !_submitting,
            textCapitalization: TextCapitalization.sentences,
            minLines: 4,
            maxLines: 6,
            maxLength: 400,
            decoration: _decoration(
              'What you offer and what makes you different',
            ),
            validator: (v) => (v?.trim().length ?? 0) < 10
                ? 'Write at least a short sentence about your centre'
                : null,
          ),
        ],
      ),
    );
  }

  // ── Step 2: Where ─────────────────────────────────────────────

  Widget _whereStep() {
    final located = _lat != null && _lng != null;

    return Form(
      key: _whereKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Label('City'),
          if (_citiesLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: PMSpacing.md),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: PMColors.primary,
              ),
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _cityCode,
              isExpanded: true,
              decoration: _decoration('Choose your city'),
              borderRadius: BorderRadius.circular(PMRadius.button),
              items: [
                for (final c in _cities)
                  DropdownMenuItem(
                    value: c['code'] as String,
                    child: Text(c['name'] as String),
                  ),
              ],
              onChanged: _submitting
                  ? null
                  : (code) => setState(() {
                        _cityCode = code;
                        _cityName =
                            _cities.firstWhere((c) => c['code'] == code)['name']
                                as String;
                      }),
              validator: (v) => v == null ? 'Choose your city' : null,
            ),
          const SizedBox(height: PMSpacing.sm),
          const _Label('Address or landmark (optional)'),
          TextFormField(
            controller: _address,
            enabled: !_submitting,
            textCapitalization: TextCapitalization.words,
            maxLength: 120,
            decoration: _decoration('e.g. Plot 12, Kampala Road, near Total'),
          ),
          const SizedBox(height: PMSpacing.xs),
          const _Label('Map location (optional)'),
          _LocationTile(
            located: located,
            locating: _locating,
            note: _locationNote,
            onTap: _submitting ? null : _useMyLocation,
          ),
          const SizedBox(height: PMSpacing.lg),
          const _Label('WhatsApp number'),
          TextFormField(
            controller: _whatsapp,
            enabled: !_submitting,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
            ],
            decoration: _decoration('e.g. +256 7XX XXX XXX').copyWith(
              helperText: 'Customers will contact you on this number.',
            ),
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty) return 'Enter your WhatsApp number';
              if (value.replaceAll(RegExp(r'\D'), '').length < 9) {
                return 'That number looks too short';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  // ── Step 3: Hours ─────────────────────────────────────────────

  Widget _hoursStep() {
    final error = _hoursError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('Open on'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final key in kDayKeys)
              _DayChip(
                label: kDayNames[key]!.substring(0, 3),
                selected: _openDays.contains(key),
                onTap: () => setState(() {
                  if (!_openDays.remove(key)) _openDays.add(key);
                }),
              ),
          ],
        ),
        const SizedBox(height: PMSpacing.lg),
        Row(
          children: [
            Expanded(
              child: _TimeField(
                label: 'Opens',
                value: formatMinutes(_open),
                onTap: () => _pickTime(
                  current: _open,
                  onPicked: (m) => _open = m,
                ),
              ),
            ),
            const SizedBox(width: PMSpacing.sm),
            Expanded(
              child: _TimeField(
                label: 'Closes',
                value: formatMinutes(_close),
                onTap: () => _pickTime(
                  current: _close,
                  onPicked: (m) => _close = m,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: PMSpacing.md),
        if (error != null)
          Text(
            error,
            style: ServiceType.meta.copyWith(color: PMColors.error),
          )
        else
          Text(
            '$_daysLabel · ${formatMinutes(_open)} – ${formatMinutes(_close)}',
            style: ServiceType.categoryName,
          ),
        const SizedBox(height: 6),
        Text(
          'Need a lunch break or different hours on a day? Change it any '
          'time from Opening hours on your dashboard.',
          style: ServiceType.meta,
        ),
      ],
    );
  }

  // ── Shared field style ────────────────────────────────────────

  InputDecoration _decoration(String hint) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(PMRadius.button),
          borderSide: BorderSide(color: color),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: ServiceType.body.copyWith(color: PMColors.textTertiary),
      filled: true,
      fillColor: PMColors.cardLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: border(PMColors.divider),
      disabledBorder: border(PMColors.divider),
      focusedBorder: border(PMColors.primary),
      errorBorder: border(PMColors.error),
      focusedErrorBorder: border(PMColors.error),
      counterStyle: ServiceType.meta,
    );
  }
}

// ─────────────────────────────────────────
//  SMALL PIECES
// ─────────────────────────────────────────

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: ServiceType.categoryName),
    );
  }
}

/// The kind of service chosen in the picker. Shown, not editable here.
class _KindPill extends StatelessWidget {
  const _KindPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: PMColors.primaryLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, size: 18, color: PMColors.primary),
          const SizedBox(width: 8),
          Text(
            label,
            style: ServiceType.categoryName.copyWith(color: PMColors.primary),
          ),
        ],
      ),
    );
  }
}

class _PhotoBox extends StatelessWidget {
  const _PhotoBox({
    required this.file,
    required this.radius,
    required this.icon,
    required this.hint,
    required this.onTap,
    this.compact = false,
  });

  final File? file;
  final double radius;
  final IconData icon;
  final String hint;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: hint,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: PMColors.cardLight,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: PMColors.divider),
          ),
          child: file != null
              ? Image.file(
                  file!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  cacheWidth: compact ? 300 : 1000,
                )
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon,
                          size: compact ? 24 : 30, color: PMColors.primary),
                      if (!compact) ...[
                        const SizedBox(height: 6),
                        Text(hint, style: ServiceType.meta),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  const _LocationTile({
    required this.located,
    required this.locating,
    required this.note,
    required this.onTap,
  });

  final bool located;
  final bool locating;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PMRadius.button),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: PMColors.cardLight,
              borderRadius: BorderRadius.circular(PMRadius.button),
              border: Border.all(
                color: located ? PMColors.success : PMColors.divider,
              ),
            ),
            child: Row(
              children: [
                if (locating)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: PMColors.primary,
                    ),
                  )
                else
                  Icon(
                    located ? Icons.check_circle : Icons.my_location,
                    size: 20,
                    color: located ? PMColors.success : PMColors.primary,
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    locating
                        ? 'Finding your location…'
                        : located
                            ? 'Location saved. Tap to update.'
                            : 'Use my current location',
                    style: ServiceType.categoryName,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          note ??
              'Stand at your centre when you tap this. Customers get '
                  'directions from it.',
          style: ServiceType.meta.copyWith(
            color: note == null ? PMColors.textSecondary : PMColors.error,
          ),
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 52,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? PMColors.primary : PMColors.cardLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? PMColors.primary : PMColors.divider,
            ),
          ),
          child: Text(
            label,
            style: ServiceType.categoryName.copyWith(
              fontSize: 14,
              color: selected ? Colors.white : PMColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PMRadius.button),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: PMColors.cardLight,
              borderRadius: BorderRadius.circular(PMRadius.button),
              border: Border.all(color: PMColors.divider),
            ),
            child: Row(
              children: [
                Expanded(child: Text(value, style: ServiceType.categoryName)),
                const Icon(
                  Icons.schedule,
                  size: 20,
                  color: PMColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}