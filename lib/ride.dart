import 'dart:async';

import 'package:flutter/material.dart';

import 'i18n.dart';
import 'register.dart';
import 'tarifs.dart';
import 'theme.dart';

/// 3 · Proposer un prix
class PriceScreen extends StatefulWidget {
  const PriceScreen({super.key});
  @override
  State<PriceScreen> createState() => _PriceScreenState();
}

class _PriceScreenState extends State<PriceScreen> {
  final t = Tarifs.instance;
  String city = Profile.instance.city;
  double km = 6.2;
  bool night = Tarifs.isNight(DateTime.now());
  int? offer;
  final fromCtrl = TextEditingController(text: 'Maârif, Bd Zerktouni');
  final toCtrl = TextEditingController(text: 'Morocco Mall, Ain Diab');

  DateTime get _at => DateTime(2026, 1, 1, night ? 22 : 12);
  int get minP => t.minPrice(city, km, at: _at);
  int get taxiP => t.taxiPrice(city, km, at: _at);
  int get current => (offer == null || offer! < minP) ? minP : offer!;

  @override
  void initState() {
    super.initState();
    t.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    t.removeListener(_refresh);
    fromCtrl.dispose();
    toCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final atMin = current <= minP;
    return Scaffold(
      appBar: AppBar(title: const Text('KA DRIVE'), actions: const [LangPicker()]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          ClipRRect(borderRadius: BorderRadius.circular(18), child: const DemoMap(height: 170)),
          const SizedBox(height: 16),
          Text(tr('where'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          _field(fromCtrl, tr('from'), Icons.radio_button_checked),
          const SizedBox(height: 8),
          _field(toCtrl, tr('to'), Icons.square_rounded),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'casablanca', label: Text('Casablanca')),
              ButtonSegment(value: 'rabat', label: Text('Rabat')),
            ],
            selected: {city},
            onSelectionChanged: (s) => setState(() {
              city = s.first;
              offer = null;
            }),
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? KA.goldBorder : KA.surface),
              foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? KA.goldLight : KA.muted),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Text('${tr('distance')} : ${km.toStringAsFixed(1).replaceAll('.', ',')} km', style: const TextStyle(color: KA.muted, fontSize: 13)),
            const Spacer(),
            Text('${tr('taxi')} : ', style: const TextStyle(color: KA.muted, fontSize: 13)),
            Text(mad(taxiP), style: const TextStyle(color: KA.muted, fontSize: 13, decoration: TextDecoration.lineThrough)),
          ]),
          Slider(
            value: km,
            min: 1,
            max: 40,
            divisions: 78,
            onChanged: (v) => setState(() {
              km = v;
              offer = null;
            }),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('night'), style: const TextStyle(fontSize: 14)),
            value: night,
            onChanged: (v) => setState(() {
              night = v;
              offer = null;
            }),
          ),
          KCard(
            goldEdge: true,
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Text(tr('your_offer'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: KA.muted)),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _round(Icons.remove, atMin ? null : () => setState(() => offer = current - 1)),
                Text(mad(current), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: KA.goldLight)),
                _round(Icons.add, () => setState(() => offer = current + 1)),
              ]),
              const SizedBox(height: 10),
              Text('${tr('min_price')} : ${mad(minP)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: KA.goldLight)),
              Text(tr('less_than_taxi'), style: const TextStyle(fontSize: 12, color: KA.muted)),
              if (atMin) ...[
                const SizedBox(height: 6),
                Text(tr('cant_lower'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KA.danger)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            const Icon(Icons.payments_outlined, color: KA.gold, size: 18),
            const SizedBox(width: 8),
            Text(tr('cash'), style: const TextStyle(color: Color(0xFFD8D2C4), fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 16),
          GoldButton(
            label: tr('find_driver'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OffersScreen(from: fromCtrl.text, to: toCtrl.text, km: km, offer: current, min: minP),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, IconData icon) => TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: KA.gold, size: 16),
          filled: true,
          fillColor: KA.surface2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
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

class DriverOffer {
  final String initials, name, rating, car, plate;
  final int trips, price, eta;
  const DriverOffer(this.initials, this.name, this.rating, this.trips, this.car, this.plate, this.price, this.eta);
}

/// 4 · Offres des chauffeurs (simulées)
class OffersScreen extends StatefulWidget {
  final String from, to;
  final double km;
  final int offer, min;
  const OffersScreen({super.key, required this.from, required this.to, required this.km, required this.offer, required this.min});
  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  final List<DriverOffer> offers = [];
  Timer? timer;

  @override
  void initState() {
    super.initState();
    final o = widget.offer;
    final all = [
      DriverOffer('AB', 'Ahmed B.', '4,9', 254, 'Dacia Logan · Blanc', '12345 | أ | 6', o, 3),
      DriverOffer('YK', 'Youssef K.', '4,8', 512, 'Hyundai Accent · Noir', '67890 | ب | 1', o + 4, 5),
      DriverOffer('KE', 'Karim E.', '4,7', 98, 'Toyota Corolla · Gris', '24680 | د | 26', o + 9, 2),
    ];
    var i = 0;
    timer = Timer.periodic(const Duration(milliseconds: 1200), (tm) {
      if (i >= all.length) {
        tm.cancel();
        return;
      }
      setState(() => offers.add(all[i++]));
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
              const SizedBox(height: 14),
              Row(children: [
                if (offers.length < 3)
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: KA.gold))
                else
                  const Icon(Icons.circle, size: 10, color: KA.gold),
                const SizedBox(width: 8),
                Text('${offers.length} ${tr('drivers_replied')}', style: const TextStyle(color: KA.muted, fontSize: 13)),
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
              child: TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel_request'))),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _card(DriverOffer d) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: KCard(
          child: Column(children: [
            Row(children: [
              InitialsAvatar(d.initials),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Text('★ ${d.rating} · ${d.trips}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                  Text(d.car, style: const TextStyle(fontSize: 12, color: KA.muted)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${d.price}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: KA.goldLight)),
                Text('MAD · ${d.eta} min', style: const TextStyle(fontSize: 11, color: KA.muted)),
              ]),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () => setState(() => offers.remove(d)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KA.muted,
                      side: const BorderSide(color: Color(0xFF333333), width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(tr('decline')),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RideScreen(driver: d))),
                    style: FilledButton.styleFrom(
                      backgroundColor: KA.gold,
                      foregroundColor: KA.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(tr('accept'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ]),
          ]),
        ),
      );
}

/// 5 · Course en cours (simulée)
class RideScreen extends StatefulWidget {
  final DriverOffer driver;
  const RideScreen({super.key, required this.driver});
  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  double progress = 0;
  bool onTrip = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      setState(() {
        progress += onTrip ? 0.01 : 0.02;
        if (!onTrip && progress >= 0.3) onTrip = true;
        if (progress > 1) progress = 1;
      });
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.driver;
    final eta = onTrip ? null : ((0.3 - progress) * 10).ceil().clamp(1, 3);
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: DemoMap(height: double.infinity, progress: progress, showCar: true)),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Container(
              height: 56,
              decoration: BoxDecoration(
                color: KA.black,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: KA.goldBorder),
              ),
              alignment: Alignment.center,
              child: Text(onTrip ? tr('on_trip') : '${tr('arrival_in')} $eta min',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: KA.goldLight)),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            decoration: const BoxDecoration(
              color: Color(0xFF111111),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(onTrip ? tr('on_trip') : tr('driver_coming'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Row(children: [
                InitialsAvatar(d.initials, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('★ ${d.rating}', style: const TextStyle(fontSize: 12, color: KA.muted)),
                  ]),
                ),
                IconButton.filled(
                  onPressed: () {},
                  style: IconButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
                  icon: const Icon(Icons.call),
                ),
              ]),
              const SizedBox(height: 14),
              KCard(
                child: Row(children: [
                  Expanded(child: Text(d.car, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(border: Border.all(color: KA.gold, width: 1.5), borderRadius: BorderRadius.circular(8)),
                    child: Text(d.plate, style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Text(tr('agreed_price'), style: const TextStyle(color: KA.muted)),
                const Spacer(),
                Text(mad(d.price), style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
              ]),
              const SizedBox(height: 16),
              GoldButton(
                label: tr('finish'),
                onPressed: progress >= 1
                    ? () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => DoneScreen(driver: d)))
                    : null,
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Fin de course
class DoneScreen extends StatefulWidget {
  final DriverOffer driver;
  const DoneScreen({super.key, required this.driver});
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
            Text(mad(widget.driver.price), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: KA.goldLight)),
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
            SizedBox(
              width: double.infinity,
              child: GoldButton(label: tr('new_trip'), onPressed: () => Navigator.pop(context)),
            ),
          ]),
        ),
      ),
    );
  }
}
