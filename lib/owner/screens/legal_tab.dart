import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../legal/legal.dart';
import '../services/api_service.dart';
import 'legal_gate.dart';
import 'legal_help_screen.dart';

/// Bottom-nav "Lawyer" tab.
///
/// Paid (₹399 one-time, shared across the customer and owner apps by email):
///  • not unlocked → a short "what you get" page with an Unlock button
///  • unlocked     → the full Legal Help screen (queries, paid cases, chats)
class LegalTab extends StatefulWidget {
  /// True while this tab is the visible one — used to re-check access when
  /// the user switches to it (they may have paid from the other app).
  final bool isActive;
  const LegalTab({super.key, this.isActive = false});

  @override
  State<LegalTab> createState() => _LegalTabState();
}

class _LegalTabState extends State<LegalTab> {
  bool? _entitled; // null = not checked yet
  bool _checking = false;
  String? _error;
  int _fee = 399;
  Map<String, dynamic>? _user;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _check();
  }

  @override
  void didUpdateWidget(covariant LegalTab old) {
    super.didUpdateWidget(old);
    if (widget.isActive && !old.isActive && _entitled != true) _check();
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final entF = ApiService.legalEntitlement();
      final userF = ApiService.getSavedOwner();
      final ent = await entF;
      final user = await userF;
      if (!mounted) return;
      setState(() {
        _entitled = ent['entitled'] == true;
        _fee = (ent['fee'] as num?)?.toInt() ?? _fee;
        _user = user;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _unlock() async {
    final ok = await LegalGate.ensureAccess(context);
    if (ok && mounted) setState(() => _entitled = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_entitled == true) return LegalHelpScreen(user: _user);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Lawyer'), automaticallyImplyLeading: false),
      body: _entitled == null && _error == null
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? _errorView()
              : _locked(),
    );
  }

  Widget _locked() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(20)),
              child: const Icon(Icons.gavel_rounded,
                  color: AppColors.primaryDark, size: 40),
            ),
          ),
          const SizedBox(height: 18),
          const Text('Talk to a verified property lawyer',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.textDark)),
          const SizedBox(height: 8),
          const Text(
            'Ask legal questions about your plot, get answers from lawyers checked by '
            'LexNLand, and book paid services like registry, sale deed and mutation.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, height: 1.5, fontSize: 13.5),
          ),
          const SizedBox(height: 22),
          _point(Icons.verified_user_rounded, 'Lawyers verified by LexNLand',
              'Bar Council details checked before they can answer.'),
          _point(Icons.question_answer_rounded, 'Ask unlimited questions',
              'Your query goes straight to verified lawyers near you.'),
          _point(Icons.chat_rounded, 'Chat with your lawyer',
              'Private chat, monitored by LexNLand for your safety.'),
          _point(Icons.devices_rounded, 'Works in both apps',
              'Pay once — also unlocked in the LexNLand customer app with the same email.'),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _unlock,
              child: Text('Unlock for ₹$_fee (one-time)',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Paid legal services (registry, deeds, etc.) are charged separately per case.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppColors.textLight),
          ),
          const SizedBox(height: 18),
          const LegalDisclaimer(textColor: AppColors.textMuted, borderColor: AppColors.border),
        ],
      );

  Widget _point(IconData icon, String title, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border)),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark)),
              const SizedBox(height: 2),
              Text(sub,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textMuted, height: 1.35)),
            ]),
          ),
        ]),
      );

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.wifi_off_rounded, size: 52, color: AppColors.textLight),
            const SizedBox(height: 12),
            Text(_error ?? 'Something went wrong',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _check, child: const Text('Try again')),
          ]),
        ),
      );
}
