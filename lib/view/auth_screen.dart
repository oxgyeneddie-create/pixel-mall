import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';
import '../utils/haptics.dart';
import '../utils/pm_theme.dart';
import '../widgets/auth/auth_widgets.dart';
import 'auth/reset_password_screen.dart';
import 'auth/verify_email_screen.dart';

/// Sign in and Create account. Shown inside the Profile tab while signed
/// out; ProfileView swaps it away as soon as a session arrives.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

enum _Busy { none, email, google }

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _auth = AuthService.instance;

  bool _creating = false;
  bool _remember = true;
  _Busy _busy = _Busy.none;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final saved = await _auth.loadRemembered();
    if (!mounted) return;
    setState(() {
      _remember = saved.remember;
      if (_email.text.isEmpty) _email.text = saved.email;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _switchMode(bool creating) {
    if (creating == _creating || _busy != _Busy.none) return;
    AppHaptics.selection();
    _form.currentState?.reset();
    final email = _email.text;
    setState(() {
      _creating = creating;
      _error = null;
      _password.clear();
    });
    // reset() restores initial values; keep what was already typed.
    _email.text = email;
  }

  Future<void> _submit() async {
    if (_busy != _Busy.none || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    final password = _password.text;
    setState(() {
      _busy = _Busy.email;
      _error = null;
    });

    try {
      if (_creating) {
        final result = await _auth.signUp(
          name: _name.text.trim(),
          email: email,
          password: password,
          remember: _remember,
        );
        if (result == SignUpResult.alreadyRegistered) {
          if (mounted) {
            setState(() {
              _creating = false;
              _error = 'That email already has an account. Sign in instead.';
            });
          }
        } else {
          TextInput.finishAutofillContext();
          if (result == SignUpResult.needsCode) await _openVerify(email);
        }
      } else {
        await _auth.signIn(
            email: email, password: password, remember: _remember);
        TextInput.finishAutofillContext();
      }
    } catch (e, st) {
      debugPrint('[AuthScreen] email auth failed: $e\n$st');
      if (e is AuthException && e.code == 'email_not_confirmed') {
        await _resendThenVerify(email);
      } else if (mounted) {
        setState(() => _error = AuthService.describe(e));
      }
    } finally {
      if (mounted) setState(() => _busy = _Busy.none);
    }
  }

  Future<void> _resendThenVerify(String email) async {
    try {
      await _auth.resendConfirmation(email);
      await _openVerify(email);
    } catch (e, st) {
      debugPrint('[AuthScreen] resend failed: $e\n$st');
      if (mounted) setState(() => _error = AuthService.describe(e));
    }
  }

  Future<void> _openVerify(String email) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VerifyEmailScreen(email: email)),
    );
  }

  Future<void> _google() async {
    if (_busy != _Busy.none) return;
    setState(() {
      _busy = _Busy.google;
      _error = null;
    });
    try {
      await _auth.signInWithGoogle(remember: _remember);
    } catch (e, st) {
      debugPrint('[AuthScreen] Google sign-in failed: $e\n$st');
      if (mounted) setState(() => _error = AuthService.describe(e));
    } finally {
      if (mounted) setState(() => _busy = _Busy.none);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: _creating ? 'Open your account' : 'Welcome back',
      subtitle: _creating
          ? 'One account to shop, sell, hire and get hired.'
          : 'Sign in to your orders, store and messages.',
      children: [
        Row(
          children: [
            _ModeTab('Sign in', !_creating, () => _switchMode(false)),
            const SizedBox(width: 24),
            _ModeTab('Create account', _creating, () => _switchMode(true)),
          ],
        ),
        const SizedBox(height: 20),
        AutofillGroup(
          // Only save the password after it has actually worked.
          onDisposeAction: AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Column(
              children: [
                if (_creating)
                  AuthField(
                    key: const ValueKey('name'),
                    controller: _name,
                    label: 'Full name',
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    validator: (v) =>
                        (v ?? '').trim().length >= 2 ? null : 'Enter your name',
                  ),
                AuthField(
                  key: const ValueKey('email'),
                  controller: _email,
                  label: 'Email',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: validateEmail,
                ),
                AuthField(
                  key: ValueKey('password-$_creating'),
                  controller: _password,
                  label: _creating ? 'Password (8 or more)' : 'Password',
                  isPassword: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: [
                    _creating
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  validator: _creating
                      ? validateNewPassword
                      : (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                  onSubmitted: _submit,
                ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () {
                  AppHaptics.selection();
                  setState(() => _remember = !_remember);
                },
                child: Row(
                  children: [
                    Checkbox(
                      value: _remember,
                      activeColor: PMColors.primary,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) => setState(() => _remember = v ?? true),
                    ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child:
                          Text('Remember me', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
              ),
            ),
            if (!_creating)
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ResetPasswordScreen(email: _email.text.trim()),
                  ),
                ),
                style: TextButton.styleFrom(foregroundColor: PMColors.primary),
                child: const Text('Forgot password?'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        AuthError(_error),
        AuthButton(
          label: _creating ? 'Create account' : 'Sign in',
          busy: _busy == _Busy.email,
          onPressed: _busy == _Busy.none ? _submit : null,
        ),
        const SizedBox(height: 12),
        AuthButton(
          label: 'Continue with Google',
          outlined: true,
          busy: _busy == _Busy.google,
          onPressed: _busy == _Busy.none ? _google : null,
        ),
      ],
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab(this.label, this.selected, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2.5,
                color: selected ? PMColors.primary : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 17,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? PMColors.textPrimary : PMColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}