import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuration Supabase passée à la compilation :
/// flutter build apk --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

class Backend {
  static bool get ready => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static Future<void> init() async {
    if (!ready) return;
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  }

  static SupabaseClient get db => Supabase.instance.client;
  static User? get user => ready ? db.auth.currentUser : null;

  /// Identifiant interne à partir du téléphone (aucun e-mail n'est envoyé).
  static String phoneDigits(String phone) {
    var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('0')) d = '212${d.substring(1)}';
    return d;
  }

  static String _loginEmail(String phone) => '${phoneDigits(phone)}@users.ka-drive.app';

  /// Création du compte : téléphone + mot de passe.
  static Future<void> signUp(String phone, String password) async {
    final r = await db.auth.signUp(email: _loginEmail(phone), password: password, data: {'phone': phone});
    if (r.session == null) {
      // Si la confirmation par e-mail est active, on tente la connexion directe.
      await db.auth.signInWithPassword(email: _loginEmail(phone), password: password);
    }
  }

  /// Connexion : téléphone + mot de passe.
  static Future<void> signIn(String phone, String password) async {
    await db.auth.signInWithPassword(email: _loginEmail(phone), password: password);
  }

  static Stream<AuthState> get authChanges => db.auth.onAuthStateChange;

  static Future<void> signOut() async {
    if (ready) await db.auth.signOut();
  }

  /// Profil existant (ou null).
  static Future<Map<String, dynamic>?> myProfile() async {
    final u = user;
    if (u == null) return null;
    return await db.from('profiles').select().eq('id', u.id).maybeSingle();
  }

  /// Envoie les photos (bucket privé « documents ») puis enregistre le profil.
  static Future<void> saveProfile({
    required String role,
    required String name,
    required String phone,
    required String city,
    required String carModel,
    required String plate,
    required Map<String, String> photos,
  }) async {
    final u = user!;
    final paths = <String, String>{};
    for (final e in photos.entries) {
      final path = '${u.id}/${e.key}.jpg';
      await db.storage.from('documents').upload(
            path,
            File(e.value),
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      paths[e.key] = path;
    }
    await db.from('profiles').upsert({
      'id': u.id,
      'email': u.email,
      'role': role,
      'full_name': name,
      'phone': phone,
      'city': city,
      'car_model': carModel.isEmpty ? null : carModel,
      'plate': plate.isEmpty ? null : plate,
      'photos': paths,
    });
  }

  /// Position du chauffeur (en ligne / hors ligne).
  static Future<void> updateDriverLocation(double lat, double lng, bool online) async {
    final u = user;
    if (u == null) return;
    await db.from('driver_locations').upsert({
      'driver_id': u.id,
      'lat': lat,
      'lng': lng,
      'online': online,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
