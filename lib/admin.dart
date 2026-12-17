import 'package:flutter/material.dart';

import 'backend.dart';
import 'i18n.dart';
import 'tarifs.dart';
import 'theme.dart';

/// 7 · Admin · Tarifs (démo : réglages gardés en mémoire tant que l'app est ouverte)
class AdminScreen extends StatefulWidget {
  final bool embedded;
  const AdminScreen({super.key, this.embedded = false});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final t = Tarifs.instance;
  String city = 'casablanca';
  late final Map<String, TextEditingController> c;

  @override
  void initState() {
    super.initState();
    c = {
      'base': TextEditingController(),
      'perKm': TextEditingController(),
      'discount': TextEditingController(text: _n(t.discount)),
      'min': TextEditingController(text: _n(t.absoluteMin)),
      'night': TextEditingController(text: _n(t.nightSurcharge * 100)),
      'commission': TextEditingController(text: _n(t.commission * 100)),
      'confort': TextEditingController(text: _n(t.confortFactor)),
      'moto': TextEditingController(text: _n(t.motoFactor)),
      'subPrice': TextEditingController(text: _n(t.subscriptionPrice)),
      'subDays': TextEditingController(text: '${t.subscriptionDays}'),
    };
    _loadCity();
    Backend.loadTariffs().then((_) {
      if (!mounted) return;
      setState(() {
        _loadCity();
        c['discount']!.text = _n(t.discount);
        c['min']!.text = _n(t.absoluteMin);
        c['night']!.text = _n(t.nightSurcharge * 100);
        c['commission']!.text = _n(t.commission * 100);
        c['confort']!.text = _n(t.confortFactor);
        c['moto']!.text = _n(t.motoFactor);
        c['subPrice']!.text = _n(t.subscriptionPrice);
        c['subDays']!.text = '${t.subscriptionDays}';
      });
    });
  }

  String _n(double v) => (v == v.roundToDouble() ? v.toInt().toString() : v.toString()).replaceAll('.', ',');
  double _p(String k, double fallback) => double.tryParse(c[k]!.text.replaceAll(',', '.')) ?? fallback;

  void _loadCity() {
    c['base']!.text = _n(t.cities[city]!.base);
    c['perKm']!.text = _n(t.cities[city]!.perKm);
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    t.update((t) {
      final ct = t.cities[city]!;
      ct.base = _p('base', ct.base);
      ct.perKm = _p('perKm', ct.perKm);
      t.discount = _p('discount', t.discount);
      t.absoluteMin = _p('min', t.absoluteMin);
      t.nightSurcharge = _p('night', t.nightSurcharge * 100) / 100;
      t.commission = _p('commission', t.commission * 100) / 100;
      t.confortFactor = _p('confort', t.confortFactor);
      t.motoFactor = _p('moto', t.motoFactor);
      t.subscriptionPrice = _p('subPrice', t.subscriptionPrice);
      t.subscriptionDays = _p('subDays', t.subscriptionDays.toDouble()).round();
    });
    setState(() {});
    if (Backend.ready && Backend.user != null) {
      try {
        await Backend.saveTariffs(city);
      } catch (_) {
        await Backend.loadTariffs();
        if (!mounted) return;
        setState(_loadCity);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('admin_only'))));
        return;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final day = DateTime(2026, 1, 1, 12);
    final taxi = t.taxiPrice(city, 5, at: day);
    final minP = t.minPrice(city, 5, at: day);
    final body = SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'casablanca', label: Text('Casablanca')),
              ButtonSegment(value: 'rabat', label: Text('Rabat')),
              ButtonSegment(value: 'maroc', label: Text('Maroc')),
            ],
            selected: {city},
            onSelectionChanged: (s) => setState(() {
              city = s.first;
              _loadCity();
            }),
          ),
          const SizedBox(height: 14),
          _row('base', tr('base'), 'MAD'),
          _row('perKm', tr('per_km'), 'MAD'),
          _row('discount', tr('discount'), 'MAD'),
          _row('min', tr('abs_min'), 'MAD'),
          _row('night', tr('night_s'), '%'),
          _row('commission', tr('commission'), '%'),
          _row('confort', tr('confort_factor'), '×'),
          _row('moto', tr('moto_factor'), '×'),
          _row('subPrice', tr('sub_price'), 'MAD'),
          _row('subDays', tr('sub_days'), tr('days')),
          const SizedBox(height: 8),
          KCard(
            goldEdge: true,
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(tr('simulation'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: KA.muted)),
              ),
              const SizedBox(height: 10),
              _line(tr('taxi'), mad(taxi)),
              _line(tr('discount'), '− ${mad(t.discount)}'),
              const Divider(color: Color(0xFF2A2A2A)),
              _line(tr('min_client'), mad(minP), strong: true),
            ]),
          ),
          const SizedBox(height: 20),
          GoldButton(label: tr('save'), onPressed: _save),
        ]),
      );
    if (widget.embedded) return body;
    return Scaffold(appBar: AppBar(title: Text(tr('admin'))), body: body);
  }

  Widget _row(String key, String label, String unit) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c[key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight),
          decoration: InputDecoration(
            labelText: label,
            suffixText: unit,
            filled: true,
            fillColor: KA.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
      );

  Widget _line(String a, String b, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(a, style: TextStyle(color: strong ? KA.text : KA.muted, fontWeight: strong ? FontWeight.w800 : FontWeight.w400)),
          const Spacer(),
          Text(b, style: TextStyle(color: strong ? KA.goldLight : KA.text, fontWeight: strong ? FontWeight.w800 : FontWeight.w400)),
        ]),
      );
}
