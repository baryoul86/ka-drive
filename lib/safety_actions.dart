import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'drawer.dart';
import 'i18n.dart';
import 'prefs.dart';
import 'theme.dart';

String mapsLink(LatLng p) => 'https://maps.google.com/?q=${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';

String _waNumber(String phone) {
  var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0')) d = '212${d.substring(1)}';
  return d;
}

Future<void> _wa(String text, {String? phone}) async {
  final to = phone == null || phone.isEmpty ? '' : _waNumber(phone);
  await launchUrl(Uri.parse('https://wa.me/$to?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
}

/// Texte décrivant la course en cours (pour partager ou alerter).
String tripText({required String driver, required String car, required String plate, required String to, LatLng? where}) =>
    'KA DRIVE — ${tr('my_trip')}\n${tr('f_driver')} : $driver\n${tr('car_model')} : $car $plate\n${tr('to')} : $to'
    '${where == null ? '' : '\n${tr('my_position')} : ${mapsLink(where)}'}';

/// Partager le trajet sur WhatsApp.
Future<void> shareTrip(String text) => _wa(text);

/// Bouton SOS rouge.
class SosButton extends StatelessWidget {
  final String Function() tripInfo;
  const SosButton({super.key, required this.tripInfo});

  @override
  Widget build(BuildContext context) => FloatingActionButton.small(
        heroTag: 'sos',
        backgroundColor: const Color(0xFFD93025),
        foregroundColor: Colors.white,
        tooltip: 'SOS',
        onPressed: () => showSosSheet(context, tripInfo()),
        child: const Text('SOS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
      );
}

Future<void> showSosSheet(BuildContext context, String info) => showModalBottomSheet(
      context: context,
      backgroundColor: KA.surface,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          Text(tr('sos_title'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFFFF6B5E))),
          ListTile(
            leading: const Icon(Icons.local_police, color: Color(0xFFFF6B5E)),
            title: Text('${tr('police')} — 19'),
            onTap: () => launchUrl(Uri(scheme: 'tel', path: '19')),
          ),
          ListTile(
            leading: const Icon(Icons.contact_phone, color: KA.gold),
            title: Text(Prefs.sosPhone.isEmpty ? tr('sos_set_contact') : '${tr('sos_alert_contact')} ${Prefs.sosName}'),
            onTap: () async {
              if (Prefs.sosPhone.isEmpty) {
                Navigator.pop(ctx);
                await editSosContact(context);
                return;
              }
              await _wa('🚨 SOS\n$info', phone: Prefs.sosPhone);
            },
          ),
          ListTile(
            leading: const Icon(Icons.support_agent, color: KA.gold),
            title: Text(tr('support')),
            onTap: () => openSupport(),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );

/// Saisie du contact d'urgence.
Future<void> editSosContact(BuildContext context) async {
  final name = TextEditingController(text: Prefs.sosName);
  final phone = TextEditingController(text: Prefs.sosPhone.isEmpty ? '+212 ' : Prefs.sosPhone);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: KA.surface,
      title: Text(tr('sos_contact')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: InputDecoration(labelText: tr('full_name'))),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('phone'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: KA.gold, foregroundColor: KA.black),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr('save')),
        ),
      ],
    ),
  );
  if (ok == true) {
    Prefs.sosName = name.text.trim();
    Prefs.sosPhone = phone.text.trim();
    Prefs.save();
  }
  name.dispose();
  phone.dispose();
}
