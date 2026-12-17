import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'driver.dart';
import 'geo.dart';
import 'prefs.dart';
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
  String vehicleType = 'course';
  String carColor = '';
  int? carYear;
  double rating = 5;
  int ratingCount = 0;
  int ridesCount = 0;
  int dailyGoal = 100;
  String? photoPath; // photo de profil sur le serveur
  DateTime? subscriptionUntil;
  bool subscriptionOff = false;
  final Map<String, String> photos = {}; // clé de photo -> chemin du fichier (local)

  String get firstName => name.trim().isEmpty ? 'KA DRIVE' : name.trim().split(' ').first;
  bool get isDriver => role == Role.driver;
  bool get subscribed => !subscriptionOff && subscriptionUntil != null && subscriptionUntil!.isAfter(DateTime.now());
  int get subscriptionDaysLeft => subscriptionUntil == null ? 0 : subscriptionUntil!.difference(DateTime.now()).inDays;
  String get carText => [carModel, carColor].where((x) => x.trim().isNotEmpty).join(' · ');

  /// Remplit le profil depuis la ligne du serveur.
  void fromRow(Map<String, dynamic> r) {
    role = r['role'] == 'driver' ? Role.driver : Role.passenger;
    name = (r['full_name'] ?? '').toString();
    phone = (r['phone'] ?? '').toString();
    city = (r['city'] ?? 'Casablanca').toString();
    carModel = (r['car_model'] ?? '').toString();
    plate = (r['plate'] ?? '').toString();
    vehicleType = (r['vehicle_type'] ?? 'course').toString();
    carColor = (r['car_color'] ?? '').toString();
    carYear = r['car_year'] as int?;
    rating = ((r['rating_avg'] ?? 5) as num).toDouble();
    ratingCount = (r['rating_count'] ?? 0) as int;
    ridesCount = (r['rides_count'] ?? 0) as int;
    dailyGoal = (r['daily_goal'] ?? 100) as int;
    subscriptionUntil = DateTime.tryParse((r['subscription_until'] ?? '').toString())?.toLocal();
    subscriptionOff = r['subscription_off'] == true;
    final ph = r['photos'];
    photoPath = ph is Map ? ph['profile_photo'] as String? : null;
  }
}

/// Photos affichées selon le rôle (pour le passager, la photo est facultative).
List<String> shownPhotos(Role r) => r == Role.passenger
    ? ['profile_photo']
    : ['profile_photo', 'cin_front', 'cin_back', 'license', 'registration', 'insurance', 'car_photo'];

/// Photos obligatoires selon le rôle.
List<String> requiredPhotos(Role r) =>
    r == Role.passenger ? [] : ['profile_photo', 'cin_front', 'cin_back', 'license', 'registration', 'insurance', 'car_photo'];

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
  final colorCtrl = TextEditingController();
  final yearCtrl = TextEditingController();
  String vehicleType = 'course';
  final Map<String, String> photos = {};
  String city = 'Casablanca';
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (p.phone.isNotEmpty) phoneCtrl.text = p.phone;
    if (p.name.isNotEmpty) nameCtrl.text = p.name;
    if (nameCtrl.text.isEmpty) nameCtrl.text = Backend.googleName;
    if (moroccoCities.containsKey(p.city)) city = p.city;
    if (p.carModel.isNotEmpty) carCtrl.text = p.carModel;
    if (p.plate.isNotEmpty) plateCtrl.text = p.plate;
    if (p.carColor.isNotEmpty) colorCtrl.text = p.carColor;
    if (p.carYear != null) yearCtrl.text = '${p.carYear}';
    vehicleType = p.vehicleType;
  }

  bool get isDriver => widget.role == Role.driver;

  @override
  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
    carCtrl.dispose();
    plateCtrl.dispose();
    colorCtrl.dispose();
    yearCtrl.dispose();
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
    final needed = requiredPhotos(widget.role).where((k) => !(k == 'profile_photo' && p.photoPath != null)).toList();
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
      ..plate = plateCtrl.text.trim()
      ..vehicleType = isDriver ? vehicleType : 'course'
      ..carColor = colorCtrl.text.trim()
      ..carYear = int.tryParse(yearCtrl.text.trim());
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
          vehicleType: p.vehicleType,
          carColor: p.carColor,
          carYear: p.carYear,
        );
        final row = await Backend.myProfile();
        if (row != null) p.fromRow(row);
      } catch (e) {
        if (mounted) {
          setState(() => saving = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
        }
        return;
      }
    }
    if (isDriver) {
      Prefs.passengerMode = false;
      Prefs.save();
    }
    if (!mounted) return;
    final next = isDriver ? const PendingScreen() : const PriceScreen();
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => next), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final needed = shownPhotos(widget.role);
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
            Text(tr('vehicle_type'), style: const TextStyle(color: KA.gold, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            VehicleTypePicker(value: vehicleType, onChanged: (v) => setState(() => vehicleType = v)),
            const SizedBox(height: 10),
            _field(carCtrl, tr('car_model'), Icons.directions_car_outlined),
            Row(children: [
              Expanded(child: _field(colorCtrl, tr('car_color'), Icons.palette_outlined)),
              const SizedBox(width: 10),
              SizedBox(width: 120, child: _field(yearCtrl, tr('car_year'), Icons.event_outlined, keyboard: TextInputType.number)),
            ]),
            _field(plateCtrl, tr('plate'), Icons.pin_outlined),
          ],
          const SizedBox(height: 8),
          Text(isDriver ? tr('photos_title') : tr('photo_optional'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(isDriver ? tr('photos_hint') : tr('photo_optional_hint'), style: const TextStyle(fontSize: 12, color: KA.muted)),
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
              Icon(path != null || (key == 'profile_photo' && p.photoPath != null) ? Icons.check_circle : photoIcons[key], color: KA.gold, size: 30),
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

/// Choix Course / Confort / Moto.
class VehicleTypePicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const VehicleTypePicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const types = {'course': Icons.directions_car, 'confort': Icons.airline_seat_recline_extra, 'moto': Icons.two_wheeler};
    return Row(
      children: types.entries
          .map((e) => Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onChanged(e.key),
                    child: Container(
                      height: 72,
                      decoration: BoxDecoration(
                        color: value == e.key ? KA.goldBorder : KA.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: value == e.key ? KA.gold : KA.border, width: value == e.key ? 1.5 : 1),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(e.value, color: KA.gold),
                        const SizedBox(height: 4),
                        Text(tr('cat_${e.key}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      ]),
                    ),
                  ),
                ),
              ))
          .toList(),
    );
  }
}
