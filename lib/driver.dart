import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'admin_users.dart';
import 'backend.dart';
import 'geo.dart';
import 'i18n.dart';
import 'real_map.dart';
import 'register.dart';
import 'ride.dart';
import 'tarifs.dart';
import 'theme.dart';

LatLng _pt(Map<String, dynamic> r, String p) => LatLng((r['${p}_lat'] as num).toDouble(), (r['${p}_lng'] as num).toDouble());

/// 6 · Chauffeur : demandes réelles des passagers à proximité.
class DriverHome extends StatefulWidget {
  const DriverHome({super.key});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  static const maxKm = 25.0; // rayon des demandes affichées
  bool online = true;
  LatLng? me;
  String? gpsError;
  StreamSubscription<LatLng>? posSub;
  Timer? timer;
  List<Map<String, dynamic>> requests = [];
  Map<String, int> myOffers = {};
  List<Map<String, dynamic>> completed = [];
  bool inTrip = false;
  String? sending;

  @override
  void initState() {
    super.initState();
    Backend.loadTariffs();
    _startGps();
    _poll();
    timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
  }

  @override
  void dispose() {
    timer?.cancel();
    posSub?.cancel();
    if (me != null && Backend.ready) {
      Backend.updateDriverLocation(me!.latitude, me!.longitude, false).catchError((_) {});
    }
    super.dispose();
  }

  Future<void> _startGps() async {
    setState(() => gpsError = null);
    try {
      final r = await currentPosition();
      if (!mounted) return;
      if (r.error != null) {
        setState(() => gpsError = r.error);
        return;
      }
      setState(() => me = r.position);
      _push();
      posSub?.cancel();
      posSub = positionStream().listen((p) {
        if (!mounted) return;
        setState(() => me = p);
        _push();
      });
    } catch (_) {
      if (mounted) setState(() => gpsError = 'service_off');
    }
  }

  void _push() {
    final p = me;
    if (p == null || !Backend.ready) return;
    Backend.updateDriverLocation(p.latitude, p.longitude, online).catchError((_) {});
  }

  Future<void> _poll() async {
    if (!Backend.ready || inTrip) return;
    try {
      final active = await Backend.myActiveDriverRide();
      if (!mounted) return;
      if (active != null) {
        _openTrip(active);
        return;
      }
      final done = await Backend.myCompletedRides();
      List<Map<String, dynamic>> list = [];
      Map<String, int> mine = {};
      if (online) {
        list = await Backend.searchingRides();
        mine = await Backend.myPendingOffers();
        if (me != null) {
          const d = Distance();
          list = list.where((r) => d.as(LengthUnit.Kilometer, me!, _pt(r, 'from')) <= maxKm).toList()
            ..sort((a, b) => d.as(LengthUnit.Meter, me!, _pt(a, 'from')).compareTo(d.as(LengthUnit.Meter, me!, _pt(b, 'from'))));
        }
      }
      if (mounted) {
        setState(() {
          requests = list;
          myOffers = mine;
          completed = done;
        });
      }
    } catch (_) {}
  }

  void _openTrip(Map<String, dynamic> ride) {
    inTrip = true;
    Navigator.push(context, MaterialPageRoute(builder: (_) => DriverTripScreen(rideId: ride['id'] as String))).then((_) {
      inTrip = false;
      _poll();
    });
  }

  Future<void> _offer(Map<String, dynamic> r, int price) async {
    setState(() => sending = r['id'] as String);
    try {
      await Backend.makeOffer(r['id'] as String, price);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('offer_sent')} : ${mad(price)}')));
    } catch (e) {
      final t = e.toString();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.contains('plus disponible') ? tr('ride_taken') : '${tr('error')} : $e')));
      }
    }
    if (mounted) setState(() => sending = null);
    _poll();
  }

  bool _today(Map<String, dynamic> r) {
    final at = DateTime.tryParse((r['completed_at'] ?? '').toString())?.toLocal();
    final now = DateTime.now();
    return at != null && at.year == now.year && at.month == now.month && at.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    final today = completed.where(_today).toList();
    final earnedToday = today.fold<int>(0, (s, r) => s + ((r['final_price'] ?? 0) as int));
    final due = completed.fold<double>(0, (s, r) => s + ((r['commission'] ?? 0) as num).toDouble());
    return Scaffold(
      appBar: AppBar(
        title: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('hello'), style: const TextStyle(fontSize: 12, color: KA.muted, fontWeight: FontWeight.w400)),
          Text(Profile.instance.firstName),
        ]),
        actions: [
          if (Backend.isAdminCached)
            IconButton(
              tooltip: tr('admin_space'),
              icon: const Icon(Icons.admin_panel_settings_outlined, color: KA.gold),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHome())),
            ),
          IconButton(
            tooltip: tr('earnings'),
            icon: const Icon(Icons.account_balance_wallet_outlined, color: KA.gold),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EarningsScreen(rides: completed))),
          ),
          const LangPicker(),
          IconButton(
            tooltip: tr('signout'),
            icon: const Icon(Icons.logout, color: KA.muted),
            onPressed: () async {
              timer?.cancel();
              if (me != null) await Backend.updateDriverLocation(me!.latitude, me!.longitude, false).catchError((_) {});
              await Backend.signOut();
              if (context.mounted) Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: gpsError != null
            ? GpsGate(error: gpsError!, onRetry: _startGps)
            : RefreshIndicator(
                color: KA.gold,
                onRefresh: _poll,
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      height: 170,
                      child: me == null
                          ? Container(
                              color: KA.surface,
                              alignment: Alignment.center,
                              child: Text(tr('locating'), style: const TextStyle(color: KA.muted)),
                            )
                          : KaMap(key: const ValueKey('driver-map'), center: me!, me: me, zoom: 14),
                    ),
                  ),
                  const SizedBox(height: 12),
                  KCard(
                    goldEdge: online,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(online ? tr('online') : tr('offline'),
                          style: TextStyle(fontWeight: FontWeight.w800, color: online ? KA.goldLight : KA.muted)),
                      value: online,
                      onChanged: (v) {
                        setState(() => online = v);
                        _push();
                        _poll();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    _stat(tr('today'), mad(earnedToday), gold: true),
                    const SizedBox(width: 8),
                    _stat(tr('trips'), '${today.length}'),
                    const SizedBox(width: 8),
                    _stat(tr('balance_due'), mad(due)),
                  ]),
                  const SizedBox(height: 20),
                  Text(tr('nearby'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  if (!online)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(tr('go_online'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
                    )
                  else if (requests.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(tr('no_requests'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
                    )
                  else
                    ...requests.map(_requestCard),
                  const SizedBox(height: 8),
                  Text('${tr('commission')} : ${(Tarifs.instance.commission * 100).round()} %',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: KA.muted)),
                ]),
              ),
      ),
    );
  }

  Widget _stat(String label, String value, {bool gold = false}) => Expanded(
        child: KCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: KA.muted)),
            const SizedBox(height: 4),
            FittedBox(child: Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: gold ? KA.goldLight : KA.text))),
          ]),
        ),
      );

  Widget _requestCard(Map<String, dynamic> r) {
    final id = r['id'] as String;
    final offer = r['offer'] as int;
    final sent = myOffers[id];
    final away = me == null ? null : const Distance().as(LengthUnit.Meter, me!, _pt(r, 'from')) / 1000;
    final km = (r['km'] as num).toDouble();
    final busy = sending == id;
    final counters = [offer + 3, offer + 6, offer + 10];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: KCard(
        goldEdge: sent != null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((r['passenger_name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('● ${r['from_label'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Color(0xFFD8D2C4))),
                Text('■ ${r['to_label'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Color(0xFFD8D2C4))),
                const SizedBox(height: 6),
                Text('${kmText(km)}${away == null ? '' : ' · ${tr('pickup_at')} ${kmText(away)}'}',
                    style: const TextStyle(fontSize: 11, color: KA.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$offer', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: KA.goldLight)),
              Text(tr('offered'), style: const TextStyle(fontSize: 11, color: KA.muted)),
            ]),
          ]),
          if (sent != null) ...[
            const SizedBox(height: 10),
            Text('${tr('offer_sent')} : ${mad(sent)} · ${tr('waiting_client')}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KA.gold)),
          ],
          const SizedBox(height: 10),
          Text(tr('counter'), style: const TextStyle(fontSize: 11, color: KA.muted)),
          const SizedBox(height: 6),
          Row(
            children: counters
                .map((p) => Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            onPressed: busy ? null : () => _offer(r, p),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              foregroundColor: KA.gold,
                              side: BorderSide(color: sent == p ? KA.gold : KA.goldBorder, width: 1.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(mad(p), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: busy ? null : () => _offer(r, offer),
              style: FilledButton.styleFrom(
                backgroundColor: KA.gold,
                foregroundColor: KA.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('${tr('accept')} ${mad(offer)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Course côté chauffeur : aller chercher → démarrer → terminer → encaisser.
class DriverTripScreen extends StatefulWidget {
  final String rideId;
  const DriverTripScreen({super.key, required this.rideId});
  @override
  State<DriverTripScreen> createState() => _DriverTripScreenState();
}

class _DriverTripScreenState extends State<DriverTripScreen> {
  Map<String, dynamic>? ride;
  Map<String, dynamic>? contact;
  LatLng? me;
  StreamSubscription<LatLng>? posSub;
  Timer? timer;
  bool busy = false;
  bool finished = false;

  @override
  void initState() {
    super.initState();
    _poll();
    timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
    currentPosition().then((r) {
      if (mounted && r.position != null) setState(() => me = r.position);
    }).catchError((_) {});
    posSub = positionStream().listen((p) {
      if (!mounted) return;
      setState(() => me = p);
      Backend.updateDriverLocation(p.latitude, p.longitude, true).catchError((_) {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    posSub?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (finished) return;
    try {
      final r = await Backend.ride(widget.rideId);
      if (!mounted || r == null) return;
      contact ??= await Backend.rideContact(widget.rideId);
      if (!mounted) return;
      setState(() => ride = r);
      if (r['status'] == 'cancelled') {
        finished = true;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('ride_cancelled'))));
        Navigator.pop(context);
      }
    } catch (_) {}
  }

  Future<void> _set(String status) async {
    setState(() => busy = true);
    try {
      await Backend.driverSetStatus(widget.rideId, status);
      if (status == 'cancelled') {
        finished = true;
        if (mounted) Navigator.pop(context);
        return;
      }
      final r = await Backend.ride(widget.rideId);
      if (mounted) setState(() => ride = r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final r = ride;
    if (r == null) return const Scaffold(body: Center(child: CircularProgressIndicator(color: KA.gold)));
    final status = r['status'] as String;
    final pickup = _pt(r, 'from'), dest = _pt(r, 'to');
    final price = (r['final_price'] ?? 0) as int;
    final commission = ((r['commission'] ?? Tarifs.instance.commissionFor(price)) as num).toDouble();
    final name = (contact?['name'] ?? r['passenger_name'] ?? '').toString();
    final phone = (contact?['phone'] ?? '').toString();
    final target = status == 'accepted' ? pickup : dest;
    return PopScope(
      canPop: status == 'completed',
      child: Scaffold(
        appBar: AppBar(
          title: Text(status == 'accepted' ? tr('pickup') : status == 'completed' ? tr('trip_done') : tr('on_trip')),
          automaticallyImplyLeading: status == 'completed',
        ),
        body: SafeArea(
          child: Column(children: [
            Expanded(child: KaMap(center: me ?? pickup, zoom: 14, me: status == 'accepted' ? pickup : null, destination: target, car: me)),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              decoration: const BoxDecoration(color: Color(0xFF111111), borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  InitialsAvatar(name.isEmpty ? '?' : name[0].toUpperCase()),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(status == 'accepted' ? (r['from_label'] ?? '').toString() : (r['to_label'] ?? '').toString(),
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KA.muted)),
                    ]),
                  ),
                  if (phone.isNotEmpty && status != 'completed')
                    IconButton.filled(
                      tooltip: tr('call'),
                      onPressed: () => callPhone(phone),
                      style: IconButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
                      icon: const Icon(Icons.call),
                    ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Text(tr('agreed_price'), style: const TextStyle(color: KA.muted)),
                  const Spacer(),
                  Text(mad(price), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: KA.goldLight)),
                ]),
                const SizedBox(height: 14),
                if (busy)
                  const Center(child: CircularProgressIndicator(color: KA.gold))
                else if (status == 'accepted') ...[
                  GoldButton(label: tr('start_trip'), onPressed: () => _set('in_progress')),
                  TextButton(
                    onPressed: () => _set('cancelled'),
                    child: Text(tr('driver_cancel'), style: const TextStyle(color: KA.danger)),
                  ),
                ] else if (status == 'in_progress')
                  GoldButton(label: tr('end_trip'), onPressed: () => _set('completed'))
                else if (status == 'completed') ...[
                  KCard(
                    goldEdge: true,
                    child: Column(children: [
                      Row(children: [
                        Text(tr('collect'), style: const TextStyle(color: KA.muted)),
                        const Spacer(),
                        Text(mad(price), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
                      ]),
                      const SizedBox(height: 6),
                      Row(children: [
                        Text(tr('commission_due'), style: const TextStyle(color: KA.muted)),
                        const Spacer(),
                        Text(mad(commission), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  GoldButton(label: tr('back_home'), onPressed: () => Navigator.pop(context)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Gains et commissions (courses terminées, enregistrées sur le serveur).
class EarningsScreen extends StatelessWidget {
  final List<Map<String, dynamic>> rides;
  const EarningsScreen({super.key, required this.rides});

  @override
  Widget build(BuildContext context) {
    final total = rides.fold<int>(0, (s, r) => s + ((r['final_price'] ?? 0) as int));
    final due = rides.fold<double>(0, (s, r) => s + ((r['commission'] ?? 0) as num).toDouble());
    return Scaffold(
      appBar: AppBar(title: Text(tr('earnings'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          KCard(
            goldEdge: true,
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('balance_due'), style: const TextStyle(color: KA.muted)),
              const SizedBox(height: 4),
              Text(mad(due), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: KA.goldLight)),
              const SizedBox(height: 8),
              Text('${mad(total)} · ${rides.length} ${tr('trips').toLowerCase()}', style: const TextStyle(color: KA.muted, fontSize: 13)),
            ]),
          ),
          const SizedBox(height: 16),
          if (rides.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(tr('no_trips'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            ),
          ...rides.map((r) {
            final at = DateTime.tryParse((r['completed_at'] ?? '').toString())?.toLocal();
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KCard(
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text((r['passenger_name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${r['from_label'] ?? ''} → ${r['to_label'] ?? ''}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KA.muted)),
                      if (at != null)
                        Text('${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')} '
                            '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 11, color: KA.muted)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(mad((r['final_price'] ?? 0) as int), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
                    Text('− ${mad(((r['commission'] ?? 0) as num).toDouble())}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                  ]),
                ]),
              ),
            );
          }),
        ]),
      ),
    );
  }
}
