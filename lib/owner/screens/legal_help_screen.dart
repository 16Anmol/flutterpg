import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../legal/legal.dart';
import '../services/api_service.dart';
import 'legal_cases_screen.dart';
import 'case_chat_screen.dart';

/// "Ask a Lawyer" — reachable from the owner app.
///
/// Shows THIS PERSON's legal queries (matched server-side by their email), so
/// whatever they raised from the owner app appears here too — one inbox, not a
/// per-app split. Lets them raise a new query or follow up on an old one.
class LegalHelpScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const LegalHelpScreen({super.key, this.user});

  @override
  State<LegalHelpScreen> createState() => _LegalHelpScreenState();
}

class _LegalHelpScreenState extends State<LegalHelpScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _queries = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = await ApiService.myLegalQueries();
      if (mounted) setState(() => _queries = q);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _compose() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _ComposeQueryScreen(user: widget.user),
      ),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Legal Help'),
        actions: [
          IconButton(
            tooltip: 'My legal cases',
            icon: const Icon(Icons.folder_shared_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LegalCasesScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        onPressed: _compose,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('New query', style: TextStyle(color: Colors.white)),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _error != null
                ? _errorView()
                : _queries.isEmpty
                    ? _emptyView()
                    : _list(),
      ),
    );
  }

  Widget _list() => ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: _queries.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          if (i == 0) {
            // No separate "paid service" entry: the client just asks, and the
            // lawyer decides what paid work (if any) is needed and prices it.
            return Column(children: [
              _intro(),
              const SizedBox(height: 10),
              const LegalDisclaimer(
                  textColor: AppColors.textMuted, borderColor: AppColors.border),
            ]);
          }
          final q = _queries[i - 1] as Map<String, dynamic>;
          return _QueryCard(query: q, onTap: () => _open(q));
        },
      );

  Widget _intro() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.gavel_rounded, color: AppColors.primaryDark, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'All your legal queries in one place — a verified lawyer will '
              'respond. Contact details stay private.',
              style: TextStyle(fontSize: 12.5, color: AppColors.primaryDark, height: 1.4),
            ),
          ),
        ]),
      );

  Future<void> _open(Map<String, dynamic> q) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _QueryThreadScreen(query: q)),
    );
    _load();
  }

  Widget _emptyView() => ListView(
        children: [
          const SizedBox(height: 120),
          const Icon(Icons.gavel_rounded, size: 64, color: AppColors.textLight),
          const SizedBox(height: 16),
          const Center(
            child: Text('No legal queries yet',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark)),
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Have a property-related legal question? Raise it here. A verified '
              'lawyer will answer and, if paid work is needed, send you a price.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, height: 1.4),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: LegalDisclaimer(
                textColor: AppColors.textMuted, borderColor: AppColors.border),
          ),
        ],
      );

  Widget _errorView() => ListView(
        children: [
          const SizedBox(height: 140),
          const Icon(Icons.wifi_off_rounded, size: 52, color: AppColors.textLight),
          const SizedBox(height: 12),
          Center(
            child: Text(_error ?? 'Something went wrong',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted)),
          ),
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton(
                onPressed: _load, child: const Text('Try again')),
          ),
        ],
      );
}

// ── Query card ──────────────────────────────────────────────
class _QueryCard extends StatelessWidget {
  final Map<String, dynamic> query;
  final VoidCallback onTap;
  const _QueryCard({required this.query, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = (query['status'] ?? 'open').toString();
    final from = (query['raisedFrom'] ?? '').toString();
    final replies = (query['replies'] as List?) ?? const [];
    final subject = (query['subject'] ?? '').toString();
    final message = (query['message'] ?? '').toString();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                subject.isEmpty
                    ? (message.length > 40 ? '${message.substring(0, 40)}…' : message)
                    : subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark),
              ),
            ),
            _statusChip(status),
          ]),
          if (_price(query) != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                const Icon(Icons.request_quote_outlined,
                    size: 14, color: AppColors.warning),
                const SizedBox(width: 4),
                Text(_price(query)!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warning)),
              ]),
            ),
          const SizedBox(height: 6),
          Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(children: [
            // The "raised from" tag — display only. Shows the person WHY the
            // same list has both, without splitting it.
            if (from.isNotEmpty) ...[
              Icon(
                from == 'owner'
                    ? Icons.home_work_outlined
                    : Icons.person_outline,
                size: 13,
                color: AppColors.textLight,
              ),
              const SizedBox(width: 4),
              Text('from ${from == 'owner' ? 'Owner' : 'Customer'} app',
                  style: const TextStyle(fontSize: 11, color: AppColors.textLight)),
              const Spacer(),
            ] else
              const Spacer(),
            if (replies.isNotEmpty) ...[
              const Icon(Icons.forum_outlined, size: 13, color: AppColors.primary),
              const SizedBox(width: 4),
              Text('${replies.length}',
                  style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600)),
            ],
          ]),
        ]),
      ),
    );
  }

  // "Price received ₹X" / "Paid ₹X" for a query the lawyer turned into paid work.
  static String? _price(Map<String, dynamic> q) {
    final c = q['case'];
    if (c is! Map) return null;
    final amt = (c['quote'] is Map) ? (c['quote']['amount'] as num?)?.toInt() : null;
    if (amt == null) return null;
    final pay = (c['payment'] is Map) ? c['payment']['status'] : null;
    if (pay == 'held' || pay == 'released') return 'Paid ₹$amt · work in progress';
    if (c['status'] == 'quote_sent') return 'Price received: ₹$amt · tap to review';
    return null;
  }

  Widget _statusChip(String status) {
    final map = {
      'open': [AppColors.warning, const Color(0xFFFFF3E0), 'Open'],
      'assigned': [AppColors.primary, AppColors.primaryLight, 'With lawyer'],
      'answered': [AppColors.success, AppColors.successBg, 'Answered'],
      'closed': [AppColors.textMuted, const Color(0xFFF3F3F3), 'Closed'],
    };
    final s = map[status] ?? map['open']!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
          color: s[1] as Color, borderRadius: BorderRadius.circular(20)),
      child: Text(s[2] as String,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: s[0] as Color)),
    );
  }
}

// ── Compose new query ───────────────────────────────────────
class _ComposeQueryScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const _ComposeQueryScreen({this.user});

  @override
  State<_ComposeQueryScreen> createState() => _ComposeQueryScreenState();
}

class _ComposeQueryScreenState extends State<_ComposeQueryScreen> {
  final _subject = TextEditingController();
  final _message = TextEditingController();
  String? _service;
  bool _sending = false;

  // The 10 services from spec §3.
  static const _services = [
    ['', 'General / not sure'],
    ['registry', 'Registry'],
    ['sale-deed', 'Sale Deed'],
    ['agreement-to-sell', 'Agreement to Sell'],
    ['noc', 'NOC'],
    ['mutation', 'Mutation'],
    ['revenue-record-copy', 'Revenue Record Copy'],
    ['property-verification', 'Property Verification'],
    ['power-of-attorney', 'Power of Attorney'],
    ['legal-notice', 'Legal Notice'],
    ['other', 'Other'],
  ];

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_message.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please describe your query'),
          backgroundColor: AppColors.error));
      return;
    }
    setState(() => _sending = true);
    try {
      await ApiService.submitLegalQuery(
        message: _message.text.trim(),
        subject: _subject.text.trim(),
        serviceSlug: _service ?? '',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.error));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('New Legal Query')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('What do you need help with?',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark)),
            const SizedBox(height: 4),
            const Text(
                'A verified lawyer for your area will pick this up. Your contact '
                'details stay private.',
                style: TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 20),
            const Text('Service area',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _service ?? '',
              items: _services
                  .map((s) => DropdownMenuItem(
                      value: s[0], child: Text(s[1])))
                  .toList(),
              onChanged: (v) => setState(() => _service = v),
            ),
            const SizedBox(height: 14),
            const Text('Subject (optional)',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _subject,
              decoration: const InputDecoration(
                  hintText: 'e.g. Mutation after inheritance'),
            ),
            const SizedBox(height: 14),
            const Text('Your query',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _message,
              maxLines: 7,
              decoration: const InputDecoration(
                  hintText: 'Describe your situation in detail…'),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(_sending ? 'Sending…' : 'Submit query'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Thread view (read + follow up) ──────────────────────────
class _QueryThreadScreen extends StatefulWidget {
  final Map<String, dynamic> query;
  const _QueryThreadScreen({required this.query});

  @override
  State<_QueryThreadScreen> createState() => _QueryThreadScreenState();
}

class _QueryThreadScreenState extends State<_QueryThreadScreen> {
  late Map<String, dynamic> _q;
  final _reply = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _q = widget.query;
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _reply.text.trim();
    if (t.isEmpty) return;
    setState(() => _sending = true);
    try {
      final res = await ApiService.replyLegalQuery(_q['_id'].toString(), t);
      if (mounted) {
        setState(() {
          _q = (res['query'] as Map<String, dynamic>?) ?? _q;
          _reply.clear();
        });
        if (res['masked'] != null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Contact details are hidden in chat. Keep everything on LexNLand.'),
              backgroundColor: AppColors.warning));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.error));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  bool get _lawyerAnswered {
    final replies = (_q['replies'] as List?) ?? const [];
    return _q['lawyer'] != null ||
        replies.any((r) => (r['from'] ?? '') == 'lawyer');
  }

  bool get _chatStarted => _q['chatStarted'] == true;



  @override
  Widget build(BuildContext context) {
    final replies = (_q['replies'] as List?) ?? const [];
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          title: Text(
        (_q['subject'] ?? '').toString().isEmpty
            ? 'Legal Query'
            : _q['subject'].toString(),
      )),
      body: Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Original message
              _bubble(
                (_q['message'] ?? '').toString(),
                mine: true,
                label: 'You',
              ),
              for (final r in replies)
                _bubble(
                  (r['text'] ?? '').toString(),
                  mine: (r['from'] ?? '') == 'user',
                  label: (r['from'] ?? '') == 'lawyer'
                      ? 'Lawyer'
                      : (r['from'] ?? '') == 'admin'
                          ? 'Support'
                          : 'You',
                ),
              if (_q['case'] is Map) _paidWorkCard(_q['case'] as Map),
              if (replies.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 20),
                  child: Center(
                    child: Text('Waiting for a lawyer to respond…',
                        style: TextStyle(
                            color: AppColors.textMuted, fontStyle: FontStyle.italic)),
                  ),
                ),
            ],
          ),
        ),
        _bottomBar(),
      ]),
    );
  }

  // The lawyer decided this query needs paid work and sent a price.
  Widget _paidWorkCard(Map c) {
    final amt = (c['quote'] is Map) ? (c['quote']['amount'] as num?)?.toInt() : null;
    final days = (c['quote'] is Map) ? (c['quote']['days'] as num?)?.toInt() : null;
    final pay = (c['payment'] is Map) ? c['payment']['status'] : null;
    final paid = pay == 'held' || pay == 'released';
    if (amt == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: paid ? AppColors.successBg : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          paid ? 'Paid ₹$amt — your lawyer is working on it' : 'Your lawyer sent a price: ₹$amt',
          style: const TextStyle(
              fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.textDark),
        ),
        if (days != null && !paid)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'Done within $days day${days == 1 ? '' : 's'} of payment, or a full refund.',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
          ),
      ]),
    );
  }

  Future<void> _openCases() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const LegalCasesScreen()));
    if (!mounted) return;
    try {
      final res = await ApiService.getLegalQuery((_q['_id'] ?? '').toString());
      if (mounted && res['query'] is Map<String, dynamic>) {
        setState(() => _q = res['query'] as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  Widget _bottomBar() {
    // Price first, chat after. Once a lawyer has the query:
    //   no price yet → wait  ·  price sent → review & pay  ·  paid → chat
    final c = _q['case'] is Map ? _q['case'] as Map : null;
    final pay = (c?['payment'] is Map) ? c!['payment']['status'] : null;
    final paid = pay == 'held' || pay == 'released';
    if (!_chatStarted && (_lawyerAnswered || c != null)) {
      final Widget action;
      if (paid) {
        action = ElevatedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CaseChatScreen(
                caseObjectId: (c!['_id'] ?? '').toString(),
                title: (_q['subject'] ?? 'Legal work').toString(),
              ),
            ),
          ),
          icon: const Icon(Icons.chat_bubble_rounded, size: 18),
          label: const Text('Chat with your lawyer'),
        );
      } else if (c != null && c['status'] == 'quote_sent') {
        action = ElevatedButton.icon(
          onPressed: _openCases,
          icon: const Icon(Icons.request_quote_rounded, size: 18),
          label: const Text('Review price & pay'),
        );
      } else {
        action = const SizedBox.shrink();
      }
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: paid ? AppColors.successBg : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Icon(paid ? Icons.verified_user_rounded : Icons.lock_clock_rounded,
                    color: paid ? AppColors.success : AppColors.primaryDark, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    paid
                        ? 'Paid. Your lawyer is working on it — chat with them any time.'
                        : c != null && c['status'] == 'quote_sent'
                            ? 'Your lawyer sent a price. Chat opens after you accept it and pay.'
                            : 'A verified lawyer is reviewing your query and will send you a price. '
                                'Chat opens after you accept it and pay.',
                    style: TextStyle(
                        fontSize: 13,
                        color: paid ? AppColors.success : AppColors.primaryDark,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
            if (action is! SizedBox) ...[
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: action),
            ],
          ]),
        ),
      );
    }

    // State 2: chat is live — composer + the always-visible oversight note.
    if (_chatStarted) {
      return Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
              color: AppColors.primaryLight,
              child: const Text(
                '🔒 Monitored by LexNLand for safety · keep chat on-platform',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: AppColors.primaryDark),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _reply,
                    decoration:
                        const InputDecoration(hintText: 'Message the lawyer…'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send_rounded, color: AppColors.primary),
                ),
              ]),
            ),
          ]),
        ),
      );
    }

    // State 3: no lawyer yet — allow a follow-up on the original query.
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _reply,
              decoration: const InputDecoration(hintText: 'Add a follow-up…'),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.send_rounded, color: AppColors.primary),
          ),
        ]),
      ),
    );
  }

  Widget _bubble(String text, {required bool mine, required String label}) =>
      Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.72),
          decoration: BoxDecoration(
            color: mine ? AppColors.primary : AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: mine ? null : Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: mine ? Colors.white70 : AppColors.primaryDark)),
              const SizedBox(height: 3),
              Text(text,
                  style: TextStyle(
                      color: mine ? Colors.white : AppColors.textDark, height: 1.4)),
            ],
          ),
        ),
      );
}
