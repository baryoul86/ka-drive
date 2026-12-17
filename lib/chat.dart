import 'dart:async';

import 'package:flutter/material.dart';

import 'backend.dart';
import 'i18n.dart';
import 'theme.dart';

/// Chat d'une course entre le passager et le chauffeur.
class ChatScreen extends StatefulWidget {
  final String rideId;
  final String otherName;
  const ChatScreen({super.key, required this.rideId, required this.otherName});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<Map<String, dynamic>> msgs = [];
  final input = TextEditingController();
  final scroll = ScrollController();
  Timer? timer;
  bool sending = false;

  static const quick = ['quick_coming', 'quick_here', 'quick_wait', 'quick_where'];

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final m = await Backend.messages(widget.rideId);
      if (!mounted) return;
      final grew = m.length != msgs.length;
      setState(() => msgs = m);
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
        });
      }
    } catch (_) {}
  }

  Future<void> _send([String? text]) async {
    final body = (text ?? input.text).trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await Backend.sendMessage(widget.rideId, body);
      if (text == null) input.clear();
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = Backend.user?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.otherName)),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: msgs.isEmpty
                ? Center(child: Text(tr('chat_empty'), style: const TextStyle(color: KA.muted)))
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.all(14),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) {
                      final m = msgs[i];
                      final mine = m['sender_id'] == me;
                      final at = DateTime.tryParse(m['created_at'].toString())?.toLocal();
                      return Align(
                        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                          decoration: BoxDecoration(
                            color: mine ? KA.gold : KA.surface2,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(m['body'].toString(), style: TextStyle(color: mine ? KA.black : KA.text, fontSize: 16)),
                            if (at != null)
                              Text('${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                                  style: TextStyle(fontSize: 10, color: mine ? const Color(0xAA0B0B0B) : KA.muted)),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: quick
                  .map((q) => Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ActionChip(label: Text(tr(q)), onPressed: () => _send(tr(q))),
                      ))
                  .toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: tr('message'),
                    filled: true,
                    fillColor: KA.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: sending ? null : () => _send(),
                style: IconButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Choix du motif d'annulation. Renvoie le motif ou null.
Future<String?> askCancelReason(BuildContext context, {required bool driver}) {
  final reasons = driver
      ? ['cr_client_absent', 'cr_too_far', 'cr_car_problem', 'cr_client_asked', 'cr_other']
      : ['cr_wait_long', 'cr_changed_mind', 'cr_wrong_address', 'cr_driver_asked', 'cr_other'];
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: KA.surface,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(tr('cancel_why'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
        ...reasons.map((r) => ListTile(title: Text(tr(r)), onTap: () => Navigator.pop(ctx, tr(r)))),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(tr('cancel_warning'), style: const TextStyle(color: KA.muted, fontSize: 12)),
        ),
      ]),
    ),
  );
}
