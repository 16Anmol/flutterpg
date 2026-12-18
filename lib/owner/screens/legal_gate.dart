import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../legal/legal.dart';
import '../services/api_service.dart';
import '../services/razorpay/razorpay_checkout.dart';

/// One-time ₹399 access gate for the legal service.
///
/// Entitlement is keyed by EMAIL on the backend, so paying once — from the
/// customer app OR the owner app — unlocks it in both. This helper only has to
/// ask the backend "is this person entitled?" and, if not, run checkout.
class LegalGate {
  /// Returns true if the person may proceed into the legal service (either
  /// already entitled, or they just paid successfully).
  static Future<bool> ensureAccess(BuildContext context) async {
    // 1. Already paid (from either app)? Go straight through.
    try {
      final ent = await ApiService.legalEntitlement();
      if (ent['entitled'] == true) return true;
    } catch (e) {
      _snack(context, e.toString().replaceAll('Exception: ', ''));
      return false;
    }

    // 2. Not entitled → show the paywall sheet. Returns true only after a
    //    verified payment.
    if (!context.mounted) return false;
    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PaywallSheet(),
    );
    return paid == true;
  }

  static void _snack(BuildContext context, String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.error));
  }
}

class _PaywallSheet extends StatefulWidget {
  const _PaywallSheet();

  @override
  State<_PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends State<_PaywallSheet> {
  bool _busy = false;
  int _fee = 399;

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      final order = await ApiService.legalCreateOrder();

      // Race guard: they paid elsewhere between the entitlement check and now.
      if (order['alreadyEntitled'] == true) {
        if (mounted) Navigator.pop(context, true);
        return;
      }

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

      if (result.cancelled) {
        setState(() => _busy = false);
        return;
      }
      if (!result.success) {
        _fail(result.error ?? 'Payment failed');
        return;
      }

      final verify = await ApiService.legalVerifyPayment(
        orderId: result.orderId ?? '',
        paymentId: result.paymentId ?? '',
        signature: result.signature ?? '',
      );
      if (verify['entitled'] == true) {
        if (mounted) Navigator.pop(context, true);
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
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.error));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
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
              color: AppColors.border, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.gavel_rounded, color: AppColors.primary, size: 30),
        ),
        const SizedBox(height: 16),
        const Text('Unlock Legal Services',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textDark)),
        const SizedBox(height: 8),
        Text(
          'One-time payment of ₹$_fee gives you access to verified property '
          'lawyers — ask questions, request services, and track your cases.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted, height: 1.5, fontSize: 13.5),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: AppColors.successBg, borderRadius: BorderRadius.circular(10)),
          child: Row(children: const [
            Icon(Icons.check_circle_rounded, color: AppColors.success, size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pay once — works across your customer and owner accounts.',
                style: TextStyle(
                    fontSize: 12.5, color: AppColors.success, fontWeight: FontWeight.w600),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 20),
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
                : Text('Pay ₹$_fee & unlock',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 8),
        const RefundPolicyNote(
            textColor: AppColors.textMuted, linkColor: AppColors.primary),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Maybe later',
              style: TextStyle(color: AppColors.textMuted)),
        ),
      ]),
    );
  }
}
