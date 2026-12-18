import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import 'legal_cases_screen.dart';

/// Request a legal service. Pick a service → describe the matter → send.
/// No payment here: a verified lawyer reviews the details and sends a price;
/// the client pays LexNLand only after accepting that quote.
class RequestServiceScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const RequestServiceScreen({super.key, this.user});

  @override
  State<RequestServiceScreen> createState() => _RequestServiceScreenState();
}

class _RequestServiceScreenState extends State<RequestServiceScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _services = const [];
  Map<String, dynamic>? _selected;
  final _desc = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final city = widget.user?['city']?.toString();
      final s = await ApiService.legalServices(city: city);
      if (mounted) setState(() => _services = s);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final svc = _selected;
    if (svc == null) return;
    final user = widget.user ?? await ApiService.getSavedOwner() ?? {};
    final city = (user['city'] ?? '').toString();
    final state = (user['state'] ?? '').toString();
    if (city.isEmpty || state.isEmpty) {
      _snack('Please set your city and state in your profile first.');
      return;
    }

    if (_desc.text.trim().length < 15) {
      _snack('Describe your matter in a few lines so the lawyer can give you a price.');
      return;
    }

    setState(() => _sending = true);
    try {
      final created = await ApiService.legalCaseCreate(
        serviceSlug: svc['slug'].toString(),
        city: city,
        state: state,
        description: _desc.text.trim(),
      );

      if (!mounted) return;
      if (created['success'] == true) {
        // Replace this screen with the cases list so they can track it.
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LegalCasesScreen()),
        );
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(created['message']?.toString() ??
              "Request sent. A lawyer will review it and send you a price."),
          backgroundColor: AppColors.success,
        ));
      } else {
        _fail('Could not create your request.');
      }
    } catch (e) {
      _fail(e.toString().replaceAll('Exception: ', ''));
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    setState(() => _sending = false);
    _snack(msg);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.error));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Request a Service')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? _errorView()
              : Column(children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text('What do you need done?',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark)),
                        const SizedBox(height: 4),
                        const Text(
                          'Pick a service and describe your matter. A verified lawyer '
                          'reviews it and sends you a price. You pay only if you accept it.',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        ..._services.map((s) => _serviceTile(s as Map<String, dynamic>)),
                        if (_selected != null) ...[
                          const SizedBox(height: 16),
                          const Text('Describe your matter',
                              style: TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _desc,
                            maxLines: 5,
                            decoration: const InputDecoration(
                                hintText:
                                    'Plot location, size, what you need done, any problem with papers…'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_selected != null) _payBar(),
                ]),
    );
  }

  Widget _serviceTile(Map<String, dynamic> s) {
    final selected = _selected != null && _selected!['slug'] == s['slug'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => setState(() => _selected = s),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryLight : AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
                width: selected ? 1.5 : 1),
          ),
          child: Row(children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? AppColors.primary : AppColors.textLight,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s['name']?.toString() ?? '',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark)),
                    if ((s['description'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(s['description'].toString(),
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ]),
            ),
            // No fixed price shown: the lawyer quotes after reading the details.
          ]),
        ),
      ),
    );
  }

  Widget _payBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Row(children: [
            Icon(Icons.info_outline_rounded, size: 14, color: AppColors.textMuted),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'Nothing to pay now. You\'ll see the lawyer\'s price before paying.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Text('Send to lawyers'),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.wifi_off_rounded, size: 48, color: AppColors.textLight),
            const SizedBox(height: 12),
            Text(_error ?? 'Something went wrong',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _load, child: const Text('Try again')),
          ]),
        ),
      );
}
