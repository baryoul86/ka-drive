import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_users.dart';
import 'backend.dart';
import 'badges.dart';
import 'i18n.dart';
import 'main.dart';
import 'prefs.dart';
import 'register.dart';
import 'ride.dart';
import 'safety_actions.dart';
import 'settings.dart';
import 'subscription.dart';
import 'theme.dart';

/// Numéro WhatsApp de l'assistance KA DRIVE.
const supportPhone = '212658104605';

Future<void> openSupport() async {
  final uri = Uri.parse('https://wa.me/$supportPhone?text=${Uri.encodeComponent('Bonjour KA DRIVE, ')}');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Menu latéral : profil, courses, véhicule, paramètres, assistance, changement de mode.
class KaDrawer extends StatelessWidget {
  const KaDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Profile.instance;
    final driverMode = p.isDriver && !Prefs.passengerMode;
    void go(Widget w) {
      Navigator.pop(context);
      Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    }

    return Drawer(
      backgroundColor: const Color(0xFF151515),
      child: SafeArea(
        child: Column(children: [
          InkWell(
            onTap: p.isDriver ? () => go(const VehicleScreen()) : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
              child: Row(children: [
                ProfilePic(path: p.photoPath, name: p.name, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.firstName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Row(children: [
                      ...List.generate(5, (i) => Icon(i < p.rating.round() ? Icons.star : Icons.star_border, color: KA.gold, size: 16)),
                      const SizedBox(width: 6),
                      Text('${ratingText(p.rating)} (${p.ratingCount})', style: const TextStyle(color: KA.muted)),
                    ]),
                    if (p.isDriver) ...[
                      const SizedBox(height: 6),
                      LevelBadge(rides: p.ridesCount),
                    ],
                  ]),
                ),
                if (p.isDriver) const Icon(Icons.chevron_right, color: KA.muted),
              ]),
            ),
          ),
          const Divider(color: Color(0xFF2A2A2A), height: 1),
          Expanded(
            child: ListView(children: [
              _item(Icons.location_city, tr('city_rides'), () => Navigator.pop(context)),
              _item(Icons.receipt_long, tr('my_rides'), () => go(const HistoryScreen())),
              if (p.isDriver) _item(Icons.directions_car, tr('my_vehicle'), () => go(const VehicleScreen())),
              if (p.isDriver) _item(Icons.card_membership, tr('my_subscription'), () => go(const SubscriptionScreen())),
              _item(Icons.shield_outlined, tr('safety'), () => go(const SafetyScreen())),
              _item(Icons.settings_outlined, tr('settings'), () => go(const SettingsScreen())),
              _item(Icons.support_agent, tr('support'), () {
                Navigator.pop(context);
                openSupport();
              }),
              if (Backend.isAdminCached) _item(Icons.admin_panel_settings_outlined, tr('admin_space'), () => go(const AdminHome())),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: p.isDriver
                ? GoldButton(
                    label: driverMode ? tr('passenger_mode') : tr('driver_mode'),
                    onPressed: () {
                      Prefs.passengerMode = driverMode;
                      Prefs.save();
                      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => homeWidget()), (r) => false);
                    },
                  )
                : GoldButton(
                    label: tr('become_driver'),
                    onPressed: () => go(const RegisterScreen(role: Role.driver)),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onTap) => ListTile(
        leading: Icon(icon, color: KA.text),
        title: Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        onTap: onTap,
      );
}

/// Sécurité : conseils et numéros d'urgence.
class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget call(String label, String num) => ListTile(
          leading: const Icon(Icons.call, color: KA.danger),
          title: Text(label),
          trailing: Text(num, style: const TextStyle(fontWeight: FontWeight.w800, color: KA.goldLight)),
          onTap: () => launchUrl(Uri(scheme: 'tel', path: num)),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('safety'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        KCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(children: [call(tr('police'), '19'), call(tr('gendarmerie'), '177'), call(tr('ambulance'), '15')]),
        ),
        const SizedBox(height: 12),
        KCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: StatefulBuilder(
            builder: (context, setLocal) => ListTile(
              leading: const Icon(Icons.contact_phone, color: KA.gold),
              title: Text(tr('sos_contact')),
              subtitle: Text(Prefs.sosPhone.isEmpty ? tr('sos_set_contact') : '${Prefs.sosName} · ${Prefs.sosPhone}',
                  style: const TextStyle(color: KA.muted)),
              trailing: const Icon(Icons.edit, color: KA.muted),
              onTap: () async {
                await editSosContact(context);
                setLocal(() {});
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        KCard(child: Text(tr('safety_tips'), style: const TextStyle(height: 1.6))),
      ]),
    );
  }
}

/// Mon véhicule : modèle, couleur, année, plaque, catégorie, photo.
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key});
  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  final p = Profile.instance;
  late final model = TextEditingController(text: p.carModel);
  late final color = TextEditingController(text: p.carColor);
  late final year = TextEditingController(text: p.carYear?.toString() ?? '');
  late final plate = TextEditingController(text: p.plate);
  late String type = p.vehicleType;
  bool busy = false;

  @override
  void dispose() {
    model.dispose();
    color.dispose();
    year.dispose();
    plate.dispose();
    super.dispose();
  }

  Future<void> _photo() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    setState(() => busy = true);
    try {
      await Backend.uploadPhoto('car_photo', f.path);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('saved'))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      await Backend.updateMyProfile({
        'car_model': model.text.trim(),
        'car_color': color.text.trim(),
        'car_year': int.tryParse(year.text.trim()),
        'plate': plate.text.trim(),
        'vehicle_type': type,
      });
      p
        ..carModel = model.text.trim()
        ..carColor = color.text.trim()
        ..carYear = int.tryParse(year.text.trim())
        ..plate = plate.text.trim()
        ..vehicleType = type;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('saved'))));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String l, IconData i) => InputDecoration(
          labelText: l,
          prefixIcon: Icon(i, color: KA.gold),
          filled: true,
          fillColor: KA.surface2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_vehicle'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          KCard(
            child: Row(children: [
              const Icon(Icons.directions_car, color: KA.gold, size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.carModel.isEmpty ? tr('my_vehicle') : p.carModel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text([p.carColor, p.carYear?.toString() ?? '', p.plate].where((x) => x.isNotEmpty).join(' · '),
                      style: const TextStyle(color: KA.muted)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Text(tr('vehicle_type'), style: const TextStyle(color: KA.gold, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          VehicleTypePicker(value: type, onChanged: (v) => setState(() => type = v)),
          const SizedBox(height: 12),
          TextField(controller: model, decoration: deco(tr('car_model'), Icons.directions_car_outlined)),
          const SizedBox(height: 10),
          TextField(controller: color, decoration: deco(tr('car_color'), Icons.palette_outlined)),
          const SizedBox(height: 10),
          TextField(controller: year, keyboardType: TextInputType.number, decoration: deco(tr('car_year'), Icons.event_outlined)),
          const SizedBox(height: 10),
          TextField(controller: plate, decoration: deco(tr('plate'), Icons.pin_outlined)),
          const SizedBox(height: 12),
          OutlineGoldButton(label: tr('car_photo'), icon: Icons.photo_camera_outlined, onPressed: busy ? null : _photo),
          const SizedBox(height: 16),
          busy ? const Center(child: CircularProgressIndicator(color: KA.gold)) : GoldButton(label: tr('save'), onPressed: _save),
        ]),
      ),
    );
  }
}
