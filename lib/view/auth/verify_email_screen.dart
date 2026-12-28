import 'dart:async';

import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/auth/auth_widgets.dart';

/// The person types the code from the sign-up email. No email links, so
/// nothing opens a browser pointing at localhost.
class VerifyEmailScreen extends StatefulWidget {
  final String email;
  const VerifyEmailScreen({super.key, required this.email});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  Timer? _timer;
  int _wait = 60; // Supabase allows one email a minute per address.
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _wait = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.instance.confirmEmail(widget.email, _code.text.trim());
      if (mounted) Navigator.pop(context);
    } catch (e, st) {
      debugPrint('[VerifyEmail] confirm failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = AuthService.describe(e);
      });
    }
  }

  Future<void> _resend() async {
    setState(() => _error = null);
    try {
      await AuthService.instance.resendConfirmation(widget.email);
      if (mounted) _startCooldown();
    } catch (e, st) {
      debugPrint('[VerifyEmail] resend failed: $e\n$st');
      if (mounted) setState(() => _error = AuthService.describe(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Check your email',
      subtitle: 'We sent a code to ${widget.email}. Look in spam too.',
      children: [
        Form(
          key: _form,
          child: AuthField(
            controller: _code,
            label: 'Code',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: codeFormatters,
            validator: validateCode,
            onSubmitted: _confirm,
          ),
        ),
        AuthError(_error),
        AuthButton(label: 'Confirm email', busy: _busy, onPressed: _confirm),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _wait > 0 || _busy ? null : _resend,
          style: TextButton.styleFrom(foregroundColor: PMColors.primary),
          child: Text(_wait > 0 ? 'Send again in ${_wait}s' : 'Send again'),
        ),
      ],
    );
  }
}
