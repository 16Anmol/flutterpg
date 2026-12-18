import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:firebase_auth/firebase_auth.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../customer/theme/app_theme.dart';
import '../customer/services/api_service.dart';
import '../customer/utils/onboarding.dart' as cust;
import '../owner/utils/onboarding.dart' as own;
import '../legal/legal.dart';
import 'auth_gate.dart' show kActiveRoleKey;
import 'role_select_screen.dart';
import '../owner/services/api_service.dart';

/// First-run entry: "Continue with Google" (+ "Sign in with Apple" on iPhone —
/// App Store guideline 4.8 requires it when a third-party login is offered). After Firebase
/// auth succeeds we hand the idToken to the role-select screen, which decides
/// whether to register the user as a buyer (customer) or seller (owner).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _loading = false;
  bool _appleLoading = false;
  String? _error;

  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _signInWithGoogle() => _signIn(
        GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile'),
        label: 'Google',
      );

  // Firebase handles Apple natively on iOS; the backend accepts any Firebase
  // ID token, so the rest of the flow is identical to Google.
  Future<void> _signInWithApple() => _signIn(
        AppleAuthProvider()
          ..addScope('email')
          ..addScope('name'),
        label: 'Apple',
      );

  Future<void> _signIn(AuthProvider provider, {required String label}) async {
    final isApple = label == 'Apple';
    setState(() {
      if (isApple) {
        _appleLoading = true;
      } else {
        _loading = true;
      }
      _error = null;
    });
    try {
      // signInWithPopup is web-only; mobile uses signInWithProvider.
      final cred = kIsWeb
          ? await FirebaseAuth.instance.signInWithPopup(provider)
          : await FirebaseAuth.instance.signInWithProvider(provider);

      final user = cred.user;
      if (user == null) throw Exception('$label sign-in failed. Try again.');
      final idToken = await user.getIdToken();
      if (idToken == null) {
        throw Exception('Could not get authentication token.');
      }

      // Decide where to send the user based on which profiles already exist:
      //  • only customer  → straight to the customer panel
      //  • only owner      → straight to the owner panel
      //  • both / neither  → ask them to choose
      String? autoRole;
      try {
        final status = await ApiService.profileStatus(idToken);
        final hasCustomer = status['hasCustomer'] == true;
        final hasOwner = status['hasOwner'] == true;
        if (hasCustomer && !hasOwner) {
          autoRole = 'customer';
        } else if (hasOwner && !hasCustomer) {
          autoRole = 'owner';
        }
      } catch (_) {
        autoRole = null; // on any failure, fall back to asking
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) =>
                RoleSelectScreen(idToken: idToken, autoRole: autoRole)),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request' ||
          e.code == 'canceled' ||
          e.code == 'web-context-canceled') {
        // user backed out — no error message
      } else {
        setState(() => _error = e.message ?? '$label sign-in failed.');
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _appleLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Center(
           child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                'assets/images/signin_illustration.png',
                height: 150,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 20),
              const Text('LexNLand',
                  style:
                      TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Buy or sell verified plots',
                  style: TextStyle(fontSize: 14, color: C.textMuted)),
              const SizedBox(height: 40),
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: C.errorBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_error!,
                      style: const TextStyle(color: C.error, fontSize: 13)),
                ),
                const SizedBox(height: 16),
              ],
              SizedBox(
                width: double.infinity,
                height: 54,
                child: OutlinedButton(
                  onPressed: (_loading || _appleLoading) ? null : _signInWithGoogle,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: C.border),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: C.primary))
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Text('G',
                                style: TextStyle(
                                    color: Color(0xFF4285F4),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18)),
                            SizedBox(width: 12),
                            Text('Continue with Google',
                                style: TextStyle(
                                    color: C.textDark,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15)),
                          ],
                        ),
                ),
              ),
              if (_isIOS) ...[
                const SizedBox(height: 12),
                // Apple's HIG: black button, Apple logo, "Sign in with Apple".
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed:
                        (_loading || _appleLoading) ? null : _signInWithApple,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _appleLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.4, color: Colors.white))
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.apple, size: 22),
                              SizedBox(width: 10),
                              Text('Sign in with Apple',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15)),
                            ],
                          ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextButton(
                onPressed: (_loading || _appleLoading)
                    ? null
                    : () => showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(20))),
                          builder: (_) => const _EmailSignInSheet(),
                        ),
                child: const Text('Sign in with email',
                    style: TextStyle(
                        color: C.textMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 18),
              const LegalLinksText(
                prefix: 'By continuing, you agree to our ',
                links: [
                  ('Terms of Use', Legal.terms),
                  ('Privacy Policy', Legal.privacy),
                ],
                suffix: '.',
                textColor: C.textMuted,
                linkColor: C.primary,
                fontSize: 12,
                textAlign: TextAlign.center,
              ),
            ],
          ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Email + password sign-in for accounts that have a password (e.g. the
/// App Store / Play Store reviewer demo accounts). New users sign up with
/// Google or Apple.
class _EmailSignInSheet extends StatefulWidget {
  const _EmailSignInSheet();
  @override
  State<_EmailSignInSheet> createState() => _EmailSignInSheetState();
}

class _EmailSignInSheetState extends State<_EmailSignInSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _asOwner = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim().toLowerCase();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_asOwner) {
        final data = await ApiService.login(email: email, password: password);
        if (data['token'] == null) {
          throw Exception(data['requiresVerification'] == true
              ? 'Please verify your email first, or continue with Google.'
              : (data['message'] ?? 'Sign-in failed.'));
        }
        await prefs.setString(kActiveRoleKey, 'owner');
        final me = await ApiService.getMe();
        if (!mounted) return;
        own.routeAfterAuth(context, me['owner'] as Map<String, dynamic>?);
      } else {
        final data = await Api.login(email: email, password: password);
        if (data['token'] == null) {
          throw Exception(data['message'] ?? 'Sign-in failed.');
        }
        await prefs.setString(kActiveRoleKey, 'customer');
        final me = await Api.getMe();
        if (!mounted) return;
        cust.routeAfterAuth(context, me['customer'] as Map<String, dynamic>?);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Sign in with email',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('For accounts that have a password.',
              style: TextStyle(fontSize: 13, color: C.textMuted)),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Buyer')),
              ButtonSegment(value: true, label: Text('Plot owner')),
            ],
            selected: {_asOwner},
            onSelectionChanged:
                _busy ? null : (v) => setState(() => _asOwner = v.first),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'Email', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: _obscure,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Password',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!,
                style: const TextStyle(color: C.error, fontSize: 13)),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _busy ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: C.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: Colors.white))
                  : const Text('Sign in',
                      style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
