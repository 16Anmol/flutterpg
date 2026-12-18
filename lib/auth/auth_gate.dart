import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../customer/services/api_service.dart';
import '../customer/utils/onboarding.dart' as cust;
import '../owner/services/api_service.dart';
import '../owner/utils/onboarding.dart' as own;
import 'login_screen.dart';

/// Key that remembers which side the user last entered the app as.
const kActiveRoleKey = 'active_role';

/// Decides where to send the user on launch:
///  - returning customer  -> customer panel (or onboarding if incomplete)
///  - returning owner      -> owner details / payment / panel
///  - everyone else        -> the shared Google login
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    String? role = prefs.getString(kActiveRoleKey);

    final custToken = await Api.getToken();
    final ownerToken = await ApiService.getToken();
    role ??= custToken != null
        ? 'customer'
        : (ownerToken != null ? 'owner' : null);

    // ── Owner session ──
    if (role == 'owner' && ownerToken != null) {
      final cached = await ApiService.getSavedOwner();

      // Validate the token FIRST, before any profile-completeness decision.
      // A dead/expired token must send the user to login — never to the
      // Complete-Profile form (their account already exists; re-entering
      // details is pointless) and never briefly into the app.
      Map<String, dynamic>? owner = cached;
      bool tokenAlive = false;
      try {
        final me =
            await ApiService.getMe().timeout(const Duration(seconds: 20));
        final fresh = me['owner'] as Map<String, dynamic>?;
        if (fresh != null) {
          owner = fresh;
          await ApiService.saveOwner(fresh);
        }
        tokenAlive = true;
      } catch (e) {
        // Suspended or expired/invalid token → the session is over. Sign out
        // and go to login. This is the 400-days-later case: account exists,
        // token is dead, so just ask them to log in again.
        if (_isSuspended(e) || _isDeadToken(e)) {
          await ApiService.logout();
          if (mounted) _goLogin();
          return;
        }
        // Otherwise it's a transient blip (network / Render cold-start /
        // timeout). If we have a complete cached profile we can let an
        // established owner in offline; if not, we can't safely proceed.
        if (cached != null && own.isProfileComplete(cached)) {
          tokenAlive = true; // trust the cache for this launch only
        }
      }

      if (!mounted) return;
      if (tokenAlive && owner != null) {
        own.routeAfterAuth(context, owner);
      } else {
        _goLogin();
      }
      return;
    }

    // ── Customer session ──
    if (role == 'customer' && custToken != null) {
      Map<String, dynamic>? user = await Api.getUser();
      try {
        final me = await Api.getMe().timeout(const Duration(seconds: 8));
        final fresh = me['customer'] as Map<String, dynamic>?;
        if (fresh != null) user = fresh; // getMe already caches it
      } catch (e) {
        if (_isSuspended(e) || _isDeadToken(e)) {
          await Api.logout();
          if (mounted) _goLogin();
          return;
        }
      }
      if (!mounted) return;
      if (user != null) {
        cust.routeAfterAuth(context, user);
      } else {
        _goLogin();
      }
      return;
    }

    // ── No session → login ──
    if (!mounted) return;
    _goLogin();
  }

  bool _isSuspended(Object e) =>
      e.toString().toLowerCase().contains('suspend');

  /// An expired or invalid token means the stored session is dead. Limping on
  /// with it lands the user in a broken state (e.g. the profile form saving
  /// with a rejected token). Treat it like a sign-out → back to login.
  bool _isDeadToken(Object e) {
    final s = e.toString().toLowerCase();
    return s.contains('invalid token') ||
        s.contains('not authorized') ||
        s.contains('jwt expired') ||
        s.contains('token expired');
  }

  void _goLogin() {
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/images/logo_lexnland.png', width: 120),
            const SizedBox(height: 24),
            SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: c)),
          ],
        ),
      ),
    );
  }
}
