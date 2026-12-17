import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';

/// Préférences gardées sur le téléphone.
class Prefs {
  static SharedPreferences? _p;
  static bool sound = true; // son/vibration des nouvelles demandes (chauffeur)
  static String navigator = 'google'; // 'google' ou 'waze'
  static bool autoAccept = false; // passager : accepter automatiquement l'offre à son prix
  static bool passengerMode = false; // chauffeur qui utilise l'appli en passager
  static String sosName = ''; // contact d'urgence
  static String sosPhone = '';

  static Future<void> load() async {
    try {
      _p = await SharedPreferences.getInstance();
      final lang = _p!.getString('lang');
      if (lang != null) appLang.value = lang;
      sound = _p!.getBool('sound') ?? true;
      navigator = _p!.getString('navigator') ?? 'google';
      autoAccept = _p!.getBool('autoAccept') ?? false;
      passengerMode = _p!.getBool('passengerMode') ?? false;
      sosName = _p!.getString('sosName') ?? '';
      sosPhone = _p!.getString('sosPhone') ?? '';
      appLang.addListener(() => _p?.setString('lang', appLang.value));
    } catch (_) {}
  }

  static void save() {
    _p?.setBool('sound', sound);
    _p?.setString('navigator', navigator);
    _p?.setBool('autoAccept', autoAccept);
    _p?.setBool('passengerMode', passengerMode);
    _p?.setString('sosName', sosName);
    _p?.setString('sosPhone', sosPhone);
  }
}
