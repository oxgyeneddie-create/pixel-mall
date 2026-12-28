// lib/services/auth_service.dart
//
// Every sign-in, sign-up and password call lives here, so the screens only
// deal with what the person sees. "Remember me" is handled here too. The
// password is never stored by the app; the phone's password manager can.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum SignUpResult { signedIn, needsCode, alreadyRegistered }

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const _rememberKey = 'auth_remember_me';
  static const _emailKey = 'auth_remembered_email';
  static const _webClientId =
      '868113620560-5h4r0uv3gu3b4vho46en1br27pua7s8h.apps.googleusercontent.com';

  GoTrueClient get _auth => Supabase.instance.client.auth;

  // ── Remember me ──────────────────────────────

  Future<({bool remember, String email})> loadRemembered() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (
        remember: prefs.getBool(_rememberKey) ?? true,
        email: prefs.getString(_emailKey) ?? '',
      );
    } catch (e, st) {
      debugPrint('[AuthService] loadRemembered failed: $e\n$st');
      return (remember: true, email: '');
    }
  }

  Future<void> _saveRemembered(bool remember, String? email) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_rememberKey, remember);
      if (remember && email != null) {
        await prefs.setString(_emailKey, email);
      } else if (!remember) {
        await prefs.remove(_emailKey);
      }
    } catch (e, st) {
      // Not worth blocking a sign-in over.
      debugPrint('[AuthService] saveRemembered failed: $e\n$st');
    }
  }

  /// Call once in main(), after Supabase.initialize. Supabase keeps people
  /// signed in by default; this ends the session on a fresh app start for
  /// anyone who turned "Remember me" off.
  Future<void> applyRememberMe() async {
    final saved = await loadRemembered();
    if (saved.remember || _auth.currentSession == null) return;
    try {
      // The local session is removed first, so a slow network cannot
      // leave the person signed in or hold up the app.
      await signOut().timeout(const Duration(seconds: 3));
    } catch (e, st) {
      debugPrint('[AuthService] applyRememberMe: $e\n$st');
    }
  }

  // ── Email and password ───────────────────────

  Future<void> signIn({
    required String email,
    required String password,
    required bool remember,
  }) async {
    // Saved before the call: the auth stream replaces the sign-in screen
    // the moment the session arrives.
    await _saveRemembered(remember, email);
    await _auth.signInWithPassword(email: email, password: password);
  }

  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
    required bool remember,
  }) async {
    await _saveRemembered(remember, email);
    final res = await _auth.signUp(
      email: email,
      password: password,
      data: {'display_name': name},
    );
    if (res.session != null) return SignUpResult.signedIn;
    // With email confirmation on, Supabase does not throw for a taken
    // address. It returns a placeholder user with no identities.
    if (res.user?.identities?.isEmpty ?? false) {
      return SignUpResult.alreadyRegistered;
    }
    return SignUpResult.needsCode;
  }

  Future<void> confirmEmail(String email, String code) =>
      _auth.verifyOTP(email: email, token: code, type: OtpType.email);

  Future<void> resendConfirmation(String email) =>
      _auth.resend(type: OtpType.signup, email: email);

  // ── Forgotten password ───────────────────────

  Future<void> sendResetCode(String email) =>
      _auth.resetPasswordForEmail(email);

  Future<void> confirmResetCode(String email, String code) =>
      _auth.verifyOTP(email: email, token: code, type: OtpType.recovery);

  Future<void> setNewPassword(String password) =>
      _auth.updateUser(UserAttributes(password: password));

  // ── Google ───────────────────────────────────

  /// Returns false if the person closed the account picker.
  Future<bool> signInWithGoogle({required bool remember}) async {
    final google = GoogleSignIn(serverClientId: _webClientId);
    final account = await google.signIn();
    if (account == null) return false;

    final tokens = await account.authentication;
    final idToken = tokens.idToken;
    if (idToken == null) {
      throw const AuthException('Google returned no ID token.');
    }
    await _saveRemembered(remember, account.email);
    await _auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: tokens.accessToken,
    );
    return true;
  }

  Future<void> signOut() => _auth.signOut();

  // ── Errors ───────────────────────────────────

  /// Turns any auth failure into something the person can act on.
  static String describe(Object error) {
    if (error is AuthRetryableFetchException) {
      return 'No connection. Check your internet and try again.';
    }
    if (error is AuthWeakPasswordException) {
      return 'That password is too easy to guess. Try a longer one.';
    }
    if (error is AuthException) {
      switch (error.code) {
        case 'invalid_credentials':
          return 'Wrong email or password. If you joined with Google, '
              'use the Google button.';
        case 'email_not_confirmed':
          return 'Confirm your email before signing in.';
        case 'user_already_exists':
        case 'email_exists':
          return 'That email already has an account. Sign in instead.';
        case 'same_password':
          return 'Choose a password you have not used here before.';
        case 'otp_expired':
          return 'That code is wrong or has expired. Ask for a new one.';
        case 'over_email_send_rate_limit':
        case 'over_request_rate_limit':
          return 'Too many tries. Wait a few minutes, then try again.';
        case 'email_address_not_authorized':
          return 'We cannot email that address yet. Try Google instead.';
      }
      if (kDebugMode) return '${error.message} (${error.code})';
    }
    if (error is PlatformException) {
      if (error.code == GoogleSignIn.kNetworkError) {
        return 'No connection. Check your internet and try again.';
      }
      // ApiException 10 means the app's SHA-1 is not registered with Google.
      if (kDebugMode) return 'Google: ${error.code} ${error.message}';
      return 'Google sign-in failed. Use your email for now.';
    }
    return 'Something went wrong. Please try again.';
  }
}