import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../utils/pm_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  // ── Mode toggle
  bool _isSignIn = true;

  // ── Controllers
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  // ── State
  bool _loading = false;
  bool _obscurePass = true;
  String? _error;

  // Tracks the email that just signed up and is awaiting confirmation,
  // so a failed sign-in right after can be diagnosed correctly even if
  // Supabase's raw error text doesn't literally say "not confirmed".
  String? _justSignedUpEmail;

  // Shows a "Resend verification email" link under the error banner
  // when the current error is the confirm-your-email case.
  bool _showResend = false;

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────
  // GOOGLE SIGN-IN
  // ─────────────────────────────────────────────
  Future<void> _signInWithGoogle() async {
    setState(() {
      _loading = true;
      _error = null;
      _showResend = false;
    });
    try {
      const webClientId =
          '868113620560-5h4r0uv3gu3b4vho46en1br27pua7s8h.apps.googleusercontent.com';

      final googleSignIn = GoogleSignIn(serverClientId: webClientId);
      final googleUser = await googleSignIn.signIn();

      if (googleUser == null) {
        // User cancelled
        setState(() => _loading = false);
        return;
      }

      final googleAuth = await googleUser.authentication;
      final accessToken = googleAuth.accessToken;
      final idToken = googleAuth.idToken;

      if (idToken == null) {
        throw Exception('Google Sign-In failed: no ID token received.');
      }

      await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      // Auth state stream in ProfileView rebuilds automatically — no navigation needed
    } on Exception catch (e) {
      // Prints the REAL underlying error to the Debug Console. This is what
      // to screenshot next time Google Sign-In fails — the on-screen message
      // below is deliberately generic for the user, but this line tells us
      // the actual cause (e.g. a PlatformException with a Google error code).
      debugPrint('[AuthScreen] Google Sign-In error: $e');
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(e.toString());
        _loading = false;
      });
    }
  }

  // ─────────────────────────────────────────────
  // EMAIL SIGN-IN
  // ─────────────────────────────────────────────
  Future<void> _signInWithEmail() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please enter your email and password.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _showResend = false;
    });
    try {
      await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      // Successful sign-in — clear any pending "just signed up" tracking.
      _justSignedUpEmail = null;
    } on AuthException catch (e) {
      debugPrint('[AuthScreen] Sign-in AuthException: ${e.message}');
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(e.message, contextEmail: email);
        _loading = false;
      });
    } catch (e) {
      debugPrint('[AuthScreen] Sign-in error: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Something went wrong. Please try again.';
        _loading = false;
      });
    }
  }

  // ─────────────────────────────────────────────
  // EMAIL SIGN-UP
  // ─────────────────────────────────────────────
  Future<void> _signUpWithEmail() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please fill in all fields.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _showResend = false;
    });
    try {
      await _supabase.auth.signUp(
        email: email,
        password: password,
        data: {'display_name': name},
      );
      if (!mounted) return;

      // Remember this email so a sign-in attempt right after can be
      // recognised as "probably still unconfirmed" even if Supabase's
      // raw error text doesn't spell that out.
      _justSignedUpEmail = email;

      setState(() {
        _loading = false;
        _isSignIn = true; // drop straight into the Sign In form —
        _error = null; // no need to make them tap "Sign Up" → "Sign In"
        _showResend = false; // and retype everything
        // Email + password stay filled in on purpose: once they've
        // confirmed, they can just tap "Sign In" again.
      });
      _showVerificationBanner();
    } on AuthException catch (e) {
      debugPrint('[AuthScreen] Sign-up AuthException: ${e.message}');
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(e.message);
        _loading = false;
      });
    } catch (e) {
      debugPrint('[AuthScreen] Sign-up error: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Something went wrong. Please try again.';
        _loading = false;
      });
    }
  }

  // ─────────────────────────────────────────────
  // RESEND CONFIRMATION EMAIL
  // ─────────────────────────────────────────────
  Future<void> _resendConfirmation() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) return;

    setState(() => _loading = true);
    try {
      await _supabase.auth.resend(type: OtpType.signup, email: email);
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PMColors.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Verification email resent — check your inbox.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[AuthScreen] Resend confirmation error: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not resend the email. Try again in a moment.';
      });
    }
  }

  void _showVerificationBanner() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PMColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: const Text(
          'Account created! Check your email to verify.',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  void _toggleMode() {
    _fadeCtrl.reset();
    setState(() {
      _isSignIn = !_isSignIn;
      _error = null;
      _showResend = false;
      _nameCtrl.clear();
      _emailCtrl.clear();
      _passwordCtrl.clear();
    });
    _fadeCtrl.forward();
  }

  /// Turns a raw Supabase/Google error into a message the user can act on.
  ///
  /// [contextEmail] is the email address involved in the attempt that just
  /// failed. If it matches [_justSignedUpEmail], a generic "invalid
  /// credentials" response is treated as "this account isn't confirmed
  /// yet" — which is what Supabase's own error text doesn't always say
  /// outright, but is by far the most common cause of "my exact password
  /// says it's wrong right after I signed up".
  String _friendlyError(String raw, {String? contextEmail}) {
    final r = raw.toLowerCase();
    final justSignedUp =
        contextEmail != null && contextEmail == _justSignedUpEmail;

    final looksUnconfirmed = r.contains('email not confirmed') ||
        r.contains('not confirmed') ||
        r.contains('confirm your email');

    final looksLikeBadCredentials =
        r.contains('invalid login') || r.contains('invalid credentials');

    if (looksUnconfirmed || (justSignedUp && looksLikeBadCredentials)) {
      _showResend = true;
      return 'Please confirm your email first — we sent a verification link '
          'to ${contextEmail ?? "your email"}. Check your inbox (and spam '
          'folder), then sign in again.';
    }

    _showResend = false;

    if (looksLikeBadCredentials) return 'Email or password is incorrect.';
    if (r.contains('email already'))
      return 'An account with this email already exists.';
    if (r.contains('weak password'))
      return 'Password is too weak. Use at least 6 characters.';
    if (r.contains('network')) return 'Network error. Check your connection.';
    if (r.contains('cancelled')) return '';
    return 'Something went wrong. Please try again.';
  }

  // ─────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: PMColors.background,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
            child: FadeTransition(
              opacity: _fadeAnim,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 48),

                  // ── Branding
                  _buildHeader(),

                  const SizedBox(height: 40),

                  // ── Card
                  _buildCard(),

                  const SizedBox(height: PMSpacing.lg),

                  // ── Mode toggle
                  _buildToggle(),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────────
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: PMColors.orange,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.storefront_rounded,
            color: Colors.white,
            size: 28,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          _isSignIn ? 'Welcome back' : 'Create account',
          style: PMTextStyles.headline1,
        ),
        const SizedBox(height: 6),
        Text(
          _isSignIn
              ? 'Sign in to your Pixel Mall account'
              : 'Join Uganda\'s digital marketplace',
          style: const TextStyle(
            fontSize: 14,
            color: PMColors.textSecondary,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────
  // CARD
  // ─────────────────────────────────────────────
  Widget _buildCard() {
    return Container(
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      padding: const EdgeInsets.all(PMSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Google button
          _GoogleButton(
            loading: _loading,
            onTap: _signInWithGoogle,
          ),

          const SizedBox(height: PMSpacing.md),

          // ── Divider
          _buildDivider(),

          const SizedBox(height: PMSpacing.md),

          // ── Name field (sign up only)
          if (!_isSignIn) ...[
            _PMTextField(
              controller: _nameCtrl,
              label: 'Full name',
              hint: 'e.g. Amara Nakato',
              icon: Icons.person_outline,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: PMSpacing.sm),
          ],

          // ── Email
          _PMTextField(
            controller: _emailCtrl,
            label: 'Email address',
            hint: 'you@example.com',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
          ),

          const SizedBox(height: PMSpacing.sm),

          // ── Password
          _PMTextField(
            controller: _passwordCtrl,
            label: 'Password',
            hint: _isSignIn ? 'Your password' : 'At least 6 characters',
            icon: Icons.lock_outline,
            obscureText: _obscurePass,
            suffix: GestureDetector(
              onTap: () => setState(() => _obscurePass = !_obscurePass),
              child: Icon(
                _obscurePass
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: PMColors.textTertiary,
              ),
            ),
          ),

          // ── Forgot password
          if (_isSignIn) ...[
            const SizedBox(height: PMSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: _forgotPassword,
                child: const Text(
                  'Forgot password?',
                  style: TextStyle(
                    fontSize: 13,
                    color: PMColors.orange,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],

          // ── Error
          if (_error != null && _error!.isNotEmpty) ...[
            const SizedBox(height: PMSpacing.sm),
            _ErrorBanner(message: _error!),
            if (_showResend) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: _loading ? null : _resendConfirmation,
                child: const Text(
                  'Resend verification email',
                  style: TextStyle(
                    fontSize: 13,
                    color: PMColors.orange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],

          const SizedBox(height: PMSpacing.md),

          // ── CTA Button
          _CTAButton(
            label: _isSignIn ? 'Sign In' : 'Create Account',
            loading: _loading,
            onTap: _isSignIn ? _signInWithEmail : _signUpWithEmail,
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // DIVIDER
  // ─────────────────────────────────────────────
  Widget _buildDivider() {
    return Row(
      children: [
        const Expanded(child: Divider(color: PMColors.divider, thickness: 0.5)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PMSpacing.sm),
          child: Text(
            'or continue with email',
            style: const TextStyle(
              fontSize: 12,
              color: PMColors.textTertiary,
            ),
          ),
        ),
        const Expanded(child: Divider(color: PMColors.divider, thickness: 0.5)),
      ],
    );
  }

  // ─────────────────────────────────────────────
  // TOGGLE
  // ─────────────────────────────────────────────
  Widget _buildToggle() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _isSignIn ? "Don't have an account? " : 'Already have an account? ',
          style: const TextStyle(
            fontSize: 14,
            color: PMColors.textSecondary,
          ),
        ),
        GestureDetector(
          onTap: _toggleMode,
          child: Text(
            _isSignIn ? 'Sign Up' : 'Sign In',
            style: const TextStyle(
              fontSize: 14,
              color: PMColors.orange,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────
  // FORGOT PASSWORD
  // ─────────────────────────────────────────────
  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your email address first.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _supabase.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PMColors.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Password reset email sent.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[AuthScreen] Forgot-password error: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Could not send reset email. Check the address and try again.';
        _loading = false;
      });
    }
  }
}

// ─────────────────────────────────────────────
// GOOGLE BUTTON
// ─────────────────────────────────────────────
class _GoogleButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onTap;

  const _GoogleButton({required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(PMRadius.button),
          border: Border.all(color: PMColors.divider, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: loading
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: PMColors.orange,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Google G icon drawn with text (no asset needed)
                  _GoogleIcon(),
                  const SizedBox(width: 10),
                  const Text(
                    'Continue with Google',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: PMColors.textPrimary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _GoogleIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(painter: _GooglePainter()),
    );
  }
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Draw colored arcs to approximate Google G
    final colors = [
      const Color(0xFF4285F4), // blue
      const Color(0xFF34A853), // green
      const Color(0xFFFBBC05), // yellow
      const Color(0xFFEA4335), // red
    ];

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.18;

    final angles = [
      [-0.1, 1.6], // blue
      [1.5, 1.6], // green
      [3.1, 1.6], // yellow
      [4.7, 1.5], // red
    ];

    for (int i = 0; i < 4; i++) {
      paint.color = colors[i];
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * 0.72),
        angles[i][0],
        angles[i][1],
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

// ─────────────────────────────────────────────
// TEXT FIELD
// ─────────────────────────────────────────────
class _PMTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool obscureText;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;

  const _PMTextField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.obscureText = false,
    this.suffix,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: PMColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          style: const TextStyle(
            fontSize: 15,
            color: PMColors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 15,
              color: PMColors.textTertiary,
            ),
            prefixIcon: Icon(icon, size: 18, color: PMColors.textTertiary),
            suffixIcon: suffix != null
                ? Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: suffix,
                  )
                : null,
            suffixIconConstraints:
                const BoxConstraints(minWidth: 0, minHeight: 0),
            filled: true,
            fillColor: PMColors.background,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: PMSpacing.md,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PMColors.divider, width: 1),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PMColors.divider, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: PMColors.orange, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// CTA BUTTON
// ─────────────────────────────────────────────
class _CTAButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback onTap;

  const _CTAButton({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 52,
        decoration: BoxDecoration(
          color: loading ? PMColors.orange.withOpacity(0.6) : PMColors.orange,
          borderRadius: BorderRadius.circular(PMRadius.button),
          boxShadow: [
            BoxShadow(
              color: PMColors.orange.withOpacity(0.28),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
                ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ERROR BANNER
// ─────────────────────────────────────────────
class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: PMSpacing.md,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: PMColors.error.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: PMColors.error.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: PMColors.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                color: PMColors.error,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
