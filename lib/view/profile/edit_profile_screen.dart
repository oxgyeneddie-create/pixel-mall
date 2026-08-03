import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class EditProfileScreen extends StatefulWidget {
  final UserModel user;
  const EditProfileScreen({super.key, required this.user});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _usernameCtrl;
  late TextEditingController _bioCtrl;
  late TextEditingController _cityCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.user.fullName);
    _usernameCtrl = TextEditingController(text: widget.user.username);
    _bioCtrl = TextEditingController(text: widget.user.bio ?? '');
    _cityCtrl = TextEditingController(text: widget.user.city);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await Future.delayed(const Duration(milliseconds: 800)); // simulate API
    if (!mounted) return;
    final updated = widget.user.copyWith(
      fullName: _nameCtrl.text.trim(),
      username: _usernameCtrl.text.trim(),
      bio: _bioCtrl.text.trim().isEmpty ? null : _bioCtrl.text.trim(),
      city: _cityCtrl.text.trim(),
    );
    Navigator.pop(context, updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, size: 20, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Edit Profile', style: PMTextStyles.headline2),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: PMSpacing.md),
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: PMColors.orange,
                    ),
                  )
                : GestureDetector(
                    onTap: _save,
                    child: const Text(
                      'Save',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: PMColors.orange,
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
            children: [
              // Avatar change
              Center(
                child: Stack(
                  children: [
                    PMAvatar(
                      imageUrl: widget.user.avatarUrl,
                      name: widget.user.fullName,
                      size: 80,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(
                          color: PMColors.orange,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.camera_alt_outlined,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: PMSpacing.lg),

              _PMTextField(
                controller: _nameCtrl,
                label: 'Full Name',
                hint: 'Enter your full name',
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: PMSpacing.sm),
              _PMTextField(
                controller: _usernameCtrl,
                label: 'Username',
                hint: 'e.g. ediger.nakato',
                prefix: '@',
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Username required';
                  if (v.contains(' ')) return 'No spaces allowed';
                  return null;
                },
              ),
              const SizedBox(height: PMSpacing.sm),
              _PMTextField(
                controller: _bioCtrl,
                label: 'Bio',
                hint: 'A short description about you',
                maxLines: 3,
                maxLength: 120,
              ),
              const SizedBox(height: PMSpacing.sm),
              _PMTextField(
                controller: _cityCtrl,
                label: 'City',
                hint: 'e.g. Kampala',
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'City is required' : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PMTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final String? prefix;
  final int maxLines;
  final int? maxLength;
  final String? Function(String?)? validator;

  const _PMTextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.prefix,
    this.maxLines = 1,
    this.maxLength,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(label, style: PMTextStyles.sectionHeader),
        ),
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
                color: PMColors.textTertiary),
            filled: true,
            fillColor: PMColors.cardLight,
            contentPadding: const EdgeInsets.symmetric(
                horizontal: PMSpacing.md, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(PMRadius.button),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(PMRadius.button),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(PMRadius.button),
              borderSide: const BorderSide(color: PMColors.orange, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(PMRadius.button),
              borderSide: const BorderSide(color: PMColors.error, width: 1.5),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(PMRadius.button),
              borderSide: const BorderSide(color: PMColors.error, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}