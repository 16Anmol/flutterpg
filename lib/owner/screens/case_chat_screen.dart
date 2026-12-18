import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';

/// Chat between the client and the lawyer who accepted their paid case.
///
/// The lawyer side lives in the lawyer panel (/chat). LexNLand admin can see
/// the thread, pause it, or post as "LexNLand Support". Phone numbers and
/// emails are masked by the server before they are stored.
class CaseChatScreen extends StatefulWidget {
  final String caseObjectId; // Case _id
  final String title; // service name, for the app bar
  const CaseChatScreen(
      {super.key, required this.caseObjectId, required this.title});

  @override
  State<CaseChatScreen> createState() => _CaseChatScreenState();
}

class _CaseChatScreenState extends State<CaseChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  Map<String, dynamic>? _chat;
  bool _loading = true;
  String? _error;
  bool _sending = false;
  String? _since;
  Timer? _poll;

  bool get _frozen => _chat?['isFrozen'] == true;
  bool get _closed => _chat?['isClosed'] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService.caseChat(widget.caseObjectId);
      if (!mounted) return;
      setState(() {
        _chat = res['chat'] as Map<String, dynamic>?;
        _messages
          ..clear()
          ..addAll(((res['messages'] as List?) ?? [])
              .cast<Map<String, dynamic>>());
        _since = res['serverTime'] as String?;
      });
      _scrollToBottom();
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _pollNew());
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pollNew() async {
    if (_since == null) return;
    try {
      final res = await ApiService.caseChatPoll(widget.caseObjectId, _since!);
      if (!mounted) return;
      final fresh =
          ((res['messages'] as List?) ?? []).cast<Map<String, dynamic>>();
      setState(() {
        for (final m in fresh) {
          if (!_messages.any((x) => x['_id'] == m['_id'])) _messages.add(m);
        }
        _since = res['serverTime'] as String? ?? _since;
        if (_chat != null) {
          _chat!['isFrozen'] = res['isFrozen'] == true;
          _chat!['isClosed'] = res['isClosed'] == true;
        }
      });
      if (fresh.isNotEmpty) _scrollToBottom();
    } catch (_) {/* transient — try again next tick */}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 80,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send({List<int>? bytes, String? fileName}) async {
    final text = _ctrl.text.trim();
    if (text.isEmpty && bytes == null) return;
    setState(() => _sending = true);
    try {
      final res = await ApiService.sendCaseMessage(widget.caseObjectId,
          text: text, fileBytes: bytes, fileName: fileName);
      final msg = res['message'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() {
        if (msg != null && !_messages.any((x) => x['_id'] == msg['_id'])) {
          _messages.add(msg);
        }
        _ctrl.clear();
      });
      _scrollToBottom();
      if (res['masked'] != null) {
        _snack('Phone numbers / emails were hidden. Please keep contact in this chat.',
            AppColors.warning);
      }
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), AppColors.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    try {
      final xf = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (xf == null) return;
      await _send(bytes: await xf.readAsBytes(), fileName: xf.name);
    } catch (e) {
      _snack('Could not attach: $e', AppColors.error);
    }
  }

  Future<void> _report() async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report this chat'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
              hintText: 'Tell us what went wrong (optional)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Report')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ApiService.reportCaseChat(widget.caseObjectId,
          reason: reasonCtrl.text.trim());
      _snack(res['message']?.toString() ?? 'Reported.', AppColors.success);
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), AppColors.error);
    }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    final lawyer = _chat?['lawyer'] as Map<String, dynamic>?;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(lawyer?['name']?.toString() ?? 'Your lawyer',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          Text(
            [widget.title, _chat?['caseId']?.toString() ?? '']
                .where((s) => s.isNotEmpty)
                .join(' · '),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w400),
          ),
        ]),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => v == 'report' ? _report() : null,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('Report chat')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? _errorView()
              : Column(children: [
                  _notice(),
                  Expanded(
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => _bubble(_messages[i]),
                    ),
                  ),
                  _composer(),
                ]),
    );
  }

  Widget _notice() => Container(
        width: double.infinity,
        color: AppColors.primaryLight,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: const Row(children: [
          Icon(Icons.shield_outlined, size: 15, color: AppColors.primaryDark),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Monitored by LexNLand for your safety. Contact details are hidden automatically.',
              style: TextStyle(fontSize: 11.5, color: AppColors.primaryDark),
            ),
          ),
        ]),
      );

  Widget _bubble(Map<String, dynamic> m) {
    final type = m['senderType']?.toString() ?? '';
    final text = m['text']?.toString() ?? '';
    final fileUrl = m['fileUrl']?.toString();
    final fileName = m['fileName']?.toString() ?? '';

    if (type == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 24),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 12, color: AppColors.textMuted, height: 1.4)),
      );
    }

    final mine = type == 'customer';
    final admin = type == 'admin';
    final bg = mine
        ? AppColors.primary
        : admin
            ? const Color(0xFFFFF8E1)
            : AppColors.card;
    final fg = mine ? Colors.white : AppColors.textDark;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 4),
            bottomRight: Radius.circular(mine ? 4 : 14),
          ),
          border: mine ? null : Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (admin)
            const Padding(
              padding: EdgeInsets.only(bottom: 3),
              child: Text('🛡️ LexNLand Support',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warning)),
            ),
          if (text.isNotEmpty)
            Text(text, style: TextStyle(color: fg, fontSize: 14, height: 1.35)),
          if (fileUrl != null && fileUrl.isNotEmpty)
            InkWell(
              onTap: () => launchUrl(Uri.parse(fileUrl),
                  mode: LaunchMode.externalApplication),
              child: Padding(
                padding: EdgeInsets.only(top: text.isEmpty ? 0 : 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.attach_file_rounded, size: 16, color: fg),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(fileName.isEmpty ? 'Attachment' : fileName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: fg,
                            fontSize: 13,
                            decoration: TextDecoration.underline)),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 3),
          Text(_time(m['createdAt']?.toString()),
              style: TextStyle(
                  fontSize: 10,
                  color: mine ? Colors.white70 : AppColors.textLight)),
        ]),
      ),
    );
  }

  String _time(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day}/${d.month} $h:$mm ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  Widget _composer() {
    if (_closed || _frozen) {
      return Container(
        width: double.infinity,
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(
            16, 14, 16, MediaQuery.of(context).padding.bottom + 14),
        child: Text(
          _closed
              ? 'This case is closed. The chat is read-only.'
              : 'This chat is temporarily paused by LexNLand support.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      );
    }
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
          8, 8, 8, MediaQuery.of(context).padding.bottom + 8),
      child: Row(children: [
        IconButton(
          tooltip: 'Attach photo of a document',
          onPressed: _sending ? null : _attach,
          icon: const Icon(Icons.attach_file_rounded, color: AppColors.textMuted),
        ),
        Expanded(
          child: TextField(
            controller: _ctrl,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Message your lawyer…',
              filled: true,
              fillColor: AppColors.background,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(width: 6),
        CircleAvatar(
          backgroundColor: AppColors.primary,
          child: _sending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : IconButton(
                  onPressed: () => _send(),
                  icon: const Icon(Icons.send_rounded,
                      color: Colors.white, size: 18),
                ),
        ),
      ]),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.chat_bubble_outline_rounded,
                size: 52, color: AppColors.textLight),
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
