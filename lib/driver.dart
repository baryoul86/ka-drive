import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'badges.dart';
import 'backend.dart';
import 'chat.dart';
import 'drawer.dart';
import 'geo.dart';
import 'i18n.dart';
import 'prefs.dart';
import 'real_map.dart';
import 'register.dart';
import 'ride.dart';
import 'safety_actions.dart';
import 'settings.dart';
import 'subscription.dart';
import 'tarifs.dart';
import 'theme.dart';

const apkLink = 'https://github.com/baryoul86/ka-drive/releases/latest/download/KA-DRIVE.apk';

LatLng _pt(Map<String, dynamic> r, String p) => LatLng((r['${p}_lat'] as num).toDouble(), (r['${p}_lng'] as num).toDouble());

/// Direction (0–360°) entre deux positions, ou null si on n'a presque pas bougé.
double? headingBetween(LatLng? a, LatLng b) {
  if (a == null) return null;
  const dist = Distance();
  if (dist.as(LengthUnit.Meter, a, b) < 5) return null;
  return (dist.bearing(a, b) + 360) % 360;
}

String agoText(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  if (d == null) return '';
  final m = DateTime.now().toUtc().difference(d.toUtc()).inMinutes;
  return m < 1 ? tr('just_now') : '$m min';
}

/// Ouvre Google Maps ou Waze pour aller à un point.
Future<void> openNavigation(LatLng p) async {
  final waze = Uri.parse('https://waze.com/ul?ll=${p.latitude},${p.longitude}&navigate=yes');
  final google = Uri.parse('google.navigation:q=${p.latitude},${p.longitude}&mode=d');
  final web = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}&travelmode=driving');
  try {
    if (Prefs.navigator == 'waze') {
      if (await launchUrl(waze, mode: LaunchMode.externalApplication)) return;
    } else {
      if (await launchUrl(google, mode: LaunchMode.externalApplication)) return;
    }
  } catch (_) {}
  await launchUrl(web, mode: LaunchMode.externalApplication);
}

/// 6 · Chauffeur : demandes + performance.
class DriverHome extends StatefulWidget {
  const DriverHome({super.key});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  static const maxKm = 25.0; // rayon des demandes affichées
  int tab = 0;
  bool online = false; // au démarrage le chauffeur est hors ligne
  LatLng? me;
  double heading = 0;
  String? gpsError;
  StreamSubscription<LatLng>? posSub;
  Timer? timer;
  List<Map<String, dynamic>> requests = [];
  Map<String, int> myOffers = {};
  List<Map<String, dynamic>> completed = [];
  List<Map<String, dynamic>> payments = [];
  final Set<String> seen = {};
  bool firstLoad = true;
  int pollCount = 0;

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
        final h = headingBetween(me, p);
        setState(() {
          if (h != null) heading = h;
          me = p;
        });
        _push();
      }, onError: (_) {});
    } catch (_) {
      if (mounted) setState(() => gpsError = 'service_off');
    }
  }

  void _push() {
    final p = me;
    if (p == null || !Backend.ready) return;
    Backend.updateDriverLocation(p.latitude, p.longitude, online, heading: heading).catchError((_) {});
  }

  Future<void> _poll() async {
    if (!Backend.ready) return;
    try {
      if (pollCount++ % 5 == 0) await Backend.refreshProfile();
      if (!DriverTripScreen.isOpen) {
        final active = await Backend.myActiveDriverRide();
        if (!mounted) return;
        if (active != null) {
          openDriverTrip(context, active['id'] as String);
          return;
        }
      }
      final done = await Backend.myCompletedRides();
      final pays = await Backend.myPayments();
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
      // Son / vibration pour une nouvelle demande.
      final fresh = list.where((r) => !seen.contains(r['id'])).toList();
      seen.addAll(list.map((r) => r['id'] as String));
      if (fresh.isNotEmpty && !firstLoad && Prefs.sound) {
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
      }
      firstLoad = false;
      if (mounted) {
        setState(() {
          requests = list;
          myOffers = mine;
          completed = done;
          payments = pays;
        });
      }
    } catch (_) {}
  }

  void _toggleOnline() {
    setState(() => online = !online);
    _push();
    _poll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const KaDrawer(),
      appBar: AppBar(
        leading: Builder(
          builder: (ctx) => IconButton(icon: const Icon(Icons.menu), tooltip: tr('menu'), onPressed: () => Scaffold.of(ctx).openDrawer()),
        ),
        centerTitle: true,
        title: GestureDetector(
          onTap: _toggleOnline,
          child: Container(
            width: 190,
            height: 44,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: KA.surface2, borderRadius: BorderRadius.circular(22)),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 200),
              alignment: online ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Container(
                width: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: online ? KA.gold : const Color(0xFFE5675E),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(online ? tr('online') : tr('offline'),
                    style: const TextStyle(color: KA.black, fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ),
        ),
        actions: const [SettingsButton()],
      ),
      body: SafeArea(
        child: tab == 0
            ? _requestsTab()
            : PerformanceTab(completed: completed, payments: payments, onChanged: _poll),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: KA.black,
        indicatorColor: KA.goldBorder,
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.list_alt), label: tr('ride_requests')),
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: tr('performance')),
        ],
      ),
    );
  }

  Widget _requestsTab() {
    return RefreshIndicator(
      color: KA.gold,
      onRefresh: _poll,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        if (gpsError != null)
          Material(
            color: const Color(0xFFE5675E),
            child: InkWell(
              onTap: () async {
                if (gpsError == 'service_off') {
                  await openGpsSettings();
                } else if (gpsError == 'denied_forever') {
                  await openAppSettings();
                }
                _startGps();
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.location_off, color: KA.black),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(gpsError == 'service_off' ? tr('gps_off') : tr('gps_denied'),
                        style: const TextStyle(color: KA.black, fontWeight: FontWeight.w700)),
                  ),
                  const Icon(Icons.chevron_right, color: KA.black),
                ]),
              ),
            ),
          ),
        if (!Profile.instance.subscribed)
          Material(
            color: KA.danger,
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.lock_clock, color: KA.black),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr('sub_banner_off'), style: const TextStyle(color: KA.black, fontWeight: FontWeight.w800))),
                  const Icon(Icons.chevron_right, color: KA.black),
                ]),
              ),
            ),
          )
        else if (Profile.instance.subscriptionDaysLeft <= 3)
          Material(
            color: const Color(0xFFF7D9B0),
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.schedule, color: KA.black),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${tr('sub_banner_soon')} ${dmy(Profile.instance.subscriptionUntil!)}',
                        style: const TextStyle(color: KA.black, fontWeight: FontWeight.w700)),
                  ),
                  const Icon(Icons.chevron_right, color: KA.black),
                ]),
              ),
            ),
          ),
        if (Profile.instance.isDriver && Profile.instance.carModel.isEmpty)
          Container(
            color: const Color(0xFFF7D9B0),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.info, color: KA.black),
              const SizedBox(width: 10),
              Expanded(child: Text(tr('complete_vehicle'), style: const TextStyle(color: KA.black, fontWeight: FontWeight.w600))),
            ]),
          ),
        if (!online)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 50, 24, 24),
            child: Column(children: [
              Text('${tr('hello')} ${Profile.instance.firstName}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(tr('offline_text'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted, height: 1.5)),
              const SizedBox(height: 36),
              // Grand bouton rond pour commencer à travailler
              GestureDetector(
                onTap: _toggleOnline,
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: KA.goldGradient,
                    boxShadow: [BoxShadow(color: KA.gold.withOpacity(0.35), blurRadius: 40, spreadRadius: 6)],
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.power_settings_new, color: KA.black, size: 64),
                    const SizedBox(height: 8),
                    Text(tr('start_working'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: KA.black, fontSize: 18, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
              const SizedBox(height: 28),
              Text(tr('go_online'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            ]),
          )
        else if (requests.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
            child: Column(children: [
              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold)),
              const SizedBox(height: 14),
              Text(tr('no_requests'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            ]),
          )
        else
          ...requests.map(_requestTile),
      ]),
    );
  }

  Widget _requestTile(Map<String, dynamic> r) {
    final id = r['id'] as String;
    final sent = myOffers[id];
    final away = me == null ? null : const Distance().as(LengthUnit.Meter, me!, _pt(r, 'from')) / 1000;
    final name = (r['passenger_name'] ?? '').toString();
    return InkWell(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(ride: r, me: me, sentPrice: sent)));
        _poll();
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: sent != null ? const Color(0xFF17140A) : null,
          border: const Border(bottom: BorderSide(color: Color(0xFF2A2A2A))),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 78,
            child: Column(children: [
              ProfilePic(path: r['passenger_photo'] as String?, name: name, size: 52),
              const SizedBox(height: 4),
              Text(name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.star, color: KA.gold, size: 14),
                Text(ratingText(r['passenger_rating']), style: const TextStyle(fontSize: 12)),
              ]),
              Text(agoText(r['created_at'] as String?), style: const TextStyle(fontSize: 11, color: KA.muted)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(away == null ? '' : '~${kmText(away)}', style: const TextStyle(color: KA.muted, fontSize: 15)),
              Row(children: [
                Text(mad(r['offer'] as int), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                if (r['category'] != 'course')
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: KA.gold)),
                    child: Text(tr('cat_${r['category']}'), style: const TextStyle(fontSize: 12, color: KA.gold)),
                  ),
              ]),
              Text((r['from_label'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text((r['to_label'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: Color(0xFFD8D2C4))),
              if (sent != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${tr('offer_sent')} : ${mad(sent)}', style: const TextStyle(color: KA.gold, fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Ouvre l'écran de course du chauffeur (une seule fois).
void openDriverTrip(BuildContext context, String rideId, {bool replace = false}) {
  if (DriverTripScreen.isOpen) return;
  DriverTripScreen.isOpen = true;
  final route = MaterialPageRoute(builder: (_) => DriverTripScreen(rideId: rideId));
  if (replace) {
    Navigator.pushReplacement(context, route);
  } else {
    Navigator.push(context, route);
  }
}

/// Détail d'une demande : carte, passager, accepter ou proposer un prix.
class RequestDetailScreen extends StatefulWidget {
  final Map<String, dynamic> ride;
  final LatLng? me;
  final int? sentPrice;
  const RequestDetailScreen({super.key, required this.ride, this.me, this.sentPrice});
  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  RouteInfo? toPickup;
  RouteInfo? trip;
  int? sent;
  bool busy = false;
  Timer? timer;
  final mapCtrl = MapController();

  Map<String, dynamic> get r => widget.ride;
  int get offer => r['offer'] as int;

  @override
  void initState() {
    super.initState();
    sent = widget.sentPrice;
    _routes();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => _watch());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _routes() async {
    final pickup = _pt(r, 'from'), dest = _pt(r, 'to');
    final t = await route(pickup, dest);
    RouteInfo? p;
    if (widget.me != null) p = await route(widget.me!, pickup);
    if (!mounted) return;
    setState(() {
      trip = t;
      toPickup = p;
    });
    try {
      mapCtrl.fitCamera(CameraFit.coordinates(
          coordinates: [if (widget.me != null) widget.me!, pickup, dest], padding: const EdgeInsets.fromLTRB(40, 60, 40, 40)));
    } catch (_) {}
  }

  /// Après une offre : le passager a-t-il accepté ?
  Future<void> _watch() async {
    if (sent == null || DriverTripScreen.isOpen) return;
    try {
      final active = await Backend.myActiveDriverRide();
      if (!mounted) return;
      if (active != null) {
        openDriverTrip(context, active['id'] as String, replace: true);
        return;
      }
      final cur = await Backend.ride(r['id'] as String);
      if (!mounted) return;
      if (cur == null || cur['status'] != 'searching') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('ride_taken'))));
        Navigator.pop(context);
      }
    } catch (_) {}
  }

  Future<void> _offer(int price) async {
    setState(() => busy = true);
    try {
      await Backend.makeOffer(r['id'] as String, price);
      if (mounted) setState(() => sent = price);
    } catch (e) {
      if (!mounted) return;
      final t = e.toString();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.contains('plus disponible') ? tr('ride_taken') : '${tr('error')} : $e')));
      if (t.contains('plus disponible')) Navigator.pop(context);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _custom() async {
    final ctrl = TextEditingController(text: '${offer + 5}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KA.surface,
        title: Text(tr('propose_price')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(suffixText: 'MAD', helperText: '${tr('min_price')} : ${mad(offer)}'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: Text(tr('send')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (v == null) return;
    if (v < offer) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('min_price')} : ${mad(offer)}')));
      return;
    }
    _offer(v);
  }

  @override
  Widget build(BuildContext context) {
    final pickup = _pt(r, 'from'), dest = _pt(r, 'to');
    final name = (r['passenger_name'] ?? '').toString();
    final routePts = [...?toPickup?.points, ...?trip?.points];
    return Scaffold(
      appBar: AppBar(title: Text(tr('ride_order'))),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: KaMap(controller: mapCtrl, center: pickup, zoom: 13, car: widget.me, pickup: pickup, destination: dest, route: routePts),
              ),
              if (toPickup != null || trip != null)
                Positioned(
                  left: 12,
                  top: 12,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (toPickup != null) _chip('${tr('to_client')} : ${kmText(toPickup!.km)} · ${toPickup!.minutes} min', const Color(0xFF1A73E8)),
                    const SizedBox(height: 6),
                    if (trip != null) _chip('${tr('trip')} : ${kmText(trip!.km)} · ${trip!.minutes} min', KA.gold, dark: true),
                  ]),
                ),
            ]),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            color: const Color(0xFF111111),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 80,
                  child: Column(children: [
                    ProfilePic(path: r['passenger_photo'] as String?, name: name, size: 56),
                    const SizedBox(height: 4),
                    Text(name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.star, color: KA.gold, size: 14),
                      Text(ratingText(r['passenger_rating']), style: const TextStyle(fontSize: 12)),
                    ]),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(mad(offer), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Row(children: [
                      _dot('A', const Color(0xFF1A73E8)),
                      const SizedBox(width: 8),
                      Expanded(child: Text((r['from_label'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15))),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      _dot('B', const Color(0xFF2E9E5B)),
                      const SizedBox(width: 8),
                      Expanded(child: Text((r['to_label'] ?? '').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15))),
                    ]),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              if (sent != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: KA.goldBorder, borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: KA.goldLight)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('${tr('offer_sent')} : ${mad(sent!)}\n${tr('waiting_client')}',
                          style: const TextStyle(color: KA.goldLight, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
              ],
              busy
                  ? const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(color: KA.gold)))
                  : GoldButton(label: '${tr('accept_for')} ${mad(offer)}', onPressed: () => _offer(offer)),
              const SizedBox(height: 10),
              Text(tr('propose_price'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _priceBtn(offer + 2)),
                const SizedBox(width: 8),
                Expanded(child: _priceBtn(offer + 4)),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: busy ? null : _custom,
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2A2A2A), foregroundColor: KA.text),
                      child: const Icon(Icons.edit),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2A2A2A), foregroundColor: KA.text),
                  child: Text(tr('close')),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _priceBtn(int p) => SizedBox(
        height: 52,
        child: FilledButton(
          onPressed: busy ? null : () => _offer(p),
          style: FilledButton.styleFrom(
            backgroundColor: sent == p ? KA.goldBorder : const Color(0xFF2A2A2A),
            foregroundColor: sent == p ? KA.goldLight : KA.text,
          ),
          child: Text(mad(p), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ),
      );

  Widget _chip(String text, Color color, {bool dark = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(color: dark ? KA.black : Colors.white, fontWeight: FontWeight.w700)),
      );

  Widget _dot(String l, Color c) => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: c),
        child: Text(l, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}

/// Course côté chauffeur : aller chercher → démarrer → terminer → encaisser, noter.
class DriverTripScreen extends StatefulWidget {
  static bool isOpen = false;
  final String rideId;
  const DriverTripScreen({super.key, required this.rideId});
  @override
  State<DriverTripScreen> createState() => _DriverTripScreenState();
}

class _DriverTripScreenState extends State<DriverTripScreen> {
  Map<String, dynamic>? ride;
  Map<String, dynamic>? contact;
  LatLng? me;
  double heading = 0;
  StreamSubscription<LatLng>? posSub;
  Timer? timer;
  bool busy = false;
  bool finished = false;
  int stars = 0;
  RouteInfo? nav; // itinéraire jusqu'au client puis jusqu'à la destination
  DateTime? navAt;
  String navFor = '';

  /// Recalcule l'itinéraire (toutes les 20 s ou quand l'étape change).
  Future<void> _updateNav() async {
    final r = ride, p = me;
    if (r == null || p == null || r['status'] == 'completed') return;
    final step = r['status'] as String;
    final target = step == 'accepted' ? _pt(r, 'from') : _pt(r, 'to');
    if (navFor == step && navAt != null && DateTime.now().difference(navAt!).inSeconds < 20) return;
    navFor = step;
    navAt = DateTime.now();
    final info = await route(p, target);
    if (mounted) setState(() => nav = info);
  }

  @override
  void initState() {
    super.initState();
    DriverTripScreen.isOpen = true;
    _poll();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    currentPosition().then((r) {
      if (mounted && r.position != null) setState(() => me = r.position);
    }).catchError((_) {});
    posSub = positionStream().listen((p) {
      if (!mounted) return;
      final h = headingBetween(me, p);
      setState(() {
        if (h != null) heading = h;
        me = p;
      });
      Backend.updateDriverLocation(p.latitude, p.longitude, true, heading: heading).catchError((_) {});
    }, onError: (_) {});
  }

  @override
  void dispose() {
    DriverTripScreen.isOpen = false;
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
      _updateNav();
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

  Future<void> _cancel() async {
    final reason = await askCancelReason(context, driver: true);
    if (reason == null) return;
    setState(() => busy = true);
    try {
      await Backend.driverCancel(widget.rideId, reason);
      finished = true;
      if (mounted) Navigator.pop(context);
      return;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _close() async {
    if (stars > 0) {
      try {
        await Backend.rateRide(widget.rideId, stars);
      } catch (_) {}
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = ride;
    if (r == null) return const Scaffold(body: Center(child: CircularProgressIndicator(color: KA.gold)));
    final status = r['status'] as String;
    final pickup = _pt(r, 'from'), dest = _pt(r, 'to');
    final client = r['pax_lat'] == null ? null : _pt(r, 'pax');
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
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  child: KaMap(
                    center: me ?? pickup,
                    zoom: 15,
                    client: client,
                    pickup: status == 'accepted' ? pickup : null,
                    destination: status == 'accepted' ? null : dest,
                    car: me,
                    carHeading: heading,
                    route: status == 'completed' ? const [] : (nav?.points ?? const []),
                  ),
                ),
                if (nav != null && status != 'completed')
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(color: const Color(0xFF1A73E8), borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        const Icon(Icons.navigation, color: Colors.white),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${status == 'accepted' ? tr('to_client') : tr('to')} · ${nav!.minutes} min · ${kmText(nav!.km)}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                        ),
                      ]),
                    ),
                  ),
                if (status != 'completed')
                  Positioned(
                    left: 16,
                    bottom: 16,
                    child: SosButton(
                      tripInfo: () => tripText(
                        driver: Profile.instance.name,
                        car: Profile.instance.carText,
                        plate: Profile.instance.plate,
                        to: (r['to_label'] ?? '').toString(),
                        where: me,
                      ),
                    ),
                  ),
                if (status != 'completed')
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: FloatingActionButton.extended(
                      heroTag: 'nav',
                      backgroundColor: const Color(0xFF1A73E8),
                      foregroundColor: Colors.white,
                      onPressed: () => openNavigation(target),
                      icon: const Icon(Icons.navigation),
                      label: Text(tr('navigate')),
                    ),
                  ),
              ]),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              decoration: const BoxDecoration(color: Color(0xFF111111), borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  ProfilePic(path: contact?['photo'] as String?, name: name, size: 50),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(status == 'accepted' ? (r['from_label'] ?? '').toString() : (r['to_label'] ?? '').toString(),
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KA.muted)),
                    ]),
                  ),
                  if (status != 'completed')
                    IconButton.filledTonal(
                      tooltip: tr('message'),
                      onPressed: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => ChatScreen(rideId: widget.rideId, otherName: name))),
                      icon: const Icon(Icons.chat_bubble_outline, color: KA.gold),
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
                  TextButton(onPressed: _cancel, child: Text(tr('driver_cancel'), style: const TextStyle(color: KA.danger))),
                ] else if (status == 'in_progress')
                  GoldButton(label: tr('end_trip'), onPressed: () => _set('completed'))
                else if (status == 'completed') ...[
                  KCard(
                    goldEdge: true,
                    child: Column(children: [
                      _line(tr('received_cash'), mad(price), gold: true),
                      _line('${tr('commission')} (${(Tarifs.instance.commission * 100).round()} %)', '− ${mad(commission)}'),
                      const Divider(color: Color(0xFF2A2A2A)),
                      _line(tr('my_earnings'), mad(price - commission), gold: true),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Text(tr('rate_client'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
                  StarPicker(value: stars, size: 32, onChanged: (v) => setState(() => stars = v)),
                  GoldButton(label: tr('back_home'), onPressed: _close),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _line(String a, String b, {bool gold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(a, style: const TextStyle(color: KA.muted)),
          const Spacer(),
          Text(b, style: TextStyle(fontWeight: FontWeight.w800, color: gold ? KA.goldLight : KA.text)),
        ]),
      );
}

/// Performance : note, revenu du jour et objectif, portefeuille, inviter, historique.
class PerformanceTab extends StatelessWidget {
  final List<Map<String, dynamic>> completed;
  final List<Map<String, dynamic>> payments;
  final Future<void> Function() onChanged;
  const PerformanceTab({super.key, required this.completed, required this.payments, required this.onChanged});

  bool _today(Map<String, dynamic> r) {
    final at = DateTime.tryParse((r['completed_at'] ?? '').toString())?.toLocal();
    final now = DateTime.now();
    return at != null && at.year == now.year && at.month == now.month && at.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    final p = Profile.instance;
    final today = completed.where(_today).toList();
    final earned = today.fold<double>(0, (s, r) => s + ((r['final_price'] ?? 0) as int) - ((r['commission'] ?? 0) as num).toDouble());
    final commissions = completed.fold<double>(0, (s, r) => s + ((r['commission'] ?? 0) as num).toDouble());
    final paid = payments.fold<double>(0, (s, r) => s + ((r['amount'] ?? 0) as num).toDouble());
    final balance = paid - commissions;
    final goal = p.dailyGoal <= 0 ? 100 : p.dailyGoal;
    return RefreshIndicator(
      color: KA.gold,
      onRefresh: onChanged,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: KA.goldGradient, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              ProfilePic(path: p.photoPath, name: p.name, size: 72),
              Positioned(
                bottom: -8,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: KA.black, borderRadius: BorderRadius.circular(10)),
                    child: Text('★ ${ratingText(p.rating)}', style: const TextStyle(color: KA.goldLight, fontWeight: FontWeight.w800, fontSize: 12)),
                  ),
                ),
              ),
            ]),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: const TextStyle(color: KA.black, fontSize: 20, fontWeight: FontWeight.w900)),
                Text('${p.ridesCount} ${tr('rides_word')} · ${p.ratingCount} ${tr('ratings_word')}',
                    style: const TextStyle(color: KA.black, fontWeight: FontWeight.w600)),
                if (p.carText.isNotEmpty) Text(p.carText, style: const TextStyle(color: KA.black)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        LevelCard(rides: p.ridesCount),
        const SizedBox(height: 14),
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _editGoal(context),
          child: KCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('today_income'), style: const TextStyle(color: KA.muted)),
              const SizedBox(height: 4),
              Row(children: [
                Text(mad(earned), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                const Spacer(),
                Text('${tr('goal')} : ${mad(goal)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const Icon(Icons.edit, size: 16, color: KA.muted),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (earned / goal).clamp(0, 1).toDouble(),
                  minHeight: 10,
                  backgroundColor: const Color(0xFF2A2A2A),
                  color: KA.gold,
                ),
              ),
              const SizedBox(height: 6),
              Text('${today.length} ${tr('rides_word')} ${tr('today').toLowerCase()}', style: const TextStyle(color: KA.muted, fontSize: 12)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
          child: KCard(
            goldEdge: true,
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(p.subscribed ? Icons.verified : Icons.lock_clock, color: p.subscribed ? const Color(0xFF6FCF97) : KA.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('my_subscription'), style: const TextStyle(color: KA.muted)),
                  Text(
                    p.subscribed ? '${tr('sub_until')} ${dmy(p.subscriptionUntil!)}' : tr('sub_inactive'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.subscribed ? KA.text : KA.danger),
                  ),
                ]),
              ),
              FilledButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2A2A2A), foregroundColor: KA.text),
                child: Text(tr('top_up')),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        KCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.receipt_long, color: KA.gold),
              title: Text(tr('my_rides')),
              trailing: const Icon(Icons.chevron_right, color: KA.muted),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.card_giftcard, color: KA.gold),
              title: Text(tr('invite_friends')),
              trailing: const Icon(Icons.chevron_right, color: KA.muted),
              onTap: () => launchUrl(
                Uri.parse('https://wa.me/?text=${Uri.encodeComponent('${tr('invite_text')} $apkLink')}'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _editGoal(BuildContext context) async {
    final ctrl = TextEditingController(text: '${Profile.instance.dailyGoal}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KA.surface,
        title: Text(tr('goal')),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(suffixText: 'MAD')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (v == null || v <= 0) return;
    Profile.instance.dailyGoal = v;
    try {
      await Backend.updateMyProfile({'daily_goal': v});
    } catch (_) {}
    await onChanged();
  }

  void _howToPay(BuildContext context) => showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: KA.surface,
          title: Text(tr('top_up')),
          content: Text(tr('how_to_pay'), style: const TextStyle(height: 1.5)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('close'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
              onPressed: () {
                Navigator.pop(ctx);
                openSupport();
              },
              child: Text(tr('support')),
            ),
          ],
        ),
      );
}
