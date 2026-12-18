import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../customer/services/api_service.dart' show Api;

/// Links to the public policy pages served by the backend at /legal/*.
/// The same URLs go in the Play Console and App Store Connect.
///
/// Override with --dart-define=LEGAL_BASE_URL=https://lexnland.com/legal
/// once the pages move to the website; otherwise they come from the
/// backend set in API_BASE_URL.
class Legal {
  static const _override = String.fromEnvironment('LEGAL_BASE_URL');

  static String get base =>
      _override.isNotEmpty ? _override : '${Api.mediaBase}/legal';

  static const terms = 'terms';
  static const privacy = 'privacy';
  static const refund = 'refund';
  static const contact = 'contact';
  static const deleteAccount = 'delete-account';

  static Future<void> open(BuildContext context, String slug) async {
    final uri = Uri.parse('$base/$slug');
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    } catch (_) {}
    if (!ok) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the page. Visit $uri')));
    }
  }
}

/// Text with tappable policy links, e.g.
///   LegalLinksText(prefix: 'I agree to the ', links: [terms, privacy])
class LegalLinksText extends StatefulWidget {
  final String prefix;
  final List<(String label, String slug)> links;
  final String suffix;
  final Color textColor;
  final Color linkColor;
  final double fontSize;
  final TextAlign textAlign;

  const LegalLinksText({
    super.key,
    required this.prefix,
    required this.links,
    this.suffix = '',
    this.textColor = const Color(0xFF6B6B6B),
    this.linkColor = const Color(0xFF1E5EFF),
    this.fontSize = 13,
    this.textAlign = TextAlign.start,
  });

  @override
  State<LegalLinksText> createState() => _LegalLinksTextState();
}

class _LegalLinksTextState extends State<LegalLinksText> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final spans = <InlineSpan>[];
    for (var i = 0; i < widget.links.length; i++) {
      final (label, slug) = widget.links[i];
      final rec = TapGestureRecognizer()
        ..onTap = () => Legal.open(context, slug);
      _recognizers.add(rec);
      if (i > 0) {
        spans.add(TextSpan(
            text: i == widget.links.length - 1 ? ' and ' : ', '));
      }
      spans.add(TextSpan(
        text: label,
        recognizer: rec,
        style: TextStyle(
            color: widget.linkColor,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline),
      ));
    }
    return Text.rich(
      TextSpan(
        text: widget.prefix,
        style: TextStyle(
            color: widget.textColor, fontSize: widget.fontSize, height: 1.4),
        children: [...spans, TextSpan(text: widget.suffix)],
      ),
      textAlign: widget.textAlign,
    );
  }
}

/// One line under a Pay button: "By paying you agree to our Refund Policy."
class RefundPolicyNote extends StatelessWidget {
  final String text;
  final Color textColor;
  final Color linkColor;
  final TextAlign textAlign;
  const RefundPolicyNote({
    super.key,
    this.text = 'By paying you agree to our ',
    this.textColor = const Color(0xFF6B6B6B),
    this.linkColor = const Color(0xFF1E5EFF),
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) => LegalLinksText(
        prefix: text,
        links: const [('Refund Policy', Legal.refund)],
        suffix: '.',
        textColor: textColor,
        linkColor: linkColor,
        fontSize: 12,
        textAlign: textAlign,
      );
}

/// Shown on the Lawyer tab.
class LegalDisclaimer extends StatelessWidget {
  final Color textColor;
  final Color borderColor;
  const LegalDisclaimer({
    super.key,
    this.textColor = const Color(0xFF6B6B6B),
    this.borderColor = const Color(0xFFE5E5E5),
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline_rounded, size: 18, color: textColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'LexNLand is not a law firm and does not give legal advice. '
              'Legal work is done by independent, verified advocates. '
              'Always pay through the app — never pay a lawyer directly.',
              style: TextStyle(fontSize: 12, color: textColor, height: 1.45),
            ),
          ),
        ]),
      );
}

/// Asks the user to type DELETE, then runs [onDelete].
/// Returns true when the account was deleted.
Future<bool> confirmDeleteAccount(
  BuildContext context, {
  required Future<void> Function() onDelete,
  required String whatGoes,
}) async {
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(onDelete: onDelete, whatGoes: whatGoes),
  );
  return deleted == true;
}

class _DeleteAccountDialog extends StatefulWidget {
  final Future<void> Function() onDelete;
  final String whatGoes;
  const _DeleteAccountDialog({required this.onDelete, required this.whatGoes});
  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _typed => _ctrl.text.trim().toUpperCase() == 'DELETE';

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDelete();
      if (mounted) Navigator.pop(context, true);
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
    const red = Color(0xFFB42318);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('Delete account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This is permanent. ${widget.whatGoes} '
              'Payment records are kept as the law requires.',
              style: const TextStyle(fontSize: 14, height: 1.45),
            ),
            const SizedBox(height: 14),
            const Text('Type DELETE to confirm',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _ctrl,
              enabled: !_busy,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'DELETE',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: red, fontSize: 13)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        TextButton(
          onPressed: (_typed && !_busy) ? _go : null,
          style: TextButton.styleFrom(foregroundColor: red),
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Delete forever'),
        ),
      ],
    );
  }
}
