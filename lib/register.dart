import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'driver.dart';
import 'geo.dart';
import 'i18n.dart';
import 'ride.dart';
import 'theme.dart';

enum Role { passenger, driver }

/// Profil de l'utilisateur (démo : gardé en mémoire, rien n'est envoyé à un serveur).
class Profile {
  Profile._();
  static final Profile instance = Profile._();
  Role role = Role.passenger;
  String name = '';
  String phone = '';
  String city = 'casablanca';
  String carModel = '';
  String plate = '';
  final Map<String, String> photos = {}; // clé de photo -> chemin du fichier

  String get firstName => name.trim().isEmpty ? 'KA DRIVE' : name.trim().split(' ').first;
}

/// Photos demandées selon le rôle.
List<String> requiredPhotos(Role r) => r == Role.passenger
    ? ['profile_photo']
    : ['profile_photo', 'cin_front', 'cin_back', 'license', 'registration', 'insurance', 'car_photo'];

const Map<String, IconData> photoIcons = {
  'profile_photo': Icons.face_outlined,
  'cin_front': Icons.badge_outlined,
  'cin_back': Icons.badge_outlined,
  'license': Icons.credit_card,
  'registration': Icons.description_outlined,
  'insurance': Icons.verified_user_outlined,
  'car_photo': Icons.directions_car_outlined,
};

/// Inscription passager ou chauffeur.
class RegisterScreen extends StatefulWidget {
  final Role role;
  const RegisterScreen({super.key, required this.role});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final p = Profile.instance;
  final picker = ImagePicker();
  final nameCtrl = TextEditingController();
  final phoneCtrl = TextEditingController(text: '+212 ');
  final carCtrl = TextEditingController();
  final plateCtrl = TextEditingController();
  final Map<String, String> photos = {};
  String city = 'Casablanca';
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (p.phone.isNotEmpty) phoneCtrl.text = p.phone;
  }

  bool get isDriver => widget.role == Role.driver;

  @override
  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
    carCtrl.dispose();
    plateCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick(String key) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: KA.surface,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined, color: KA.gold),
            title: Text(tr('take_photo')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: KA.gold),
            title: Text(tr('gallery')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final file = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
        preferredCameraDevice: key == 'profile_photo' ? CameraDevice.front : CameraDevice.rear,
      );
      if (file != null && mounted) setState(() => photos[key] = file.path);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _submit() async {
    final needed = requiredPhotos(widget.role);
    final missing = nameCtrl.text.trim().length < 3 ||
        phoneCtrl.text.replaceAll(RegExp(r'[^0-9]'), '').length < 9 ||
        (isDriver && (carCtrl.text.trim().isEmpty || plateCtrl.text.trim().isEmpty)) ||
        needed.any((k) => !photos.containsKey(k));
    if (missing) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('fill_all'))));
      return;
    }
    p
      ..role = widget.role
      ..name = nameCtrl.text.trim()
      ..phone = phoneCtrl.text.trim()
      ..city = city
      ..carModel = carCtrl.text.trim()
      ..plate = plateCtrl.text.trim();
    p.photos
      ..clear()
      ..addAll(photos);
    if (Backend.ready && Backend.user != null) {
      setState(() => saving = true);
      try {
        await Backend.saveProfile(
          role: isDriver ? 'driver' : 'passenger',
          name: p.name,
          phone: p.phone,
          city: city,
          carModel: p.carModel,
          plate: p.plate,
          photos: photos,
        );
      } catch (e) {
        if (mounted) {
          setState(() => saving = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
        }
        return;
      }
    }
    if (!mounted) return;
    final next = isDriver ? const PendingScreen() : const PriceScreen();
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => next), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final needed = requiredPhotos(widget.role);
    return Scaffold(
      appBar: AppBar(title: Text(isDriver ? tr('signup_driver') : tr('signup_passenger')), actions: const [LangPicker()]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(tr('step_info'), style: const TextStyle(color: KA.gold, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _field(nameCtrl, tr('full_name'), Icons.person_outline),
          _field(phoneCtrl, tr('phone'), Icons.phone_outlined, keyboard: TextInputType.phone),
          DropdownButtonFormField<String>(
            value: city,
            dropdownColor: KA.surface,
            decoration: InputDecoration(
              labelText: tr('city'),
              prefixIcon: const Icon(Icons.location_city_outlined, color: KA.gold),
              filled: true,
              fillColor: KA.surface2,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
            items: moroccoCities.keys.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) => setState(() => city = v ?? city),
          ),
          const SizedBox(height: 10),
          if (isDriver) ...[
            _field(carCtrl, tr('car_model'), Icons.directions_car_outlined),
            _field(plateCtrl, tr('plate'), Icons.pin_outlined),
          ],
          const SizedBox(height: 8),
          Text(tr('photos_title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(tr('photos_hint'), style: const TextStyle(fontSize: 12, color: KA.muted)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.05,
            children: needed.map(_photoTile).toList(),
          ),
          const SizedBox(height: 20),
          saving
              ? Column(children: [
                  const CircularProgressIndicator(color: KA.gold),
                  const SizedBox(height: 8),
                  Text(tr('uploading'), style: const TextStyle(color: KA.muted)),
                ])
              : GoldButton(label: tr('create_account'), onPressed: _submit),
          const SizedBox(height: 12),
          Text(tr('demo_note'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: KA.muted)),
        ]),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, IconData icon, {TextInputType? keyboard}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, color: KA.gold),
            filled: true,
            fillColor: KA.surface2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
      );

  Widget _photoTile(String key) {
    final path = photos[key];
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _pick(key),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: KA.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: path != null ? KA.gold : KA.goldBorder, width: path != null ? 1.5 : 1),
        ),
        child: Stack(fit: StackFit.expand, children: [
          if (path != null) Image.file(File(path), fit: BoxFit.cover),
          if (path != null) Container(color: const Color(0x66000000)),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(path != null ? Icons.check_circle : photoIcons[key], color: KA.gold, size: 30),
              const SizedBox(height: 8),
              Text(tr(key), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              if (path == null) ...[
                const SizedBox(height: 4),
                Text('+ ${tr('add')}', style: const TextStyle(fontSize: 12, color: KA.gold)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Chauffeur : compte en vérification (démo).
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final photo = Profile.instance.photos['profile_photo'];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            const Spacer(),
            CircleAvatar(
              radius: 56,
              backgroundColor: KA.goldBorder,
              backgroundImage: photo != null ? FileImage(File(photo)) : null,
              child: photo == null ? const Icon(Icons.person, size: 56, color: KA.gold) : null,
            ),
            const SizedBox(height: 20),
            Text(Profile.instance.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            const Icon(Icons.hourglass_top, color: KA.gold, size: 36),
            const SizedBox(height: 12),
            Text(tr('pending_title'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(tr('pending_text'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted, height: 1.5)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: GoldButton(
                label: tr('continue'),
                onPressed: () =>
                    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const DriverHome()), (r) => false),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
