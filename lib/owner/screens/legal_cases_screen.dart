import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../legal/legal.dart';
import '../services/api_service.dart';
import 'case_chat_screen.dart';
import '../services/razorpay/razorpay_checkout.dart';

/// Shows the customer's legal cases and lets them re-post one that expired
/// (no lawyer accepted within the expiry window).
class LegalCasesScreen extends StatefulWidget {
  const LegalCasesScreen({super.key});

  @override
  State<LegalCasesScreen> createState() => _LegalCasesScreenState();
}

class _LegalCasesScreenState extends State<LegalCasesScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _cases = const [];
  int _expireDays = 5;
  String? _reposting;
  String? _busyId; // case id with a payment / decline in flight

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
      final res = await ApiService.myLegalCases();
      if (mounted) {
        setState(() {
          _cases = (res['cases'] as List?) ?? [];
          _expireDays = (res['expireDays'] as int?) ?? 5;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _repost(String id) async {
    setState(() => _reposting = id);
    try {
      final res = await ApiService.repostLegalCase(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(res['message']?.toString() ??
              'Your request has been posted again.'),
          backgroundColor: AppColors.success,
        ));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.error,
        ));
      }
    } finally {
      if (mounted) setState(() => _reposting = null);
    }
  }

  // ── Quote actions ──────────────────────────────────────────
  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  Future<void> _payQuote(Map<String, dynamic> c) async {
    final id = (c['_id'] ?? '').toString();
    setState(() => _busyId = id);
    try {
      final order = await ApiService.quoteCreateOrder(id);
      final user = await ApiService.getSavedOwner() ?? {};
      final result = await openRazorpayCheckout(
        keyId: order['keyId'] as String,
        orderId: order['orderId'] as String,
        amount: (order['amount'] as num).toInt(),
        currency: (order['currency'] as String?) ?? 'INR',
        name: (user['name'] as String?) ?? '',
        email: (user['email'] as String?) ?? '',
        phone: (user['phone']?.toString()) ?? '',
      );
      if (result.cancelled) return;
      if (!result.success) {
        _snack(result.error ?? 'Payment failed', AppColors.error);
        return;
      }
      final res = await ApiService.quotePay(id,
          orderId: result.orderId ?? '',
          paymentId: result.paymentId ?? '',
          signature: result.signature ?? '');
      _snack(res['message']?.toString() ?? 'Payment received.', AppColors.success);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), AppColors.error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _declineQuote(Map<String, dynamic> c) async {
    final id = (c['_id'] ?? '').toString();
    final reasonCtrl = TextEditingController();
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Not happy with the price?',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark)),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                    hintText: 'Tell the lawyer why (optional)'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, 'revise'),
                child: const Text('Ask this lawyer for a new price'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, 'another_lawyer'),
                child: const Text('Find a different lawyer'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'cancel'),
                child: const Text('Cancel this request',
                    style: TextStyle(color: AppColors.error)),
              ),
            ]),
      ),
    );
    if (action == null) return;
    setState(() => _busyId = id);
    try {
      final res = action == 'cancel'
          ? await ApiService.cancelLegalCase(id, reason: reasonCtrl.text.trim())
          : await ApiService.quoteDecline(id,
              action: action, reason: reasonCtrl.text.trim());
      _snack(res['message']?.toString() ?? 'Done.', AppColors.success);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), AppColors.error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _cancel(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: const Text('Nothing has been charged. You can raise a new request any time.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cancel request',
                  style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok != true) return;
    final id = (c['_id'] ?? '').toString();
    setState(() => _busyId = id);
    try {
      final res = await ApiService.cancelLegalCase(id);
      _snack(res['message']?.toString() ?? 'Cancelled.', AppColors.success);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), AppColors.error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Widget _quoteCard(Map<String, dynamic> c) {
    final q = (c['quote'] is Map) ? c['quote'] as Map : const {};
    final amount = (q['amount'] as num?)?.toInt() ?? 0;
    final days = (q['days'] as num?)?.toInt();
    final note = (q['note'] ?? '').toString();
    final revision = (q['revision'] as num?)?.toInt() ?? 1;
    final busy = _busyId == (c['_id'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(revision > 1 ? 'Revised price from your lawyer' : 'Price from your lawyer',
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('₹$amount',
              style: const TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.textDark)),
          if (days != null) ...[
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('· done in $days day${days == 1 ? '' : 's'}',
                  style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            ),
          ],
        ]),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(note,
              style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.4)),
        ],
        const SizedBox(height: 10),
        if (days != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
                color: AppColors.successBg, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              const Icon(Icons.verified_rounded, size: 15, color: AppColors.success),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Deadline guarantee: not done within $days day${days == 1 ? '' : 's'} of payment → full ₹$amount refund, automatically.',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textDark, height: 1.35),
                ),
              ),
            ]),
          ),
        const Row(children: [
          Icon(Icons.lock_rounded, size: 13, color: AppColors.textMuted),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'You pay LexNLand, not the lawyer. We pay the lawyer after the work is done.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: busy ? null : () => _payQuote(c),
            child: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Text('Pay ₹$amount & start work'),
          ),
        ),
        const SizedBox(height: 8),
        const RefundPolicyNote(
            textColor: AppColors.textMuted, linkColor: AppColors.primary),
        const SizedBox(height: 4),
        Center(
          child: TextButton(
            onPressed: busy ? null : () => _declineQuote(c),
            child: const Text('Not happy with the price?'),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('My Legal Cases')),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _error != null
                ? _errorView()
                : _cases.isEmpty
                    ? _emptyView()
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                        itemCount: _cases.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) =>
                            _caseCard(_cases[i] as Map<String, dynamic>),
                      ),
      ),
    );
  }

  Widget _caseCard(Map<String, dynamic> c) {
    final status = (c['status'] ?? '').toString();
    final expired = status == 'unassigned_expired';
    final canRepost = c['canRepost'] == true;
    final service = (c['service'] is Map)
        ? (c['service']['name'] ?? '').toString()
        : (c['serviceSlug'] ?? '').toString();
    final caseId = (c['caseId'] ?? '').toString();
    final id = (c['_id'] ?? '').toString();
    final repostCount = (c['repostCount'] ?? 0) as int;
    final canChat = c['canChat'] == true;
    final unread = (c['chatUnread'] as num?)?.toInt() ?? 0;
    final lawyerName =
        (c['lawyer'] is Map) ? (c['lawyer']['name'] ?? '').toString() : '';
    final canPay = c['canPay'] == true;
    final canCancel = c['canCancel'] == true;
    final paidAmount = (c['payment'] is Map)
        ? ((c['payment']['amount'] as num?)?.toInt() ?? 0)
        : 0;
    final isPaid = (c['payment'] is Map) &&
        ['held', 'released'].contains(c['payment']['status']);
    final payStatus =
        (c['payment'] is Map) ? (c['payment']['status'] ?? '').toString() : '';
    final refunded = payStatus == 'refunded' || payStatus == 'refund_pending';
    final deadline = DateTime.tryParse((c['deadline'] ?? '').toString())?.toLocal();
    final deadlinePaused = c['deadlinePaused'] == true;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: expired ? AppColors.error.withValues(alpha: 0.3) : AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(service.isEmpty ? 'Legal service' : service,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark)),
          ),
          _statusChip(refunded && status == 'cancelled' ? 'refunded' : status),
        ]),
        const SizedBox(height: 4),
        Text(caseId,
            style: const TextStyle(
                fontSize: 12, color: AppColors.textMuted, fontFamily: 'monospace')),

        // Expired → the re-post call to action
        if (expired) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3F3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.schedule_rounded, size: 18, color: AppColors.error),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Your request has expired',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: AppColors.error, fontSize: 13.5)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                'No lawyer accepted this request within $_expireDays days. '
                'You can post it again to try afresh.',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.4),
              ),
              if (repostCount > 0) ...[
                const SizedBox(height: 4),
                Text('Re-posted $repostCount time${repostCount > 1 ? 's' : ''} so far.',
                    style: const TextStyle(fontSize: 11, color: AppColors.textLight)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: canRepost && _reposting != id ? () => _repost(id) : null,
                  icon: _reposting == id
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(_reposting == id ? 'Posting…' : 'Re-post request'),
                ),
              ),
            ]),
          ),
        ],

        // Lawyer reviewing the details → price coming
        if (status == 'lawyer_assigned' && !isPaid) ...[
          const SizedBox(height: 10),
          const Row(children: [
            Icon(Icons.edit_note_rounded, size: 16, color: AppColors.primary),
            SizedBox(width: 6),
            Expanded(
              child: Text('The lawyer is reviewing your details and will send a price.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            ),
          ]),
        ],

        // Quote waiting → pay LexNLand or decline
        if (canPay) _quoteCard(c),

        if (isPaid && paidAmount > 0) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.check_circle_rounded, size: 15, color: AppColors.success),
            const SizedBox(width: 6),
            Text('Paid ₹$paidAmount to LexNLand',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textDark)),
          ]),
          if (deadline != null &&
              (status == 'in_progress' || status == 'need_more_documents')) ...[
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.event_available_rounded,
                  size: 15, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  deadlinePaused
                      ? 'Deadline paused while the lawyer waits for your documents. Send them in the chat.'
                      : 'Due by ${_fmtDate(deadline)}. Not done by then = full refund.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              ),
            ]),
          ],
        ],

        if (refunded && paidAmount > 0) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: AppColors.successBg, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              const Icon(Icons.currency_rupee_rounded,
                  size: 16, color: AppColors.success),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  payStatus == 'refunded'
                      ? '₹$paidAmount refunded to your account (5–7 working days to show up).'
                      : '₹$paidAmount refund is being processed.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textDark),
                ),
              ),
            ]),
          ),
        ],

        // Lawyer on the case → chat with them
        if (canChat) ...[
          const SizedBox(height: 12),
          if (lawyerName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                const Icon(Icons.verified_user_rounded,
                    size: 15, color: AppColors.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Handled by $lawyerName',
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textDark)),
                ),
              ]),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CaseChatScreen(
                      caseObjectId: id,
                      title: service.isEmpty ? 'Legal service' : service,
                    ),
                  ),
                );
                _load(); // refresh unread badge
              },
              icon: const Icon(Icons.chat_rounded, size: 18),
              label: Text(unread > 0
                  ? 'Chat with lawyer · $unread new'
                  : 'Chat with lawyer'),
            ),
          ),
        ],

        // Still waiting → show time left before expiry
        if (status == 'waiting_for_lawyer' && c['expiresAt'] != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.hourglass_top_rounded, size: 15, color: AppColors.warning),
            const SizedBox(width: 6),
            Text(_expiryText(c['expiresAt'].toString()),
                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
          ]),
        ],

        // Cancel before paying (not shown while a quote card is up — it has its own)
        if (canCancel && !canPay && status != 'unassigned_expired')
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _busyId == id ? null : () => _cancel(c),
              child: const Text('Cancel request',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            ),
          ),
      ]),
    );
  }

  String _fmtDate(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  String _expiryText(String iso) {
    final exp = DateTime.tryParse(iso);
    if (exp == null) return 'Finding a lawyer…';
    final left = exp.difference(DateTime.now());
    if (left.isNegative) return 'Expiring shortly…';
    final days = left.inDays;
    if (days >= 1) return 'Finding a lawyer · expires in $days day${days > 1 ? 's' : ''}';
    return 'Finding a lawyer · expires in ${left.inHours}h';
  }

  Widget _statusChip(String status) {
    final map = {
      'waiting_for_lawyer': [AppColors.warning, const Color(0xFFFFF3E0), 'Finding lawyer'],
      'lawyer_assigned': [AppColors.primary, AppColors.primaryLight, 'Lawyer reviewing'],
      'quote_sent': [AppColors.warning, const Color(0xFFFFF3E0), 'Price received'],
      'in_progress': [AppColors.primary, AppColors.primaryLight, 'In progress'],
      'need_more_documents': [AppColors.warning, const Color(0xFFFFF3E0), 'Docs needed'],
      'completed': [AppColors.success, AppColors.successBg, 'Completed'],
      'cancelled': [AppColors.textMuted, const Color(0xFFF3F3F3), 'Cancelled'],
      'refunded': [AppColors.success, AppColors.successBg, 'Refunded'],
      'unassigned_expired': [AppColors.error, const Color(0xFFFFEBEE), 'Expired'],
    };
    final s = map[status] ?? [AppColors.textMuted, const Color(0xFFF3F3F3), status];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
          color: s[1] as Color, borderRadius: BorderRadius.circular(20)),
      child: Text(s[2] as String,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: s[0] as Color)),
    );
  }

  Widget _emptyView() => ListView(children: [
        const SizedBox(height: 120),
        const Icon(Icons.gavel_rounded, size: 64, color: AppColors.textLight),
        const SizedBox(height: 16),
        const Center(
          child: Text('No legal cases yet',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        ),
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 40),
          child: Text(
            'When you request a legal service, it shows up here. You\'ll see the '
            'lawyer\'s price here and pay only if you accept it.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, height: 1.4),
          ),
        ),
      ]);

  Widget _errorView() => ListView(children: [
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
          child: OutlinedButton(onPressed: _load, child: const Text('Try again')),
        ),
      ]);
}
