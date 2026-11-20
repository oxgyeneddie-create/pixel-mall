// lib/view/profile/edit_profile_screen.dart
//
// Name, username, gender, bio, city.
// "Use my current location" saves a GPS fix for the Near Me features.
// There is no reverse geocoding in the app, so the city name is typed.
//
// Save writes to Supabase (it used to be a simulated delay).

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/user_model.dart';
import '../../services/database_service.dart';
import '../../services/location_service.dart';
import '../../utils/pm_theme.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.user});

  final UserModel user;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const _genders = <String, String>{
    'male': 'Male',
    'female': 'Female',
    'other': 'Other',
  };

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _cityCtrl;
  String? _gender;
  bool _saving = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    _nameCtrl = TextEditingController(text: u.fullName);
    _usernameCtrl = TextEditingController(text: u.username);
    _bioCtrl = TextEditingController(text: u.bio ?? '');
    _cityCtrl = TextEditingController(text: u.city);
    _gender = u.gender;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  void _snack(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final name = _nameCtrl.text.trim();
    final username = _usernameCtrl.text.trim();
    final bio = _bioCtrl.text.trim();
    final city = _cityCtrl.text.trim();

    try {
      await DatabaseService.instance.updateUserProfile(
        userId: widget.user.id,
        displayName: name,
        username: username,
        bio: bio, // '' clears it
        location: city,
        gender: _gender,
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        widget.user.copyWith(
          fullName: name,
          username: username,
          bio: bio.isEmpty ? null : bio,
          city: city,
          gender: _gender,
        ),
      );
    } on PostgrestException catch (e, st) {
      debugPrint('[EditProfile] save failed: ${e.message}\n$st');
      _snack(e.code == '23505'
          ? 'That username is already taken.'
          : "Couldn't save your profile. Please try again.");
    } catch (e, st) {
      debugPrint('[EditProfile] save failed: $e\n$st');
      _snack("Couldn't save your profile. Please try again.");
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final result = await LocationService.instance.getCurrentSnapshot();
      if (!mounted) return;
      if (result.isSuccess) {
        await LocationService.instance.saveUserLocation(
          result.position!.latitude,
          result.position!.longitude,
        );
        _snack('Location saved. Type your city above to show it on your profile.');
      } else {
        _snack(
          result.message ?? "Couldn't get your location.",
          action: result.status == LocationStatus.permissionDeniedForever
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: Geolocator.openAppSettings,
                )
              : null,
        );
      }
    } catch (e, st) {
      debugPrint('[EditProfile] location failed: $e\n$st');
      _snack("Couldn't get your location.");
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.close, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Edit Profile', style: PMTextStyles.headline2),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: PMSpacing.md),
            child: _saving
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: PMColors.primary,
                      ),
                    ),
                  )
                : TextButton(
                    onPressed: _save,
                    child: const Text(
                      'Save',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: PMColors.primary,
                      ),
                    ),
                  ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(PMSpacing.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Field(
                controller: _nameCtrl,
                label: 'Full name',
                hint: 'Enter your full name',
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Name is required'
                    : null,
              ),
              const SizedBox(height: PMSpacing.md),
              _Field(
                controller: _usernameCtrl,
                label: 'Username',
                hint: 'e.g. ediger.nakato',
                prefix: '@',
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Username is required';
                  if (value.contains(' ')) return 'No spaces allowed';
                  return null;
                },
              ),
              const SizedBox(height: PMSpacing.md),
              const _FieldLabel('Gender'),
              Wrap(
                spacing: PMSpacing.sm,
                children: [
                  for (final entry in _genders.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _gender == entry.key,
                      showCheckmark: false,
                      selectedColor: PMColors.primaryLight,
                      backgroundColor: PMColors.cardLight,
                      side: BorderSide(
                        color: _gender == entry.key
                            ? PMColors.primary
                            : PMColors.divider,
                      ),
                      labelStyle: TextStyle(
                        color: _gender == entry.key
                            ? PMColors.primary
                            : PMColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                      onSelected: (_) =>
                          setState(() => _gender = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: PMSpacing.md),
              _Field(
                controller: _bioCtrl,
                label: 'Bio',
                hint: 'A short description about you',
                maxLines: 3,
                maxLength: 120,
              ),
              const SizedBox(height: PMSpacing.sm),
              _Field(
                controller: _cityCtrl,
                label: 'City',
                hint: 'e.g. Kampala',
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'City is required'
                    : null,
              ),
              const SizedBox(height: PMSpacing.sm),
              OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, size: 18),
                label: const Text('Use my current location'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PMColors.primary,
                  side: const BorderSide(color: PMColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PMRadius.button),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 6),
        child: Text(text.toUpperCase(), style: PMTextStyles.sectionHeader),
      );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    this.prefix,
    this.maxLines = 1,
    this.maxLength,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final String? prefix;
  final int maxLines;
  final int? maxLength;
  final String? Function(String?)? validator;

  OutlineInputBorder _border([Color? color]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(PMRadius.button),
        borderSide: color == null
            ? BorderSide.none
            : BorderSide(color: color, width: 1.5),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          maxLength: maxLength,
          validator: validator,
          style: PMTextStyles.bodyRegular,
          decoration: InputDecoration(
            hintText: hint,
            prefixText: prefix,
            hintStyle: PMTextStyles.bodyRegular.copyWith(
              color: PMColors.textTertiary,
            ),
            filled: true,
            fillColor: PMColors.cardLight,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: PMSpacing.md,
              vertical: 14,
            ),
            border: _border(),
            enabledBorder: _border(),
            focusedBorder: _border(PMColors.primary),
            errorBorder: _border(PMColors.error),
            focusedErrorBorder: _border(PMColors.error),
          ),
        ),
      ],
    );
  }
}