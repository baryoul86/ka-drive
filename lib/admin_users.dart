import 'package:flutter/material.dart';

import 'admin.dart';
import 'backend.dart';
import 'badges.dart';
import 'i18n.dart';
import 'register.dart';
import 'subscription.dart';
import 'tarifs.dart';
import 'theme.dart';

/// Espace administrateur : utilisateurs + tarifs.
class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('admin_space')),
          bottom: TabBar(
            indicatorColor: KA.gold,
            labelColor: KA.goldLight,
            unselectedLabelColor: KA.muted,
            tabs: [Tab(text: tr('users')), Tab(text: tr('payments')), Tab(text: tr('fares'))],
          ),
        ),
        body: const TabBarView(children: [UsersTab(), PaymentsTab(), AdminScreen(embedded: true)]),
      ),
    );
  }
}

Color statusColor(String s) => switch (s) {
      'approved' => const Color(0xFF6FCF97),
      'blocked' => KA.danger,
      'rejected' => KA.danger,
      _ => KA.gold,
    };

String statusLabel(String s) => tr('st_$s');

/// Liste des inscrits, avec recherche et filtres.
class UsersTab extends StatefulWidget {
  const UsersTab({super.key});
  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  List<Map<String, dynamic>> users = [];
  bool loading = true;
  String filter = 'all';
  String query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final u = await Backend.adminUsers();
      if (mounted) setState(() => users = u);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    final list = users.where((u) {
      final ok = switch (filter) {
        'passenger' => u['role'] == 'passenger',
        'driver' => u['role'] == 'driver',
        'pending' => u['role'] == 'driver' && u['status'] == 'pending',
        'blocked' => u['status'] == 'blocked',
        _ => true,
      };
      if (!ok) return false;
      if (q.isEmpty) return true;
      return '${u['full_name']} ${u['phone']} ${u['city']} ${u['plate'] ?? ''}'.toLowerCase().contains(q);
    }).toList();
    final drivers = users.where((u) => u['role'] == 'driver').length;
    final blocked = users.where((u) => u['status'] == 'blocked').length;
    final filters = {
      'all': tr('f_all'),
      'passenger': tr('f_passengers'),
      'driver': tr('f_drivers'),
      'pending': tr('f_pending'),
      'blocked': tr('f_blocked'),
    };
    return RefreshIndicator(
      color: KA.gold,
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        Row(children: [
          _stat(tr('users'), '${users.length}'),
          const SizedBox(width: 8),
          _stat(tr('f_drivers'), '$drivers'),
          const SizedBox(width: 8),
          _stat(tr('f_blocked'), '$blocked'),
        ]),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(
            hintText: tr('search_user'),
            prefixIcon: const Icon(Icons.search, color: KA.gold),
            filled: true,
            fillColor: KA.surface2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: filters.entries
                .map((e) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: filter == e.key,
                        selectedColor: KA.goldBorder,
                        onSelected: (_) => setState(() => filter = e.key),
                      ),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 12),
        if (loading)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: KA.gold)))
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(40),
            child: Text(tr('no_users'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
          )
        else
          ...list.map((u) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: UserTile(
                  user: u,
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => UserDetailScreen(user: u)));
                    _load();
                  },
                ),
              )),
      ]),
    );
  }

  Widget _stat(String label, String value) => Expanded(
        child: KCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: KA.muted)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: KA.goldLight)),
          ]),
        ),
      );
}

/// Photo privée chargée avec un lien temporaire.
class PrivatePhoto extends StatelessWidget {
  final String? path;
  final double size;
  final BoxShape shape;
  const PrivatePhoto({super.key, required this.path, this.size = 48, this.shape = BoxShape.circle});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: shape, color: KA.goldBorder, borderRadius: shape == BoxShape.rectangle ? BorderRadius.circular(12) : null),
      child: Icon(Icons.person, color: KA.gold, size: size * 0.5),
    );
    if (path == null) return placeholder;
    return FutureBuilder<String?>(
      future: Backend.photoUrl(path!),
      builder: (context, snap) {
        final url = snap.data;
        if (url == null) return placeholder;
        final img = Image.network(url, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder);
        return shape == BoxShape.circle ? ClipOval(child: img) : ClipRRect(borderRadius: BorderRadius.circular(12), child: img);
      },
    );
  }
}

class UserTile extends StatelessWidget {
  final Map<String, dynamic> user;
  final VoidCallback onTap;
  const UserTile({super.key, required this.user, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final photos = Map<String, dynamic>.from((user['photos'] ?? {}) as Map);
    final status = (user['status'] ?? 'pending').toString();
    final driver = user['role'] == 'driver';
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: KCard(
        child: Row(children: [
          PrivatePhoto(path: photos['profile_photo'] as String?),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((user['full_name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${user['phone'] ?? ''} · ${user['city'] ?? ''}', style: const TextStyle(fontSize: 12, color: KA.muted)),
              Text(driver ? '${tr('f_driver')} · ${user['car_model'] ?? ''} ${user['plate'] ?? ''}' : tr('f_passenger'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KA.muted)),
              if (driver) Padding(padding: const EdgeInsets.only(top: 4), child: LevelBadge(rides: (user['rides_count'] ?? 0) as int, size: 11)),
            ]),
          ),
          if (driver || status == 'blocked')
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: statusColor(status))),
              child: Text(statusLabel(status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: statusColor(status))),
            ),
        ]),
      ),
    );
  }
}

/// Fiche d'un utilisateur : photos, informations, approuver, bloquer.
class UserDetailScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const UserDetailScreen({super.key, required this.user});
  @override
  State<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends State<UserDetailScreen> {
  late String status = (widget.user['status'] ?? 'pending').toString();
  bool busy = false;
  int? rides;

  double? commissions;
  double? paid;
  List<Map<String, dynamic>> reviews = [];
  late DateTime? subUntil = DateTime.tryParse((widget.user['subscription_until'] ?? '').toString())?.toLocal();
  late bool subOff = widget.user['subscription_off'] == true;
  bool get subActive => !subOff && subUntil != null && subUntil!.isAfter(DateTime.now());

  Future<void> _sub(bool active, int days) async {
    try {
      final id = widget.user['id'] as String;
      await Backend.adminSetSubscription(id, active, days: days);
      final rows = await Backend.adminUsers();
      final u = rows.firstWhere((x) => x['id'] == id, orElse: () => widget.user);
      if (!mounted) return;
      setState(() {
        subUntil = DateTime.tryParse((u['subscription_until'] ?? '').toString())?.toLocal();
        subOff = u['subscription_off'] == true;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('saved'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
  }

  @override
  void initState() {
    super.initState();
    Backend.adminRideCount(widget.user['id'] as String).then((n) {
      if (mounted) setState(() => rides = n);
    }).catchError((_) {});
    if (widget.user['role'] == 'driver') _loadWallet();
    Backend.adminRatings(widget.user['id'] as String).then((r) {
      if (mounted) setState(() => reviews = r);
    }).catchError((_) {});
  }

  Future<void> _loadWallet() async {
    try {
      final id = widget.user['id'] as String;
      final r = await Backend.driverCompletedRides(id);
      final p = await Backend.myPayments(id);
      if (!mounted) return;
      setState(() {
        commissions = r.fold<double>(0, (s, x) => s + ((x['commission'] ?? 0) as num).toDouble());
        paid = p.fold<double>(0, (s, x) => s + ((x['amount'] ?? 0) as num).toDouble());
      });
    } catch (_) {}
  }

  Future<void> _addPayment() async {
    final ctrl = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KA.surface,
        title: Text(tr('add_payment')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('amount'), suffixText: 'MAD'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.trim().replaceAll(',', '.'))),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (v == null || v <= 0) return;
    try {
      await Backend.adminAddPayment(widget.user['id'] as String, v);
      await _loadWallet();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('saved'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
  }

  Future<void> _set(String s) async {
    if (s == 'blocked') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: KA.surface,
          title: Text(tr('block_confirm_title')),
          content: Text(tr('block_confirm_text')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: KA.danger, foregroundColor: KA.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('block')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => busy = true);
    try {
      await Backend.adminSetStatus(widget.user['id'] as String, s);
      if (mounted) setState(() => status = s);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final driver = u['role'] == 'driver';
    final photos = Map<String, dynamic>.from((u['photos'] ?? {}) as Map);
    final keys = shownPhotos(driver ? Role.driver : Role.passenger);
    final created = DateTime.tryParse((u['created_at'] ?? '').toString())?.toLocal();
    return Scaffold(
      appBar: AppBar(title: Text((u['full_name'] ?? '').toString())),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Center(child: PrivatePhoto(path: photos['profile_photo'] as String?, size: 110)),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: statusColor(status))),
              child: Text(statusLabel(status), style: TextStyle(fontWeight: FontWeight.w800, color: statusColor(status))),
            ),
          ),
          const SizedBox(height: 16),
          KCard(
            child: Column(children: [
              _line(tr('role'), driver ? tr('f_driver') : tr('f_passenger')),
              _line(tr('phone'), (u['phone'] ?? '').toString()),
              _line(tr('city'), (u['city'] ?? '').toString()),
              if (driver) _line(tr('car_model'), (u['car_model'] ?? '').toString()),
              if (driver) _line(tr('plate'), (u['plate'] ?? '').toString()),
              if (created != null)
                _line(tr('registered_on'),
                    '${created.day.toString().padLeft(2, '0')}/${created.month.toString().padLeft(2, '0')}/${created.year}'),
              _line(tr('trips'), rides == null ? '…' : '$rides'),
              _line(tr('rating'), '★ ${((u['rating_avg'] ?? 5) as num).toStringAsFixed(2)} (${u['rating_count'] ?? 0})'),
              if (driver) _line(tr('vehicle_type'), tr('cat_${u['vehicle_type'] ?? 'course'}')),
              if (driver && (u['car_color'] ?? '').toString().isNotEmpty) _line(tr('car_color'), '${u['car_color']}'),
            ]),
          ),
          if (driver) ...[
            const SizedBox(height: 16),
            KCard(
              goldEdge: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('my_subscription'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(subActive
                    ? '${tr('sub_active')} · ${tr('sub_until')} ${dmy(subUntil!)}'
                    : (subOff ? tr('sub_disabled') : tr('sub_inactive')),
                    style: TextStyle(fontWeight: FontWeight.w700, color: subActive ? const Color(0xFF6FCF97) : KA.danger)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
                      onPressed: () => _sub(true, Tarifs.instance.subscriptionDays),
                      child: Text('+${Tarifs.instance.subscriptionDays} ${tr('days')}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: subOff ? const Color(0xFF2E7D4F) : const Color(0xFF8A2A22), foregroundColor: Colors.white),
                      onPressed: () => _sub(subOff, 0),
                      child: Text(subOff ? tr('activate') : tr('deactivate')),
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            KCard(
              goldEdge: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('payments_admin'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                _line(tr('commissions_total'), commissions == null ? '…' : mad(commissions!)),
                _line(tr('paid_total'), paid == null ? '…' : mad(paid!)),
                _line(tr('balance'), (commissions == null || paid == null) ? '…' : mad(paid! - commissions!)),
                const SizedBox(height: 8),
                OutlineGoldButton(label: tr('add_payment'), icon: Icons.payments_outlined, onPressed: _addPayment),
              ]),
            ),
          ],
          if (reviews.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(tr('comments'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...reviews.map((rv) {
              final tags = ((rv['tags'] ?? []) as List).map((t) => tr(t.toString())).join(' · ');
              final c = (rv['comment'] ?? '').toString();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: KCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('★' * ((rv['stars'] ?? 0) as int), style: const TextStyle(color: KA.gold, fontSize: 16)),
                    if (tags.isNotEmpty) Text(tags, style: const TextStyle(color: KA.muted, fontSize: 12)),
                    if (c.isNotEmpty) Text(c),
                  ]),
                ),
              );
            }),
          ],
          const SizedBox(height: 16),
          Text(tr('photos_title'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.85,
            children: keys.map((k) {
              final path = photos[k] as String?;
              return InkWell(
                onTap: path == null
                    ? null
                    : () => Navigator.push(context, MaterialPageRoute(builder: (_) => PhotoViewer(path: path, title: tr(k)))),
                child: Column(children: [
                  Expanded(child: LayoutBuilder(builder: (_, c) => PrivatePhoto(path: path, size: c.maxWidth, shape: BoxShape.rectangle))),
                  const SizedBox(height: 4),
                  Text(tr(k), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KA.muted)),
                ]),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          if (busy)
            const Center(child: CircularProgressIndicator(color: KA.gold))
          else ...[
            if (driver && status != 'approved' && status != 'blocked')
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GoldButton(label: tr('approve'), icon: Icons.verified_outlined, onPressed: () => _set('approved')),
              ),
            if (status == 'blocked')
              OutlineGoldButton(label: tr('unblock'), icon: Icons.lock_open, onPressed: () => _set(driver ? 'approved' : 'pending'))
            else
              OutlineGoldButton(label: tr('block'), icon: Icons.block, color: KA.danger, onPressed: () => _set('blocked')),
          ],
        ]),
      ),
    );
  }

  Widget _line(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(a, style: const TextStyle(color: KA.muted)),
          const SizedBox(width: 12),
          Expanded(child: Text(b, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}

class PhotoViewer extends StatelessWidget {
  final String path, title;
  const PhotoViewer({super.key, required this.path, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder<String?>(
        future: Backend.photoUrl(path),
        builder: (context, snap) => snap.data == null
            ? const Center(child: CircularProgressIndicator(color: KA.gold))
            : InteractiveViewer(maxScale: 5, child: Center(child: Image.network(snap.data!))),
      ),
    );
  }
}

/// Écran affiché à un utilisateur bloqué.
class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.block, color: KA.danger, size: 72),
            const SizedBox(height: 16),
            Text(tr('blocked_title'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(tr('blocked_text'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted, height: 1.5)),
            const SizedBox(height: 28),
            OutlineGoldButton(
              label: tr('signout'),
              icon: Icons.logout,
              onPressed: () async {
                await Backend.signOut();
                if (context.mounted) Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
              },
            ),
          ]),
        ),
      ),
    );
  }
}

/// Paiements d'abonnement : saisir le code présenté par le chauffeur et confirmer.
class PaymentsTab extends StatefulWidget {
  const PaymentsTab({super.key});
  @override
  State<PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<PaymentsTab> {
  final code = TextEditingController();
  List<Map<String, dynamic>> pending = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await Backend.adminPendingCodes();
      if (mounted) setState(() => pending = p);
    } catch (_) {}
  }

  Future<void> _confirm(String c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KA.surface,
        title: Text(tr('confirm_payment')),
        content: Text('${tr('payment_code')} : ${codeText(c.replaceAll(RegExp(r'[^0-9]'), ''))}\n${tr('confirm_payment_text')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('confirm')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    try {
      final r = await Backend.adminConfirmCode(c);
      final until = DateTime.tryParse(r['until'].toString())?.toLocal();
      code.clear();
      await _load();
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: KA.surface,
            icon: const Icon(Icons.check_circle, color: Color(0xFF6FCF97), size: 48),
            title: Text(tr('payment_ok')),
            content: Text('${r['driver']} · ${r['phone']}\n${mad((r['amount'] as num).toDouble())}\n'
                '${tr('sub_until')} ${until == null ? '' : dmy(until)}'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('close')))],
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: KA.gold,
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        Text(tr('enter_code'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 8),
        TextField(
          controller: code,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 22, letterSpacing: 2, fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            hintText: '0000 0000 0000',
            prefixIcon: const Icon(Icons.qr_code_2, color: KA.gold),
            filled: true,
            fillColor: KA.surface2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 10),
        busy
            ? const Center(child: CircularProgressIndicator(color: KA.gold))
            : GoldButton(
                label: tr('confirm_payment'),
                icon: Icons.payments_outlined,
                onPressed: () {
                  if (code.text.replaceAll(RegExp(r'[^0-9]'), '').length == 12) _confirm(code.text);
                },
              ),
        const SizedBox(height: 22),
        Text('${tr('pending_codes')} (${pending.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 8),
        if (pending.isEmpty) Text(tr('no_pending_codes'), style: const TextStyle(color: KA.muted)),
        ...pending.map((p) {
          final d = (p['driver'] ?? {}) as Map;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _confirm(p['code'].toString()),
              child: KCard(
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${d['full_name'] ?? ''} · ${d['phone'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(codeText(p['code'].toString()), style: const TextStyle(color: KA.goldLight, letterSpacing: 1.5)),
                    ]),
                  ),
                  Text(mad((p['amount'] as num).toDouble()), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          );
        }),
      ]),
    );
  }
}
