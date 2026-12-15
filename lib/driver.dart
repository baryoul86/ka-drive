import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'backend.dart';
import 'geo.dart';
import 'real_map.dart';

import 'i18n.dart';
import 'register.dart';
import 'tarifs.dart';
import 'theme.dart';

/// Registre local des courses et commissions (démo, en mémoire).
class TripRecord {
  final String client, route;
  final int price;
  final double commission;
  final DateTime at;
  TripRecord(this.client, this.route, this.price, this.commission, this.at);
}

class Ledger extends ChangeNotifier {
  Ledger._();
  static final Ledger instance = Ledger._();
  final List<TripRecord> trips = [];
  int get earnings => trips.fold(0, (s, t) => s + t.price);
  double get due => trips.fold(0.0, (s, t) => s + t.commission);
  void add(TripRecord r) {
    trips.insert(0, r);
    notifyListeners();
  }
}

class RideRequest {
  final String client, rating, from, to, city;
  final double km, away;
  final int offer;
  const RideRequest(this.client, this.rating, this.from, this.to, this.city, this.km, this.away, this.offer);
}

List<RideRequest> demoRequests() {
  final t = Tarifs.instance;
  final now = DateTime.now();
  return [
    RideRequest('Salma', '4,8', 'Maârif, Bd Zerktouni', 'Morocco Mall, Ain Diab', 'casablanca', 6.2, 1.1, t.minPrice('casablanca', 6.2, at: now)),
    RideRequest('Omar', '4,6', 'Gare Casa-Port', 'Anfa Place', 'casablanca', 4.0, 2.3, t.minPrice('casablanca', 4.0, at: now) + 2),
    RideRequest('Imane', '4,9', 'Agdal, Av. de France', 'Hassan, Tour Hassan', 'rabat', 5.5, 0.8, t.minPrice('rabat', 5.5, at: now)),
  ];
}

/// 6 · Chauffeur – Demandes
class DriverHome extends StatefulWidget {
  const DriverHome({super.key});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  bool online = true;
  late List<RideRequest> requests = demoRequests();
  final ledger = Ledger.instance;
  LatLng? me;
  String? gpsError;
  StreamSubscription<LatLng>? posSub;

  @override
  void initState() {
    super.initState();
    ledger.addListener(_refresh);
    _startGps();
  }

  void _refresh() => setState(() {});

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

  /// Envoie la position au serveur (si configuré).
  void _push() {
    final p = me;
    if (p == null || !Backend.ready) return;
    Backend.updateDriverLocation(p.latitude, p.longitude, online).catchError((_) {});
  }

  @override
  void dispose() {
    ledger.removeListener(_refresh);
    posSub?.cancel();
    if (me != null && Backend.ready) Backend.updateDriverLocation(me!.latitude, me!.longitude, false).catchError((_) {});
    super.dispose();
  }

  Future<void> _counter(RideRequest r, int price) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: KA.surface,
        content: Row(children: [
          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold)),
          const SizedBox(width: 16),
          Expanded(child: Text(tr('waiting_client'))),
        ]),
      ),
    );
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('client_accepted')} : ${mad(price)}')));
    _start(r, price);
  }

  void _start(RideRequest r, int price) {
    setState(() => requests.remove(r));
    Navigator.push(context, MaterialPageRoute(builder: (_) => TripScreen(request: r, price: price))).then((_) {
      if (mounted && requests.isEmpty) setState(() => requests = demoRequests());
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('hello'), style: const TextStyle(fontSize: 12, color: KA.muted, fontWeight: FontWeight.w400)),
          Text(Profile.instance.firstName),
        ]),
        actions: [
          IconButton(
            tooltip: tr('earnings'),
            icon: const Icon(Icons.account_balance_wallet_outlined, color: KA.gold),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EarningsScreen())),
          ),
          const LangPicker(),
          IconButton(
            tooltip: tr('signout'),
            icon: const Icon(Icons.logout, color: KA.muted),
            onPressed: () async {
              await Backend.signOut();
              if (context.mounted) {
                Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: gpsError != null
            ? GpsGate(error: gpsError!, onRetry: _startGps)
            : ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 190,
              child: me == null
                  ? Container(
                      color: KA.surface,
                      alignment: Alignment.center,
                      child: Text(tr('locating'), style: const TextStyle(color: KA.muted)),
                    )
                  : KaMap(key: const ValueKey('driver-map'), center: me!, me: me, zoom: 15),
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
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            _stat(tr('today'), mad(ledger.earnings), gold: true),
            const SizedBox(width: 8),
            _stat(tr('trips'), '${ledger.trips.length}'),
            const SizedBox(width: 8),
            _stat(tr('balance_due'), mad(ledger.due)),
          ]),
          const SizedBox(height: 20),
          Text(tr('nearby'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (!online)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text(tr('go_online'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            )
          else
            ...requests.map(_requestCard),
          const SizedBox(height: 8),
          Text('${tr('commission')} : ${(Tarifs.instance.commission * 100).round()} %',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: KA.muted)),
        ]),
      ),
    );
  }

  Widget _stat(String label, String value, {bool gold = false}) => Expanded(
        child: KCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: KA.muted)),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: gold ? KA.goldLight : KA.text)),
            ),
          ]),
        ),
      );

  Widget _requestCard(RideRequest r) {
    final counters = [r.offer + 3, r.offer + 6, r.offer + 10];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: KCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.client} · ★ ${r.rating}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('● ${r.from}', style: const TextStyle(fontSize: 12, color: Color(0xFFD8D2C4))),
                Text('■ ${r.to}', style: const TextStyle(fontSize: 12, color: Color(0xFFD8D2C4))),
                const SizedBox(height: 6),
                Text('${Tarifs.instance.cities[r.city]!.name} · ${r.km.toString().replaceAll('.', ',')} km · ${r.away.toString().replaceAll('.', ',')} km',
                    style: const TextStyle(fontSize: 11, color: KA.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${r.offer}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: KA.goldLight)),
              Text(tr('offered'), style: const TextStyle(fontSize: 11, color: KA.muted)),
            ]),
          ]),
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
                            onPressed: () => _counter(r, p),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              foregroundColor: KA.gold,
                              side: const BorderSide(color: KA.goldBorder, width: 1.5),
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
              onPressed: () => _start(r, r.offer),
              style: FilledButton.styleFrom(
                backgroundColor: KA.gold,
                foregroundColor: KA.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('${tr('accept')} ${mad(r.offer)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Course côté chauffeur : aller chercher → démarrer → terminer → encaisser.
class TripScreen extends StatefulWidget {
  final RideRequest request;
  final int price;
  const TripScreen({super.key, required this.request, required this.price});
  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  int step = 0; // 0 aller chercher, 1 en course, 2 terminé
  double progress = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (step == 1 && progress < 1) setState(() => progress = (progress + 0.02).clamp(0.0, 1.0));
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _finish() {
    final r = widget.request;
    Ledger.instance.add(TripRecord(r.client, '${r.from} → ${r.to}', widget.price, Tarifs.instance.commissionFor(widget.price), DateTime.now()));
    setState(() => step = 2);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final commission = Tarifs.instance.commissionFor(widget.price);
    return Scaffold(
      appBar: AppBar(title: Text(step == 0 ? tr('pickup') : tr('on_trip')), automaticallyImplyLeading: step != 1),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: DemoMap(height: double.infinity, progress: progress, showCar: true)),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            decoration: const BoxDecoration(
              color: Color(0xFF111111),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                InitialsAvatar(r.client.substring(0, 1)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.client, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('${r.from} → ${r.to}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                  ]),
                ),
                Text(mad(widget.price), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: KA.goldLight)),
              ]),
              const SizedBox(height: 16),
              if (step == 0) GoldButton(label: tr('start_trip'), onPressed: () => setState(() => step = 1)),
              if (step == 1) GoldButton(label: tr('end_trip'), onPressed: progress >= 1 ? _finish : null),
              if (step == 2) ...[
                KCard(
                  goldEdge: true,
                  child: Column(children: [
                    Row(children: [
                      Text(tr('collect'), style: const TextStyle(color: KA.muted)),
                      const Spacer(),
                      Text(mad(widget.price), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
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
    );
  }
}

/// Gains et registre des commissions
class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = Ledger.instance;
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
              Text(mad(l.due), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: KA.goldLight)),
              const SizedBox(height: 8),
              Text('${tr('today')} : ${mad(l.earnings)} · ${l.trips.length} ${tr('trips').toLowerCase()}',
                  style: const TextStyle(color: KA.muted, fontSize: 13)),
            ]),
          ),
          const SizedBox(height: 16),
          if (l.trips.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(tr('no_trips'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            ),
          ...l.trips.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KCard(
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.client, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(t.route, style: const TextStyle(fontSize: 12, color: KA.muted)),
                        Text('${t.at.hour.toString().padLeft(2, '0')}:${t.at.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 11, color: KA.muted)),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(mad(t.price), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
                      Text('− ${mad(t.commission)}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                    ]),
                  ]),
                ),
              )),
        ]),
      ),
    );
  }
}
