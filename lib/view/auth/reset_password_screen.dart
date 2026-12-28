import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/auth/auth_widgets.dart';

/// Forgotten password: ask for the email, then take the code and the new
/// password together.
class ResetPasswordScreen extends StatefulWidget {
  final String email;
  const ResetPasswordScreen({super.key, this.email = ''});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _auth = AuthService.instance;

  bool _codeSent = false;
  bool _codeAccepted = false;
  bool _saved = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    // A correct code signs the person in. If they leave before choosing a
    // new password, end that session.
    if (_codeAccepted && !_saved) {
      unawaited(_auth.signOut().catchError(
          (Object e) => debugPrint('[ResetPassword] sign-out failed: $e')));
    }
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e, st) {
      debugPrint('[ResetPassword] failed: $e\n$st');
      if (mounted) setState(() => _error = AuthService.describe(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
        await _auth.sendResetCode(_email.text.trim());
        if (mounted) setState(() => _codeSent = true);
      });

  Future<void> _save() => _run(() async {
        // A code works once. If only the password step fails, do not
        // send the same code again.
        if (!_codeAccepted) {
          await _auth.confirmResetCode(_email.text.trim(), _code.text.trim());
          _codeAccepted = true;
        }
        await _auth.setNewPassword(_password.text);
        _saved = true;
        TextInput.finishAutofillContext();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password changed. You are signed in.')),
        );
        Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: _codeSent ? 'New password' : 'Forgot your password?',
      subtitle: _codeSent
          ? 'If ${_email.text.trim()} has an account, a code is on its way.'
          : 'It happens. We will email you a code.',
      children: [
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Column(
              children: [
                if (!_codeSent)
                  AuthField(
                    key: const ValueKey('email'),
                    controller: _email,
                    label: 'Email',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.email],
                    validator: validateEmail,
                    onSubmitted: _sendCode,
                  )
                else ...[
                  AuthField(
                    key: const ValueKey('code'),
                    controller: _code,
                    label: 'Code',
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: codeFormatters,
                    validator: validateCode,
                  ),
                  AuthField(
                    key: const ValueKey('new-password'),
                    controller: _password,
                    label: 'New password (8 or more)',
                    isPassword: true,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    validator: validateNewPassword,
                    onSubmitted: _save,
                  ),
                ],
              ],
            ),
          ),
        ),
        AuthError(_error),
        AuthButton(
          label: _codeSent ? 'Save password' : 'Email me a code',
          busy: _busy,
          onPressed: _codeSent ? _save : _sendCode,
        ),
        if (_codeSent && !_codeAccepted)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _codeSent = false),
            style: TextButton.styleFrom(foregroundColor: PMColors.primary),
            child: const Text('No code? Check the email and send again'),
          ),
      ],
    );
  }
}
