import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_users.dart';
import 'backend.dart';
import 'badges.dart';
import 'chat.dart';
import 'geo.dart';
import 'real_map.dart';
import 'safety_actions.dart';
import 'drawer.dart';
import 'prefs.dart';

import 'i18n.dart';
import 'register.dart';
import 'tarifs.dart';
import 'theme.dart';

/// 3 · Accueil passager : « Où et pour combien ? », catégories, prix, recherche de chauffeurs.
class PriceScreen extends StatefulWidget {
  const PriceScreen({super.key});
  @override
  State<PriceScreen> createState() => _PriceScreenState();
}

const categorySeats = {'course': 4, 'confort': 4, 'moto': 1};
const categoryIcons = {'course': Icons.directions_car, 'confort': Icons.airline_seat_recline_extra, 'moto': Icons.two_wheeler};

class _PriceScreenState extends State<PriceScreen> {
  final t = Tarifs.instance;
  final mapCtrl = MapController();
  final searchCtrl = TextEditingController();
  String? gpsError;
  bool locating = true;
  LatLng? me;
  String fromLabel = '';
  LatLng? pickup; // point de prise en charge (centre de la carte)
  Timer? pickupTimer;
  bool movingMap = false;
  LatLng? dest;
  String destLabel = '';
  RouteInfo? info;
  bool routing = false;
  List<Place> results = [];
  List<Map<String, dynamic>> recent = [];
  List<NearCar> cars = [];
  Timer? carsTimer;
  String category = 'course';
  int? offer;
  bool creating = false;
  bool searching = false;
  Timer? searchTimer;

  String? countryCode;
  String? meCity;
  LatLng? get from => pickup ?? me;
  String get city => from == null ? 'maroc' : tariffZone(from!);
  String get cityLabel => meCity ?? (me == null ? 'Maroc' : nearestCityName(me!));
  bool get inZone => me == null || (countryCode != null ? countryCode == 'ma' : roughlyInMorocco(me!));
  int minFor(String cat) => info == null ? 0 : t.minPrice(city, info!.km, category: cat);
  int get minP => minFor(category);
  int get current => (offer == null || offer! < minP) ? minP : offer!;

  @override
  void initState() {
    super.initState();
    t.addListener(_refresh);
    Backend.loadTariffs();
    _locate();
    Backend.recentDestinations().then((r) {
      if (mounted) setState(() => recent = r);
    }).catchError((_) {});
    carsTimer = Timer.periodic(const Duration(seconds: 10), (_) => _loadCars());
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    t.removeListener(_refresh);
    carsTimer?.cancel();
    pickupTimer?.cancel();
    searchTimer?.cancel();
    searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCars() async {
    if (me == null) return;
    final c = await Backend.nearbyDrivers(me!, category);
    if (mounted) setState(() => cars = c);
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
        pickup = r.position;
        locating = false;
      });
      _loadCars();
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

  /// La carte a bougé : le centre devient le point de prise en charge.
  void _mapMoved(LatLng c, bool gesture) {
    if (!gesture || dest != null) return;
    if (!movingMap) setState(() => movingMap = true);
    pickup = c;
    pickupTimer?.cancel();
    pickupTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      setState(() => movingMap = false);
      final info = await placeInfo(c);
      if (!mounted || pickup != c) return;
      setState(() {
        fromLabel = info.label;
        countryCode = info.countryCode;
        meCity = info.city;
      });
    });
  }

  Future<void> _setDest(LatLng p, [String? label]) async {
    FocusScope.of(context).unfocus();
    setState(() {
      dest = p;
      destLabel = label ?? '…';
      results = [];
      searching = false;
      routing = true;
      offer = null;
    });
    final r = await route(from!, p);
    final name = label ?? await placeName(p);
    // L'utilisateur est revenu en arrière ou a choisi une autre destination entre-temps.
    if (!mounted || dest != p) return;
    setState(() {
      info = r;
      destLabel = name;
      routing = false;
    });
    try {
      mapCtrl.fitCamera(CameraFit.coordinates(coordinates: [from!, p], padding: const EdgeInsets.fromLTRB(50, 170, 50, 420)));
    } catch (_) {}
  }

  void _clearDest() => setState(() {
        dest = null;
        info = null;
        destLabel = '';
        offer = null;
        searchCtrl.clear();
      });

  Future<void> _search(String q) async {
    final r = await autocompletePlaces(q, near: from ?? me, lang: appLang.value);
    if (mounted && searchCtrl.text.trim() == q.trim()) setState(() => results = r);
  }

  Future<void> _startSearch() async {
    final fromText = fromLabel.isEmpty ? tr('my_position') : fromLabel;
    setState(() => creating = true);
    try {
      final id = await Backend.createRide(
        category: category,
        zone: city,
        city: cityLabel,
        from: from!,
        fromLabel: fromText,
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
          builder: (_) => SearchingScreen(rideId: id, offer: current, from: fromText, to: destLabel, pickup: this.from!),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => creating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (locating) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(color: KA.gold),
            const SizedBox(height: 16),
            Text(tr('locating'), style: const TextStyle(color: KA.muted)),
          ]),
        ),
      );
    }
    if (gpsError != null) return Scaffold(body: SafeArea(child: GpsGate(error: gpsError!, onRetry: _locate)));
    return Scaffold(
      drawer: const KaDrawer(),
      body: Stack(children: [
        Positioned.fill(
          child: KaMap(
            controller: mapCtrl,
            center: me!,
            me: me,
            destination: dest,
            route: dest == null ? const [] : (info?.points ?? const []),
            pickup: dest == null ? null : from,
            cars: dest == null ? cars : const [],
            onTap: dest == null ? null : (p) => _setDest(p),
            onMoved: _mapMoved,
          ),
        ),
        if (dest == null) _centerPin(),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: dest == null ? _topHome() : _topRoute(),
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: dest == null ? MediaQuery.of(context).size.height * 0.46 + 12 : MediaQuery.of(context).size.height * 0.62 + 12,
          child: FloatingActionButton.small(
            heroTag: 'me',
            backgroundColor: KA.black,
            foregroundColor: KA.gold,
            tooltip: tr('my_position'),
            onPressed: () {
              mapCtrl.move(me!, 16);
              _mapMoved(me!, true);
            },
            child: const Icon(Icons.near_me),
          ),
        ),
        Align(alignment: Alignment.bottomCenter, child: dest == null ? _panelHome() : _panelRoute()),
      ]),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap, {String? tooltip}) => Material(
        color: KA.black,
        shape: const CircleBorder(),
        elevation: 3,
        child: IconButton(tooltip: tooltip, icon: Icon(icon, color: KA.gold), onPressed: onTap),
      );

  Widget _topHome() => Row(children: [
        Builder(builder: (ctx) => _roundBtn(Icons.menu, () => Scaffold.of(ctx).openDrawer(), tooltip: tr('menu'))),
        const Spacer(),
      ]);

  /// Épingle fixe au centre de la carte avec l'étiquette « Point de prise en charge ».
  Widget _centerPin() {
    final walk = (me == null || pickup == null) ? 0.0 : const Distance().as(LengthUnit.Meter, me!, pickup!);
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(builder: (context, c) {
          final cx = c.maxWidth / 2, cy = c.maxHeight / 2;
          return Stack(children: [
            // bulle + épingle : la pointe touche le centre
            Positioned(
              left: 24,
              right: 24,
              bottom: c.maxHeight - cy,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedOpacity(
                  opacity: movingMap ? 0 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 280),
                    padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10)],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr('pickup_point'), style: const TextStyle(fontSize: 12, color: Color(0xFF666666))),
                          Text(fromLabel.isEmpty ? tr('my_position') : fromLabel,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF111111))),
                        ]),
                      ),
                      const Icon(Icons.chevron_right, color: Color(0xFF111111)),
                    ]),
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedSlide(
                  offset: movingMap ? const Offset(0, -0.25) : Offset.zero,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: KA.black, borderRadius: BorderRadius.circular(12), border: Border.all(color: KA.gold, width: 2)),
                    child: const Icon(Icons.emoji_people, color: KA.goldLight, size: 30),
                  ),
                ),
                Container(width: 3, height: 16, color: KA.black),
              ]),
            ),
            if (walk > 15 && !movingMap)
              Positioned(
                left: cx - 60,
                width: 120,
                top: cy + 12,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: KA.black, borderRadius: BorderRadius.circular(10)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.directions_walk, color: Colors.white, size: 16),
                      const SizedBox(width: 4),
                      Text(walk < 1000 ? '${walk.round()} m' : kmText(walk / 1000),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
      ),
    );
  }

  Widget _topRoute() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _roundBtn(Icons.arrow_back, _clearDest),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: KA.black, borderRadius: BorderRadius.circular(14), border: Border.all(color: KA.goldBorder)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.person_pin_circle, color: KA.gold, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(fromLabel.isEmpty ? tr('my_position') : fromLabel, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.flag, color: KA.gold, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('$destLabel${info == null ? '' : '  ~${info!.minutes} min'}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
            ]),
          ),
        ),
      ]);

  BoxDecoration get _panelDeco => const BoxDecoration(
        color: Color(0xFF111111),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: Color(0xFF2A2410))),
      );

  Widget _handle() => Center(
        child: Container(width: 44, height: 5, margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(color: const Color(0xFF333333), borderRadius: BorderRadius.circular(3))),
      );

  Widget _panelHome() {
    final items = searching || results.isNotEmpty
        ? results.map((p) => _placeTile(p.label, p.point, subtitle: p.subtitle)).toList()
        : recent
            .where((r) => !RegExp(r'^-?[0-9.]+, *-?[0-9.]+$').hasMatch((r['to_label'] ?? '').toString().trim()))
            .take(4)
            .map((r) => _placeTile((r['to_label'] ?? '').toString(),
                LatLng((r['to_lat'] as num).toDouble(), (r['to_lng'] as num).toDouble()), icon: Icons.history))
            .toList();
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.46),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: _panelDeco,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _handle(),
          _categoryChips(),
          const SizedBox(height: 12),
          TextField(
            controller: searchCtrl,
            textInputAction: TextInputAction.search,
            onTap: () => setState(() => searching = true),
            onSubmitted: _search,
            onChanged: (q) {
              searchTimer?.cancel();
              if (q.trim().length < 2) {
                setState(() => results = []);
                return;
              }
              searchTimer = Timer(const Duration(milliseconds: 350), () => _search(q));
            },
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: tr('where_how_much'),
              prefixIcon: const Icon(Icons.search, color: KA.gold),
              filled: true,
              fillColor: KA.surface2,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 6),
          if (!inZone)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(tr('out_of_zone'), style: const TextStyle(color: KA.danger, fontWeight: FontWeight.w700)),
            ),
          ...items,
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(tr('drag_map'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            ),
        ]),
      ),
    );
  }

  Widget _placeTile(String label, LatLng p, {IconData icon = Icons.place_outlined, String subtitle = ''}) {
    final km = me == null ? null : const Distance().as(LengthUnit.Meter, me!, p) / 1000;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CircleAvatar(radius: 18, backgroundColor: KA.surface2, child: Icon(icon, color: KA.muted, size: 20)),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      subtitle: subtitle.isEmpty
          ? null
          : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: KA.muted)),
      trailing: km == null ? null : Text(kmText(km), style: const TextStyle(color: KA.muted)),
      onTap: () {
        searchCtrl.text = label;
        _setDest(p, subtitle.isEmpty ? label : '$label, $subtitle');
      },
    );
  }

  Widget _categoryChips() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: categoryIcons.entries
              .map((e) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() {
                          category = e.key;
                          offer = null;
                        });
                        _loadCars();
                      },
                      child: Container(
                        width: 96,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: category == e.key ? KA.goldBorder : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: category == e.key ? KA.gold : Colors.transparent),
                        ),
                        child: Column(children: [
                          Icon(e.value, color: category == e.key ? KA.goldLight : KA.muted, size: 30),
                          const SizedBox(height: 4),
                          Text(tr('cat_${e.key}'), style: TextStyle(fontWeight: FontWeight.w700, color: category == e.key ? KA.goldLight : KA.text)),
                        ]),
                      ),
                    ),
                  ))
              .toList(),
        ),
      );

  Widget _panelRoute() {
    final atMin = current <= minP;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.62),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: _panelDeco,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _handle(),
        Flexible(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!inZone)
                Text(tr('out_of_zone'), style: const TextStyle(color: KA.danger, fontWeight: FontWeight.w700))
              else if (routing || info == null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold)),
                    const SizedBox(width: 10),
                    Text(tr('calculating'), style: const TextStyle(color: KA.muted)),
                  ]),
                )
              else
                for (final cat in categoryIcons.keys)
                  cat == category
                      ? Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: KA.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: KA.gold, width: 1.5),
                          ),
                          child: Column(children: [
                            _catRow(cat, selected: true),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Column(children: [
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  _round(Icons.remove, atMin ? null : () => setState(() => offer = current - 1)),
                                  Text(mad(current), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: KA.goldLight)),
                                  _round(Icons.add, () => setState(() => offer = current + 1)),
                                ]),
                                const SizedBox(height: 4),
                                Text(
                                  atMin ? tr('cant_lower') : tr('more_offers'),
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: atMin ? KA.danger : KA.gold),
                                ),
                              ]),
                            ),
                          ]),
                        )
                      : InkWell(
                          onTap: () {
                            setState(() {
                              category = cat;
                              offer = null;
                            });
                            _loadCars();
                          },
                          child: _catRow(cat),
                        ),
            ]),
          ),
        ),
        const Divider(color: Color(0xFF2A2A2A)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.bolt, color: KA.gold),
          title: Text('${tr('auto_accept')} ${mad(current)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          value: Prefs.autoAccept,
          onChanged: (v) => setState(() {
            Prefs.autoAccept = v;
            Prefs.save();
          }),
        ),
        Row(children: [
          const Padding(
            padding: EdgeInsetsDirectional.only(end: 12),
            child: Icon(Icons.payments, color: Color(0xFF6FCF97), size: 30),
          ),
          Expanded(
            child: creating
                ? const Center(child: CircularProgressIndicator(color: KA.gold))
                : GoldButton(
                    label: tr('find_drivers'),
                    onPressed: (info == null || routing || !inZone) ? null : _startSearch,
                  ),
          ),
        ]),
      ]),
    );
  }

  Widget _catRow(String cat, {bool selected = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Icon(categoryIcons[cat], size: 38, color: selected ? KA.goldLight : KA.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('cat_$cat'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Row(children: [
                const Icon(Icons.person, size: 13, color: KA.muted),
                Expanded(
                  child: Text(' ${categorySeats[cat]} · ${tr('cat_${cat}_text')}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: KA.muted)),
                ),
              ]),
            ]),
          ),
          if (!selected) Text('~${mad(minFor(cat))}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _round(IconData icon, VoidCallback? onTap) => SizedBox(
        width: 48,
        height: 48,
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

/// Photo de profil (serveur) ou initiales.
class ProfilePic extends StatelessWidget {
  final String? path;
  final String name;
  final double size;
  const ProfilePic({super.key, required this.path, required this.name, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().isEmpty
        ? '?'
        : name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => w[0]).take(2).join().toUpperCase();
    final fallback = InitialsAvatar(initials, size: size);
    if (path == null || path!.isEmpty) return fallback;
    return FutureBuilder<String?>(
      future: Backend.photoUrl(path!),
      builder: (_, snap) => snap.data == null
          ? fallback
          : ClipOval(
              child: Image.network(snap.data!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
            ),
    );
  }
}

String ratingText(dynamic r) => ((r ?? 5) as num).toDouble().toStringAsFixed(2).replaceAll('.', ',');

/// 4 · Choisir un conducteur : offres réelles, mises à jour toutes les 3 secondes.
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
  final Set<String> refused = {};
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
      final list = (await Backend.offersFor(widget.rideId)).where((o) => !refused.contains(o['id'])).toList();
      for (final o in list) {
        final id = o['driver_id'] as String;
        if (!driverPos.containsKey(id)) driverPos[id] = await Backend.driverPosition(id);
      }
      if (!mounted) return;
      setState(() => offers = list);
      // Acceptation automatique de la première offre à mon prix.
      if (Prefs.autoAccept) {
        final mine = list.where((o) => o['price'] == widget.offer).toList();
        if (mine.isNotEmpty) _accept(mine.first);
      }
    } catch (_) {}
  }

  Future<void> _accept(Map<String, dynamic> o) async {
    if (accepting) return;
    setState(() => accepting = true);
    try {
      await Backend.acceptOffer(o['id'] as String);
      if (!mounted) return;
      closed = true;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PassengerRideScreen(rideId: widget.rideId)));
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
        body: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(children: [
                FilledButton.icon(
                  onPressed: _cancel,
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8A2A22), foregroundColor: Colors.white),
                  icon: const Icon(Icons.close),
                  label: Text(tr('cancel')),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(tr('choose_driver'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                const Icon(Icons.verified_user, color: KA.gold, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(tr('drivers_checked'), style: const TextStyle(color: KA.muted))),
              ]),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: offers.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const CircularProgressIndicator(color: KA.gold),
                        const SizedBox(height: 16),
                        Text(tr('searching_drivers'), style: const TextStyle(color: KA.muted)),
                        const SizedBox(height: 6),
                        Text('${tr('your_offer')} : ${mad(widget.offer)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (Prefs.autoAccept) ...[
                          const SizedBox(height: 6),
                          Text(tr('auto_accept_on'), style: const TextStyle(color: KA.gold, fontSize: 12)),
                        ],
                      ]),
                    )
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: offers.map(_card).toList()),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> o) {
    final name = (o['driver_name'] ?? '').toString();
    final pos = driverPos[o['driver_id']];
    final eta = pos == null ? null : etaMinutes(pos, widget.pickup);
    final price = o['price'] as int;
    final car = [o['car_model'], o['car_color']].where((x) => x != null && x.toString().trim().isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: KA.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: KA.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(mad(price), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: KA.goldLight)),
          const SizedBox(width: 12),
          if (eta != null) Text('$eta min', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: KA.muted)),
        ]),
        if (price == widget.offer)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: KA.goldBorder, borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.thumb_up, color: KA.goldLight, size: 16),
              const SizedBox(width: 6),
              Text(tr('your_price'), style: const TextStyle(color: KA.goldLight, fontWeight: FontWeight.w700)),
            ]),
          ),
        const SizedBox(height: 12),
        Row(children: [
          ProfilePic(path: o['driver_photo'] as String?, name: name, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Icon(Icons.star, color: KA.gold, size: 16),
                Text(ratingText(o['driver_rating']), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${o['driver_rides'] ?? 0} ${tr('rides_word')}', style: const TextStyle(color: KA.muted)),
                LevelBadge(rides: (o['driver_rides'] ?? 0) as int),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.directions_car, color: KA.gold, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(car, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: accepting ? null : () => setState(() {
                  refused.add(o['id'] as String);
                  offers.remove(o);
                }),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2A2A2A), foregroundColor: KA.text),
                child: Text(tr('decline'), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: accepting ? null : () => _accept(o),
                style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
                child: Text(tr('accept'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
          ),
        ]),
      ]),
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
  RouteInfo? carRoute; // itinéraire du taxi
  DateTime? carRouteAt;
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

  String _tripInfo() => tripText(
        driver: (contact?['name'] ?? '').toString(),
        car: [contact?['car_model'], contact?['car_color']].where((x) => x != null && '$x'.trim().isNotEmpty).join(' '),
        plate: (contact?['plate'] ?? '').toString(),
        to: (ride?['to_label'] ?? '').toString(),
        where: myPos ?? car,
      );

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
      // Itinéraire du taxi : vers moi, puis vers la destination (toutes les 20 s).
      if (car != null && (carRouteAt == null || DateTime.now().difference(carRouteAt!).inSeconds >= 20)) {
        carRouteAt = DateTime.now();
        final target = r['status'] == 'in_progress'
            ? LatLng((r['to_lat'] as num).toDouble(), (r['to_lng'] as num).toDouble())
            : LatLng((r['from_lat'] as num).toDouble(), (r['from_lng'] as num).toDouble());
        route(car!, target).then((info) {
          if (mounted) setState(() => carRoute = info);
        }).catchError((_) {});
      }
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
            context, MaterialPageRoute(builder: (_) => DoneScreen(rideId: widget.rideId, price: (r['final_price'] ?? 0) as int)));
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
    final eta = carRoute != null ? carRoute!.minutes : (car == null ? null : etaMinutes(car!, onTrip ? dest : pickup));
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
            carHeading: Backend.lastDriverHeading,
            route: carRoute?.points ?? const [],
          ),
        ),
        Positioned(
          left: 16,
          bottom: 330,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SosButton(tripInfo: _tripInfo),
            const SizedBox(height: 10),
            FloatingActionButton.small(
              heroTag: 'share',
              backgroundColor: KA.black,
              foregroundColor: KA.gold,
              tooltip: tr('share'),
              onPressed: () => shareTrip(_tripInfo()),
              child: const Icon(Icons.share),
            ),
          ]),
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
                ProfilePic(path: contact?['photo'] as String?, name: name, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Row(children: [
                      const Icon(Icons.star, color: KA.gold, size: 15),
                      Text(' ${ratingText(contact?['rating'])} · ${contact?['rides'] ?? 0} ${tr('rides_word')}',
                          style: const TextStyle(fontSize: 12, color: KA.muted)),
                    ]),
                    const SizedBox(height: 4),
                    LevelBadge(rides: (contact?['rides'] ?? 0) as int, size: 11),
                  ]),
                ),
                IconButton.filledTonal(
                  tooltip: tr('message'),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => ChatScreen(rideId: widget.rideId, otherName: name))),
                  icon: const Icon(Icons.chat_bubble_outline, color: KA.gold),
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
                  Expanded(
                    child: Text(
                      [contact?['car_model'], contact?['car_color']].where((x) => x != null && '$x'.trim().isNotEmpty).join(' · '),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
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
                    final reason = await askCancelReason(context, driver: false);
                    if (reason == null) return;
                    done = true;
                    try {
                      await Backend.cancelWithReason(widget.rideId, reason);
                    } catch (_) {}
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

/// Fin de course (passager) : note du chauffeur, qualités, commentaire, prix.
class DoneScreen extends StatefulWidget {
  final String rideId;
  final int price;
  const DoneScreen({super.key, required this.rideId, required this.price});
  @override
  State<DoneScreen> createState() => _DoneScreenState();
}

const goodTags = ['tag_music', 'tag_clean', 'tag_safe', 'tag_car', 'tag_polite', 'tag_fast'];
const badTags = ['tag_late', 'tag_dirty', 'tag_unsafe', 'tag_rude', 'tag_route', 'tag_price'];

class _DoneScreenState extends State<DoneScreen> {
  int stars = 5;
  final Set<String> tags = {};
  final comment = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    setState(() => saving = true);
    try {
      await Backend.rateRide(widget.rideId, stars, tags: tags.toList(), comment: comment.text.trim());
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final list = stars >= 4 ? goodTags : badTags;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton.filledTonal(onPressed: saving ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ),
              const SizedBox(height: 8),
              Text(tr('stars_$stars'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(stars >= 4 ? tr('rate_good_text') : tr('rate_bad_text'),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Color(0xFFD8D2C4))),
              const SizedBox(height: 18),
              StarPicker(
                value: stars,
                size: 46,
                onChanged: (v) => setState(() {
                  if ((v >= 4) != (stars >= 4)) tags.clear();
                  stars = v;
                }),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: list
                    .map((t) => FilterChip(
                          label: Text(tr(t), style: const TextStyle(fontSize: 15)),
                          selected: tags.contains(t),
                          showCheckmark: false,
                          selectedColor: KA.goldBorder,
                          backgroundColor: KA.surface2,
                          side: BorderSide(color: tags.contains(t) ? KA.gold : KA.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          onSelected: (on) => setState(() => on ? tags.add(t) : tags.remove(t)),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: comment,
                maxLines: 3,
                minLines: 1,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: tr('comments'),
                  filled: true,
                  fillColor: KA.surface2,
                  counterText: '',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
            ]),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            decoration: const BoxDecoration(color: Color(0xFF111111), borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.payments, color: Color(0xFF6FCF97), size: 32),
                const SizedBox(width: 14),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(mad(widget.price), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  Text(tr('ride_payment'), style: const TextStyle(color: KA.muted)),
                ]),
              ]),
              const SizedBox(height: 16),
              saving
                  ? const Center(child: CircularProgressIndicator(color: KA.gold))
                  : GoldButton(label: tr('done'), onPressed: _finish),
            ]),
          ),
        ]),
      ),
    );
  }
}

class StarPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final double size;
  const StarPicker({super.key, required this.value, required this.onChanged, this.size = 38});
  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          5,
          (i) => IconButton(
            onPressed: () => onChanged(i + 1),
            icon: Icon(i < value ? Icons.star : Icons.star_border, color: KA.gold, size: size),
          ),
        ),
      );
}

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Reçu d'une course (passager ou chauffeur) : durée, distance, personne, note, revenus.
class ReceiptScreen extends StatefulWidget {
  final Map<String, dynamic> ride;
  const ReceiptScreen({super.key, required this.ride});
  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  Map<String, dynamic>? contact;
  int stars = 0;

  @override
  void initState() {
    super.initState();
    Backend.rideContact(widget.ride['id'] as String).then((c) {
      if (mounted) setState(() => contact = c);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final iAmDriver = r['driver_id'] == Backend.user?.id;
    final done = r['status'] == 'completed';
    final price = (r['final_price'] ?? r['offer'] ?? 0) as int;
    final commission = ((r['commission'] ?? 0) as num).toDouble();
    final created = DateTime.tryParse((r['created_at'] ?? '').toString())?.toLocal();
    final st = DateTime.tryParse((r['started_at'] ?? '').toString());
    final en = DateTime.tryParse((r['completed_at'] ?? '').toString());
    final minutes = (st != null && en != null) ? en.difference(st).inMinutes.clamp(1, 999) : (r['minutes'] ?? 0);
    final name = (contact?['name'] ?? (iAmDriver ? r['passenger_name'] : '') ?? '').toString();
    final phone = (contact?['phone'] ?? '').toString();
    return Scaffold(
      appBar: AppBar(title: Text(created == null ? tr('receipt') : '${_dmy(created)} · ${_hm(created)}')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          KCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('● ${r['from_label'] ?? ''}', style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 4),
              Text('■ ${r['to_label'] ?? ''}', style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
              Row(children: [
                const Icon(Icons.schedule, color: KA.gold, size: 20),
                const SizedBox(width: 6),
                Text('${tr('duration')} : $minutes min'),
                const Spacer(),
                const Icon(Icons.route, color: KA.gold, size: 20),
                const SizedBox(width: 6),
                Text(kmText(((r['km'] ?? 0) as num).toDouble())),
              ]),
              if (!done) ...[
                const SizedBox(height: 8),
                Text(tr('ride_cancelled'), style: const TextStyle(color: KA.danger, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
          if (done) ...[
            const SizedBox(height: 12),
            KCard(
              child: Column(children: [
                Row(children: [
                  ProfilePic(path: contact?['photo'] as String?, name: name, size: 48),
                  const SizedBox(width: 12),
                  Expanded(child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  if (phone.isNotEmpty)
                    IconButton.filledTonal(onPressed: () => callPhone(phone), icon: const Icon(Icons.call, color: KA.gold)),
                ]),
                const SizedBox(height: 6),
                Text(tr('your_rating'), style: const TextStyle(color: KA.muted)),
                StarPicker(
                  value: stars,
                  size: 32,
                  onChanged: (v) {
                    setState(() => stars = v);
                    Backend.rateRide(r['id'] as String, v).catchError((_) {});
                  },
                ),
              ]),
            ),
            const SizedBox(height: 12),
            KCard(
              goldEdge: true,
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(iAmDriver ? tr('my_earnings') : tr('price_paid'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
                Text(mad(iAmDriver ? price - commission : price),
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: KA.goldLight)),
                Text(tr('cash_payment'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
                if (iAmDriver) ...[
                  const Divider(color: Color(0xFF2A2A2A), height: 24),
                  _line(tr('price'), mad(price)),
                  _line(tr('received_cash'), mad(price)),
                  _line('${tr('commission')} (${(Tarifs.instance.commission * 100).round()} %)', '− ${mad(commission)}'),
                ],
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _line(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [Text(a, style: const TextStyle(color: KA.muted)), const Spacer(), Text(b, style: const TextStyle(fontWeight: FontWeight.w700))]),
      );
}

/// Historique de mes courses.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Map<String, dynamic>>? rides;

  @override
  void initState() {
    super.initState();
    Backend.myRides().then((r) {
      if (mounted) setState(() => rides = r);
    }).catchError((_) {
      if (mounted) setState(() => rides = []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = rides;
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_rides'))),
      body: list == null
          ? const Center(child: CircularProgressIndicator(color: KA.gold))
          : list.isEmpty
              ? Center(child: Text(tr('no_trips'), style: const TextStyle(color: KA.muted)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: list.map((r) {
                    final d = DateTime.tryParse((r['created_at'] ?? '').toString())?.toLocal();
                    final done = r['status'] == 'completed';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReceiptScreen(ride: r))),
                        child: KCard(
                          child: Row(children: [
                            Icon(done ? Icons.check_circle : Icons.cancel, color: done ? KA.gold : KA.danger),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text((r['to_label'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                if (d != null) Text('${_dmy(d)} · ${_hm(d)}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                              ]),
                            ),
                            Text(mad((r['final_price'] ?? r['offer'] ?? 0) as int), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
                          ]),
                        ),
                      ),
                    );
                  }).toList(),
                ),
    );
  }
}
