import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

// Shared layout for static info pages.
class _InfoPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _InfoPage({required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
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
              fontSize: 16, fontWeight: FontWeight.w800, color: C.textDark)),
    );

Widget _p(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(t,
          style:
              const TextStyle(fontSize: 14, color: C.textMuted, height: 1.55)),
    );

// ─────────────────────────────────────────────────────────────
class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key});
  @override
  Widget build(BuildContext context) => _InfoPage(title: 'About Us', children: [
        _p('LexNLand is a property platform that makes buying and selling plots simple, transparent and trustworthy. We connect verified plot owners with genuine buyers, so you can explore land listings, see real details, and talk directly to owners — all in one place.'),
        _h('Key Services'),
        _p('• Browse verified plots with photos, pricing and location.\n'
            '• Chat directly with plot owners, no middlemen.\n'
            '• Save your favourite plots for later.\n'
            '• Rate plots and share your experience.'),
        _h('Our Mission'),
        _p('To bring clarity and trust to land deals, giving every buyer and owner a safe, direct and easy way to do business.'),
        _h('Get in touch'),
        _p('Have a question or feedback? Use the Contact Us option in your profile and our team will be happy to help.'),
      ]);
}

// Terms, Privacy and Refund policies are web pages now (lib/legal/legal.dart),
// so the app, the website and the store listings always show the same text.
