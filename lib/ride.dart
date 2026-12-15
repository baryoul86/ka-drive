import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_users.dart';
import 'backend.dart';
import 'geo.dart';
import 'real_map.dart';
import 'settings.dart';

import 'i18n.dart';
import 'register.dart';
import 'tarifs.dart';
import 'theme.dart';

/// 3 · Proposer un prix — GPS réel, carte réelle, distance routière réelle.
class PriceScreen extends StatefulWidget {
  const PriceScreen({super.key});
  @override
  State<PriceScreen> createState() => _PriceScreenState();
}

class _PriceScreenState extends State<PriceScreen> {
  final t = Tarifs.instance;
  final mapCtrl = MapController();
  final searchCtrl = TextEditingController();
  String? gpsError;
  bool locating = true;
  LatLng? me;
  String fromLabel = '';
  LatLng? dest;
  String destLabel = '';
  RouteInfo? info;
  bool routing = false;
  List<Place> results = [];
  int? offer;
  bool creating = false;

  String? countryCode;
  String? meCity;
  String get city => me == null ? 'maroc' : tariffZone(me!);
  String get cityLabel => meCity ?? (me == null ? 'Maroc' : nearestCityName(me!));
  bool get inZone => me == null || (countryCode != null ? countryCode == 'ma' : roughlyInMorocco(me!));
  int get taxiP => info == null ? 0 : t.taxiPrice(city, info!.km);
  int get minP => info == null ? 0 : t.minPrice(city, info!.km);
  int get current => (offer == null || offer! < minP) ? minP : offer!;

  @override
  void initState() {
    super.initState();
    t.addListener(_refresh);
    Backend.loadTariffs();
    _locate();
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    t.removeListener(_refresh);
    searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      locating = true;
      gpsError = null;
    });
    try {
      final r = await currentPosition();
      if (!mounted) return;
      if (r.error != null) {
        setState(() {
          gpsError = r.error;
          locating = false;
        });
        return;
      }
      setState(() {
        me = r.position;
        locating = false;
      });
      final info = await placeInfo(r.position!);
      if (mounted) {
        setState(() {
          fromLabel = info.label;
          countryCode = info.countryCode;
          meCity = info.city;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          gpsError = 'service_off';
          locating = false;
        });
      }
    }
  }

  Future<void> _setDest(LatLng p, [String? label]) async {
    FocusScope.of(context).unfocus();
    setState(() {
      dest = p;
      destLabel = label ?? '…';
      results = [];
      routing = true;
      offer = null;
    });
    final r = await route(me!, p);
    final name = label ?? await placeName(p);
    if (!mounted) return;
    setState(() {
      info = r;
      destLabel = name;
      routing = false;
    });
    mapCtrl.fitCamera(CameraFit.coordinates(coordinates: [me!, p], padding: const EdgeInsets.fromLTRB(40, 140, 40, 380)));
  }

  Future<void> _startSearch() async {
    final from = fromLabel.isEmpty ? tr('my_position') : fromLabel;
    setState(() => creating = true);
    try {
      final id = await Backend.createRide(
        zone: city,
        city: cityLabel,
        from: me!,
        fromLabel: from,
        to: dest!,
        toLabel: destLabel,
        km: info!.km,
        minutes: info!.minutes,
        offer: current,
      );
      if (!mounted) return;
      setState(() => creating = false);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SearchingScreen(rideId: id, offer: current, from: from, to: destLabel, pickup: me!),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => creating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
  }

  Future<void> _search(String q) async {
    final r = await searchPlaces(q, near: me);
    if (mounted) setState(() => results = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('KA DRIVE'), actions: [
        if (Backend.isAdminCached)
          IconButton(
            tooltip: tr('admin_space'),
            icon: const Icon(Icons.admin_panel_settings_outlined, color: KA.gold),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHome())),
          ),
        const SettingsButton(),
      ]),
      body: locating
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(color: KA.gold),
                const SizedBox(height: 16),
                Text(tr('locating'), style: const TextStyle(color: KA.muted)),
              ]),
            )
          : gpsError != null
              ? GpsGate(error: gpsError!, onRetry: _locate)
              : Stack(children: [
                  Positioned.fill(
                    child: KaMap(
                      controller: mapCtrl,
                      center: me!,
                      me: me,
                      destination: dest,
                      route: info?.points ?? const [],
                      onTap: (p) => _setDest(p),
                    ),
                  ),
                  Positioned(left: 16, right: 16, top: 12, child: _searchBox()),
                  Positioned(
                    right: 16,
                    bottom: 330,
                    child: FloatingActionButton.small(
                      heroTag: 'me',
                      backgroundColor: KA.black,
                      foregroundColor: KA.gold,
                      tooltip: tr('my_position'),
                      onPressed: () => mapCtrl.move(me!, 16),
                      child: const Icon(Icons.my_location),
                    ),
                  ),
                  Align(alignment: Alignment.bottomCenter, child: _panel()),
                ]),
    );
  }

  Widget _searchBox() => Column(children: [
        Material(
          color: KA.black,
          borderRadius: BorderRadius.circular(14),
          child: TextField(
            controller: searchCtrl,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            onChanged: (q) {
              if (q.length >= 4) _search(q);
            },
            decoration: InputDecoration(
              hintText: tr('search_dest'),
              prefixIcon: const Icon(Icons.search, color: KA.gold),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: KA.goldBorder)),
              enabledBorder:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: KA.goldBorder)),
            ),
          ),
        ),
        if (results.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: KA.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: KA.border)),
            child: Column(
              children: results
                  .map((p) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.place_outlined, color: KA.gold),
                        title: Text(p.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          searchCtrl.text = p.label;
                          _setDest(p.point, p.label);
                        },
                      ))
                  .toList(),
            ),
          ),
      ]);

  Widget _panel() {
    final atMin = current <= minP;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: const BoxDecoration(
        color: Color(0xFF111111),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: Color(0xFF2A2410))),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.radio_button_checked, color: KA.gold, size: 16),
          const SizedBox(width: 10),
          Expanded(child: Text(fromLabel.isEmpty ? tr('my_position') : fromLabel, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.location_on, color: KA.gold, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(dest == null ? tr('tap_map') : destLabel,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: dest == null ? KA.muted : KA.text)),
          ),
        ]),
        const SizedBox(height: 12),
        if (!inZone)
          Text(tr('out_of_zone'), style: const TextStyle(color: KA.danger, fontWeight: FontWeight.w700))
        else if (routing)
          Row(children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold)),
            const SizedBox(width: 10),
            Text(tr('calculating'), style: const TextStyle(color: KA.muted)),
          ])
        else if (info != null) ...[
          Row(children: [
            Text('${info!.km.toStringAsFixed(1).replaceAll('.', ',')} km · ${info!.minutes} min · $cityLabel',
                style: const TextStyle(color: KA.muted, fontSize: 13)),
            const Spacer(),
            Text(mad(taxiP), style: const TextStyle(color: KA.muted, fontSize: 13, decoration: TextDecoration.lineThrough)),
          ]),
          const SizedBox(height: 10),
          KCard(
            goldEdge: true,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _round(Icons.remove, atMin ? null : () => setState(() => offer = current - 1)),
                Text(mad(current), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: KA.goldLight)),
                _round(Icons.add, () => setState(() => offer = current + 1)),
              ]),
              const SizedBox(height: 6),
              Text('${tr('min_price')} : ${mad(minP)}${Tarifs.isNight(DateTime.now()) ? ' · ${tr('night')}' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KA.goldLight)),
              if (atMin)
                Text(tr('cant_lower'), style: const TextStyle(fontSize: 11, color: KA.danger)),
            ]),
          ),
        ] else
          Text(tr('choose_dest'), style: const TextStyle(color: KA.muted)),
        const SizedBox(height: 14),
        creating
            ? const Center(child: CircularProgressIndicator(color: KA.gold))
            : GoldButton(
                label: tr('find_driver'),
                onPressed: (info == null || routing || !inZone) ? null : _startSearch,
              ),
      ]),
    );
  }

  Widget _round(IconData icon, VoidCallback? onTap) => SizedBox(
        width: 46,
        height: 46,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
            foregroundColor: KA.gold,
            side: BorderSide(color: onTap == null ? KA.border : KA.gold, width: 1.5),
          ),
          child: Icon(icon),
        ),
      );
}

/// Ouvre le téléphone pour appeler.
Future<void> callPhone(String phone) async {
  final uri = Uri(scheme: 'tel', path: phone.replaceAll(' ', ''));
  await launchUrl(uri);
}

String kmText(double km) => '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

/// Minutes estimées pour arriver (environ 25 km/h en ville).
int etaMinutes(LatLng a, LatLng b) {
  final km = const Distance().as(LengthUnit.Meter, a, b) / 1000;
  return (km / 0.42).ceil().clamp(1, 120);
}

/// 4 · Recherche : offres réelles des chauffeurs, mises à jour toutes les 3 secondes.
class SearchingScreen extends StatefulWidget {
  final String rideId;
  final int offer;
  final String from, to;
  final LatLng pickup;
  const SearchingScreen({
    super.key,
    required this.rideId,
    required this.offer,
    required this.from,
    required this.to,
    required this.pickup,
  });
  @override
  State<SearchingScreen> createState() => _SearchingScreenState();
}

class _SearchingScreenState extends State<SearchingScreen> {
  List<Map<String, dynamic>> offers = [];
  final Map<String, LatLng?> driverPos = {};
  Timer? timer;
  bool accepting = false;
  bool closed = false;

  @override
  void initState() {
    super.initState();
    _poll();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (accepting || closed) return;
    try {
      final r = await Backend.ride(widget.rideId);
      if (!mounted) return;
      if (r == null || r['status'] == 'cancelled') {
        closed = true;
        Navigator.pop(context);
        return;
      }
      final list = await Backend.offersFor(widget.rideId);
      for (final o in list) {
        final id = o['driver_id'] as String;
        if (!driverPos.containsKey(id)) driverPos[id] = await Backend.driverPosition(id);
      }
      if (mounted) setState(() => offers = list);
    } catch (_) {}
  }

  Future<void> _accept(Map<String, dynamic> o) async {
    setState(() => accepting = true);
    try {
      await Backend.acceptOffer(o['id'] as String);
      if (!mounted) return;
      closed = true;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => PassengerRideScreen(rideId: widget.rideId)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => accepting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
  }

  Future<void> _cancel() async {
    closed = true;
    try {
      await Backend.cancelRide(widget.rideId);
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr('offers'))),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), children: [
                KCard(
                  goldEdge: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${widget.from} → ${widget.to}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                    const SizedBox(height: 4),
                    Text('${tr('your_offer')} : ${mad(widget.offer)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(offers.isEmpty ? tr('searching_drivers') : '${offers.length} ${tr('drivers_replied')}',
                        style: const TextStyle(color: KA.muted, fontSize: 13)),
                  ),
                ]),
                const SizedBox(height: 12),
                ...offers.map(_card),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: TextButton(onPressed: _cancel, child: Text(tr('cancel_request'))),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> o) {
    final name = (o['driver_name'] ?? '').toString();
    final initials = name.trim().isEmpty ? '?' : name.trim().split(RegExp(r'\s+')).map((w) => w[0]).take(2).join().toUpperCase();
    final pos = driverPos[o['driver_id']];
    final eta = pos == null ? null : etaMinutes(pos, widget.pickup);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: KCard(
        child: Column(children: [
          Row(children: [
            InitialsAvatar(initials),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Row(children: [
                  const Icon(Icons.directions_car, color: KA.gold, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text((o['car_model'] ?? '').toString(),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ]),
                Text((o['plate'] ?? '').toString(), style: const TextStyle(fontSize: 11, color: KA.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${o['price']}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: KA.goldLight)),
              Text(eta == null ? 'MAD' : 'MAD · $eta min', style: const TextStyle(fontSize: 11, color: KA.muted)),
            ]),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: accepting ? null : () => _accept(o),
              style: FilledButton.styleFrom(
                backgroundColor: KA.gold,
                foregroundColor: KA.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('${tr('accept')} ${mad(o['price'] as int)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 5 · Course du passager : position réelle du chauffeur.
class PassengerRideScreen extends StatefulWidget {
  final String rideId;
  const PassengerRideScreen({super.key, required this.rideId});
  @override
  State<PassengerRideScreen> createState() => _PassengerRideScreenState();
}

class _PassengerRideScreenState extends State<PassengerRideScreen> {
  Map<String, dynamic>? ride;
  Map<String, dynamic>? contact;
  LatLng? car;
  LatLng? myPos;
  bool framed = false;
  final mapCtrl = MapController();
  StreamSubscription<LatLng>? posSub;
  Timer? timer;
  bool done = false;

  @override
  void initState() {
    super.initState();
    _poll();
    timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    // Ma position en direct, envoyée au chauffeur.
    currentPosition().then((g) {
      if (g.position != null) _myPosition(g.position!);
    }).catchError((_) {});
    posSub = positionStream().listen(_myPosition, onError: (_) {});
  }

  void _myPosition(LatLng p) {
    if (!mounted) return;
    setState(() => myPos = p);
    Backend.passengerPosition(widget.rideId, p).catchError((_) {});
  }

  @override
  void dispose() {
    timer?.cancel();
    posSub?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (done) return;
    try {
      final r = await Backend.ride(widget.rideId);
      if (!mounted || r == null) return;
      contact ??= await Backend.rideContact(widget.rideId);
      final d = r['driver_id'] as String?;
      final pos = d == null ? null : await Backend.driverPosition(d);
      if (!mounted) return;
      setState(() {
        ride = r;
        car = pos ?? car;
      });
      if (!framed && car != null) {
        framed = true;
        final pickup = LatLng((r['from_lat'] as num).toDouble(), (r['from_lng'] as num).toDouble());
        try {
          mapCtrl.fitCamera(CameraFit.coordinates(
              coordinates: [car!, myPos ?? pickup], padding: const EdgeInsets.fromLTRB(60, 140, 60, 380), maxZoom: 16));
        } catch (_) {}
      }
      final st = r['status'];
      if (st == 'completed') {
        done = true;
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => DoneScreen(price: (r['final_price'] ?? 0) as int)));
      } else if (st == 'cancelled') {
        done = true;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('ride_cancelled'))));
        Navigator.pop(context);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final r = ride;
    if (r == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: KA.gold)));
    }
    final pickup = LatLng((r['from_lat'] as num).toDouble(), (r['from_lng'] as num).toDouble());
    final dest = LatLng((r['to_lat'] as num).toDouble(), (r['to_lng'] as num).toDouble());
    final onTrip = r['status'] == 'in_progress';
    final eta = car == null ? null : etaMinutes(car!, onTrip ? dest : pickup);
    final name = (contact?['name'] ?? '').toString();
    final phone = (contact?['phone'] ?? '').toString();
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: KaMap(
            controller: mapCtrl,
            center: car ?? pickup,
            zoom: 15,
            me: myPos ?? pickup,
            pickup: onTrip ? null : pickup,
            destination: dest,
            car: car,
          ),
        ),
        Positioned(
          right: 16,
          bottom: 330,
          child: FloatingActionButton.small(
            heroTag: 'taxi',
            backgroundColor: KA.black,
            foregroundColor: KA.gold,
            onPressed: car == null ? null : () => mapCtrl.move(car!, 16),
            child: const Icon(Icons.local_taxi),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Container(
              height: 56,
              decoration: BoxDecoration(color: KA.black, borderRadius: BorderRadius.circular(16), border: Border.all(color: KA.goldBorder)),
              alignment: Alignment.center,
              child: Text(
                onTrip ? tr('on_trip') : (eta == null ? tr('driver_coming') : '${tr('arrival_in')} $eta min'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: KA.goldLight),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            decoration: const BoxDecoration(color: Color(0xFF111111), borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(onTrip ? tr('on_trip') : tr('driver_coming'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Row(children: [
                InitialsAvatar(name.isEmpty ? '?' : name[0].toUpperCase(), size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text(phone, style: const TextStyle(fontSize: 12, color: KA.muted)),
                  ]),
                ),
                if (phone.isNotEmpty)
                  IconButton.filled(
                    tooltip: tr('call'),
                    onPressed: () => callPhone(phone),
                    style: IconButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
                    icon: const Icon(Icons.call),
                  ),
              ]),
              const SizedBox(height: 14),
              KCard(
                child: Row(children: [
                  const Icon(Icons.directions_car, color: KA.gold, size: 26),
                  const SizedBox(width: 10),
                  Expanded(child: Text((contact?['car_model'] ?? '').toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(border: Border.all(color: KA.gold, width: 1.5), borderRadius: BorderRadius.circular(8)),
                    child: Text((contact?['plate'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Text(tr('agreed_price'), style: const TextStyle(color: KA.muted)),
                const Spacer(),
                Text(mad((r['final_price'] ?? 0) as int), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
              ]),
              if (!onTrip) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () async {
                    done = true;
                    await Backend.cancelRide(widget.rideId);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(tr('cancel_request'), style: const TextStyle(color: KA.danger)),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Fin de course
class DoneScreen extends StatefulWidget {
  final int price;
  const DoneScreen({super.key, required this.price});
  @override
  State<DoneScreen> createState() => _DoneScreenState();
}

class _DoneScreenState extends State<DoneScreen> {
  int stars = 5;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            const Spacer(),
            const Icon(Icons.check_circle, color: KA.gold, size: 80),
            const SizedBox(height: 16),
            Text(tr('trip_done'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 24),
            Text(tr('pay_cash'), style: const TextStyle(color: KA.muted)),
            Text(mad(widget.price), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: KA.goldLight)),
            const SizedBox(height: 28),
            Text(tr('rate'), style: const TextStyle(color: KA.muted)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                5,
                (i) => IconButton(
                  onPressed: () => setState(() => stars = i + 1),
                  icon: Icon(i < stars ? Icons.star : Icons.star_border, color: KA.gold, size: 34),
                ),
              ),
            ),
            const Spacer(),
            SizedBox(width: double.infinity, child: GoldButton(label: tr('new_trip'), onPressed: () => Navigator.pop(context))),
          ]),
        ),
      ),
    );
  }
}
