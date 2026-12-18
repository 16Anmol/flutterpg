import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../legal/legal.dart';
import '../services/api_service.dart';
import '../../owner/services/razorpay/razorpay_checkout.dart';

/// One-time ₹199 unlock for chatting with plot owners.
///
/// Customers pay once; after that they can start chats and send messages,
/// photos and voice notes to any owner. Reading old messages is always free,
/// and owners reply for free.
class ChatGate {
  /// Returns true if the customer may chat (already unlocked, or just paid).
  static Future<bool> ensureAccess(BuildContext context) async {
    try {
      final a = await Api.chatAccess();
      if (a['unlocked'] == true) return true;
    } catch (e) {
      _snack(context, e.toString().replaceAll('Exception: ', ''));
      return false;
    }
    if (!context.mounted) return false;
    return showPaywall(context);
  }

  /// Opens the paywall sheet directly. Returns true only after a verified
  /// payment (or if the server reports it's already unlocked).
  static Future<bool> showPaywall(BuildContext context, {int fee = 199}) async {
    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChatPaywallSheet(fee: fee),
    );
    return paid == true;
  }

  static void _snack(BuildContext context, String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: C.error));
  }
}

class _ChatPaywallSheet extends StatefulWidget {
  final int fee;
  const _ChatPaywallSheet({required this.fee});

  @override
  State<_ChatPaywallSheet> createState() => _ChatPaywallSheetState();
}

class _ChatPaywallSheetState extends State<_ChatPaywallSheet> {
  bool _busy = false;
  late int _fee = widget.fee;

  @override
  void initState() {
    super.initState();
    // Show the real fee from the server (it's configurable there).
    Api.chatAccess().then((a) {
      final f = (a['fee'] as num?)?.toInt();
      if (f != null && mounted) setState(() => _fee = f);
    }).catchError((_) {});
  }

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      final order = await Api.chatCreateOrder();
      if (order['alreadyUnlocked'] == true) {
        if (mounted) Navigator.pop(context, true);
        return;
      }

      final user = await Api.getUser() ?? {};
      final result = await openRazorpayCheckout(
        keyId: order['keyId'] as String,
        orderId: order['orderId'] as String,
        amount: (order['amount'] as num).toInt(),
        currency: (order['currency'] as String?) ?? 'INR',
        name: (user['name'] as String?) ?? '',
        email: (user['email'] as String?) ?? '',
        phone: (user['phone']?.toString()) ?? '',
      );

      if (result.cancelled) {
        setState(() => _busy = false);
        return;
      }
      if (!result.success) {
        _fail(result.error ?? 'Payment failed');
        return;
      }

      final verify = await Api.chatVerifyPayment(
        orderId: result.orderId ?? '',
        paymentId: result.paymentId ?? '',
        signature: result.signature ?? '',
      );
      if (verify['unlocked'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Chat unlocked 🎉'), backgroundColor: C.success));
          Navigator.pop(context, true);
        }
      } else {
        _fail('Payment could not be verified.');
      }
    } catch (e) {
      _fail(e.toString().replaceAll('Exception: ', ''));
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: C.error));
  }

  Widget _point(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(icon, size: 17, color: C.primary),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 13, color: C.textDark))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
              color: C.border, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: C.primaryLight, borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.chat_bubble_rounded,
              color: C.primaryDark, size: 30),
        ),
        const SizedBox(height: 16),
        const Text('Unlock Chat with Owners',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: C.textDark)),
        const SizedBox(height: 8),
        Text(
          'Pay ₹$_fee once to chat directly with plot owners on LexNLand.',
          textAlign: TextAlign.center,
          style:
              const TextStyle(color: C.textMuted, height: 1.5, fontSize: 13.5),
        ),
        const SizedBox(height: 16),
        _point(Icons.all_inclusive_rounded,
            'One-time payment, no subscription'),
        _point(Icons.people_alt_rounded, 'Chat with every plot owner'),
        _point(Icons.photo_camera_rounded, 'Send messages, photos and voice notes'),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _busy ? null : _pay,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Text('Pay ₹$_fee & unlock chat',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 8),
        const RefundPolicyNote(
            textColor: C.textMuted, linkColor: C.primary),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child:
              const Text('Maybe later', style: TextStyle(color: C.textMuted)),
        ),
      ]),
    );
  }
}
