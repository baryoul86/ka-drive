import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'drawer.dart';
import 'i18n.dart';
import 'register.dart';
import 'tarifs.dart';
import 'theme.dart';

String dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
String codeText(String c) => c.replaceAllMapped(RegExp(r'.{4}'), (m) => '${m[0]} ').trim();

/// Mon abonnement : statut, code de paiement à présenter au bureau.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  Map<String, dynamic>? code;
  bool busy = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await Backend.refreshProfile();
      await Backend.loadTariffs();
      final c = await Backend.myPendingCode();
      if (mounted) setState(() => code = c);
    } catch (_) {}
  }

  Future<void> _generate() async {
    setState(() => busy = true);
    try {
      final c = await Backend.createPaymentCode();
      if (mounted) setState(() => code = c);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Profile.instance;
    final t = Tarifs.instance;
    final active = p.subscribed;
    final until = p.subscriptionUntil;
    final c = code;
    final exp = c == null ? null : DateTime.tryParse(c['expires_at'].toString())?.toLocal();
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_subscription'))),
      body: RefreshIndicator(
        color: KA.gold,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: active ? const Color(0xFF16261A) : const Color(0xFF2A1513),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: active ? const Color(0xFF6FCF97) : KA.danger),
            ),
            child: Row(children: [
              Icon(active ? Icons.verified : Icons.block, color: active ? const Color(0xFF6FCF97) : KA.danger, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(active ? tr('sub_active') : tr('sub_inactive'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  if (active && until != null) Text('${tr('sub_until')} ${dmy(until)} (${p.subscriptionDaysLeft} ${tr('days')})'),
                  if (!active) Text(tr('sub_inactive_text'), style: const TextStyle(color: KA.muted)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          KCard(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.calendar_month, color: KA.gold),
              const SizedBox(width: 10),
              Expanded(child: Text('${tr('sub_price')} : ${mad(t.subscriptionPrice)} / ${t.subscriptionDays} ${tr('days')}',
                  style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
          const SizedBox(height: 14),
          if (c != null) ...[
            KCard(
              goldEdge: true,
              padding: const EdgeInsets.all(18),
              child: Column(children: [
                Text(tr('payment_code'), style: const TextStyle(color: KA.muted)),
                const SizedBox(height: 8),
                SelectableText(codeText(c['code'].toString()),
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 2, color: KA.goldLight)),
                const SizedBox(height: 6),
                Text('${tr('amount')} : ${mad((c['amount'] as num).toDouble())}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                if (exp != null) Text('${tr('code_expires')} ${dmy(exp)}', style: const TextStyle(color: KA.muted)),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: c['code'].toString()));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('copied'))));
                  },
                  icon: const Icon(Icons.copy),
                  label: Text(tr('copy')),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            KCard(
              child: Text(tr('code_instructions'), style: const TextStyle(height: 1.6)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold)),
              const SizedBox(width: 10),
              Expanded(child: Text(tr('waiting_payment'), style: const TextStyle(color: KA.muted))),
            ]),
            const SizedBox(height: 16),
          ],
          busy
              ? const Center(child: CircularProgressIndicator(color: KA.gold))
              : GoldButton(label: c == null ? tr('generate_code') : tr('new_code'), icon: Icons.qr_code_2, onPressed: _generate),
          const SizedBox(height: 10),
          OutlineGoldButton(label: tr('support'), icon: Icons.support_agent, onPressed: openSupport),
        ]),
      ),
    );
  }
}
