// lib/widgets/auth/auth_widgets.dart
//
// The shared look of the sign-in screens: a walnut header, then an oat panel
// with curved top corners. Fields and buttons sit straight on the oat. No
// cards, shadows or gradients.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/pm_theme.dart';

class AuthLayout extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;

  const AuthLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final canPop =
        Navigator.canPop(context) && (ModalRoute.of(context)?.isFirst == false);
    final top = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: PMColors.primary,
        body: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, top + 12, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 40,
                      child: canPop
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                              tooltip: 'Back',
                              icon: const Icon(Icons.arrow_back,
                                  color: Colors.white),
                              onPressed: () => Navigator.pop(context),
                            )
                          : const Text(
                              'Pixel Mall',
                              style: TextStyle(
                                color: PMColors.primaryLight,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: PMColors.primaryLight,
                        fontSize: 15,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                decoration: const BoxDecoration(
                  color: PMColors.background,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool isPassword;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final VoidCallback? onSubmitted;
  final bool enabled;

  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    this.isPassword = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.validator,
    this.onSubmitted,
    this.enabled = true,
  });

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _hidden = true;

  OutlineInputBorder _border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: widget.controller,
        enabled: widget.enabled,
        obscureText: widget.isPassword && _hidden,
        autocorrect: false,
        enableSuggestions: !widget.isPassword,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        autofillHints: widget.enabled ? widget.autofillHints : null,
        inputFormatters: widget.inputFormatters,
        validator: widget.validator,
        onFieldSubmitted: (_) => widget.onSubmitted?.call(),
        style: const TextStyle(fontSize: 16, color: PMColors.textPrimary),
        decoration: InputDecoration(
          labelText: widget.label,
          labelStyle: const TextStyle(color: PMColors.textSecondary),
          filled: true,
          fillColor: PMColors.cardLight,
          errorMaxLines: 2,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          border: _border(PMColors.divider),
          enabledBorder: _border(PMColors.divider),
          disabledBorder: _border(PMColors.divider),
          focusedBorder: _border(PMColors.primary, 1.5),
          errorBorder: _border(PMColors.error),
          focusedErrorBorder: _border(PMColors.error, 1.5),
          suffixIcon: widget.isPassword
              ? IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: PMColors.textSecondary,
                  ),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : null,
        ),
      ),
    );
  }
}

class AuthButton extends StatelessWidget {
  final String label;
  final bool busy;
  final bool outlined;
  final VoidCallback? onPressed;

  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final child = busy
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? PMColors.primary : Colors.white,
            ),
          )
        : Text(label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600));

    return SizedBox(
      height: 52,
      child: outlined
          ? OutlinedButton(
              onPressed: busy ? null : onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: PMColors.textPrimary,
                side: const BorderSide(color: PMColors.primary),
                shape: shape,
              ),
              child: child,
            )
          : FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: PMColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: PMColors.primary.withOpacity(0.55),
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}

class AuthError extends StatelessWidget {
  final String? message;
  const AuthError(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          message!,
          style:
              const TextStyle(color: PMColors.error, fontSize: 14, height: 1.4),
        ),
      ),
    );
  }
}

// ── Validators ─────────────────────────────────

String? validateEmail(String? v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
        ? null
        : 'Enter a valid email address';

String? validateNewPassword(String? v) =>
    (v ?? '').length >= 8 ? null : 'Use at least 8 characters';

/// Supabase lets the code length be set from 6 to 10 digits.
String? validateCode(String? v) =>
    (v ?? '').trim().length >= 6 ? null : 'Enter the code from your email';

final codeFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(10),
];
