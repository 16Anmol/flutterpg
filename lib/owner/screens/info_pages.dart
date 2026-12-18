import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

// Shared layout for static info pages.
class _InfoPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _InfoPage({required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children),
          ),
        ),
      );
}

Widget _h(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(t,
          style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark)),
    );

Widget _p(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(t,
          style: const TextStyle(
              fontSize: 14, color: AppColors.textMuted, height: 1.55)),
    );

// ─────────────────────────────────────────────────────────────
class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key});
  @override
  Widget build(BuildContext context) => _InfoPage(title: 'About Us', children: [
        _p('LexNLand helps plot owners list their land and reach genuine buyers directly. As an owner, you can publish verified plot listings, manage them, and chat with interested buyers — all from one app.'),
        _h('What you can do'),
        _p('• List your plots with photos, pricing and location.\n'
            '• Get your listings verified for buyer trust.\n'
            '• Chat directly with interested buyers.\n'
            '• Track your listings and account status.'),
        _h('Our Mission'),
        _p('To give plot owners a safe, direct and easy way to sell, without depending on middlemen.'),
        _h('Get in touch'),
        _p('Have a question or feedback? Use the Contact Us option in your profile and our team will be happy to help.'),
      ]);
}

// Terms, Privacy and Refund policies are web pages now (lib/legal/legal.dart),
// so the app, the website and the store listings always show the same text.
