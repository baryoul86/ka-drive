import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'tarifs.dart';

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

  // ---------- Tarifs ----------

  static Future<void> loadTariffs() async {
    if (!ready || user == null) return;
    try {
      final rows = await db.from('tariffs').select();
      final st = await db.from('app_settings').select().eq('id', 1).maybeSingle();
      Tarifs.instance.update((t) {
        for (final r in rows) {
          final z = r['zone'] as String;
          final c = t.cities[z];
          final base = (r['base'] as num).toDouble(), perKm = (r['per_km'] as num).toDouble();
          if (c != null) {
            c.base = base;
            c.perKm = perKm;
          } else {
            t.cities[z] = CityTariff((r['name'] ?? z).toString(), base, perKm);
          }
        }
        if (st != null) {
          t.discount = (st['discount'] as num).toDouble();
          t.absoluteMin = (st['abs_min'] as num).toDouble();
          t.nightSurcharge = (st['night_surcharge'] as num).toDouble();
          t.commission = (st['commission'] as num).toDouble();
        }
      });
    } catch (_) {}
  }

  /// Réservé aux administrateurs (sinon erreur).
  static Future<void> saveTariffs(String zone) async {
    final t = Tarifs.instance;
    final c = t.cities[zone]!;
    final a = await db.from('tariffs').update({'base': c.base, 'per_km': c.perKm}).eq('zone', zone).select();
    final b = await db
        .from('app_settings')
        .update({'discount': t.discount, 'abs_min': t.absoluteMin, 'night_surcharge': t.nightSurcharge, 'commission': t.commission})
        .eq('id', 1)
        .select();
    if (a.isEmpty || b.isEmpty) throw Exception('admin_only');
  }

  // ---------- Courses (passager) ----------

  static Future<String> createRide({
    required String zone,
    required String city,
    required LatLng from,
    required String fromLabel,
    required LatLng to,
    required String toLabel,
    required double km,
    required int minutes,
    required int offer,
  }) async {
    final r = await db
        .from('rides')
        .insert({
          'zone': zone,
          'city': city,
          'from_lat': from.latitude,
          'from_lng': from.longitude,
          'from_label': fromLabel,
          'to_lat': to.latitude,
          'to_lng': to.longitude,
          'to_label': toLabel,
          'km': double.parse(km.toStringAsFixed(2)),
          'minutes': minutes,
          'offer': offer,
        })
        .select('id')
        .single();
    return r['id'] as String;
  }

  static Future<Map<String, dynamic>?> ride(String id) async =>
      await db.from('rides').select().eq('id', id).maybeSingle();

  static Future<List<Map<String, dynamic>>> offersFor(String rideId) async =>
      List<Map<String, dynamic>>.from(
          await db.from('ride_offers').select().eq('ride_id', rideId).eq('status', 'pending').order('price'));

  static Future<void> acceptOffer(String offerId) async {
    await db.rpc('accept_offer', params: {'p_offer': offerId});
  }
  static Future<void> cancelRide(String rideId) async {
    await db.rpc('cancel_ride', params: {'p_ride': rideId});
  }

  static Future<Map<String, dynamic>?> rideContact(String rideId) async {
    final r = await db.rpc('ride_contact', params: {'p_ride': rideId});
    return r == null ? null : Map<String, dynamic>.from(r as Map);
  }

  static Future<LatLng?> driverPosition(String driverId) async {
    final r = await db.from('driver_locations').select('lat,lng').eq('driver_id', driverId).maybeSingle();
    if (r == null) return null;
    return LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble());
  }

  // ---------- Courses (chauffeur) ----------

  static Future<List<Map<String, dynamic>>> searchingRides() async {
    final since = DateTime.now().toUtc().subtract(const Duration(minutes: 20)).toIso8601String();
    return List<Map<String, dynamic>>.from(await db
        .from('rides')
        .select()
        .eq('status', 'searching')
        .gte('created_at', since)
        .order('created_at', ascending: false)
        .limit(50));
  }

  /// Mes offres en attente, par course.
  static Future<Map<String, int>> myPendingOffers() async {
    final rows = await db.from('ride_offers').select('ride_id,price').eq('driver_id', user!.id).eq('status', 'pending');
    return {for (final r in rows) r['ride_id'] as String: r['price'] as int};
  }

  static Future<void> makeOffer(String rideId, int price) async {
    final existing =
        await db.from('ride_offers').select('id').eq('ride_id', rideId).eq('driver_id', user!.id).maybeSingle();
    if (existing == null) {
      await db.from('ride_offers').insert({'ride_id': rideId, 'price': price});
    } else {
      await db.from('ride_offers').update({'price': price}).eq('id', existing['id'] as String);
    }
  }

  /// Course attribuée au chauffeur (acceptée ou en cours).
  static Future<Map<String, dynamic>?> myActiveDriverRide() async {
    final rows = await db
        .from('rides')
        .select()
        .eq('driver_id', user!.id)
        .inFilter('status', ['accepted', 'in_progress'])
        .order('accepted_at', ascending: false)
        .limit(1);
    return rows.isEmpty ? null : rows.first;
  }

  static Future<void> driverSetStatus(String rideId, String status) async {
    await db.rpc('driver_set_status', params: {'p_ride': rideId, 'p_status': status});
  }

  static Future<List<Map<String, dynamic>>> myCompletedRides() async => List<Map<String, dynamic>>.from(await db
      .from('rides')
      .select()
      .eq('driver_id', user!.id)
      .eq('status', 'completed')
      .order('completed_at', ascending: false)
      .limit(100));

  // ---------- Administration ----------

  static bool isAdminCached = false;

  static Future<bool> checkAdmin() async {
    if (!ready || user == null) return isAdminCached = false;
    try {
      isAdminCached = (await db.rpc('is_admin')) == true;
    } catch (_) {
      isAdminCached = false;
    }
    return isAdminCached;
  }

  static Future<List<Map<String, dynamic>>> adminUsers() async => List<Map<String, dynamic>>.from(
      await db.from('profiles').select().order('created_at', ascending: false).limit(1000));

  static Future<void> adminSetStatus(String userId, String status) async {
    await db.rpc('admin_set_status', params: {'p_user': userId, 'p_status': status});
  }

  /// Nombre de courses terminées d'un utilisateur (passager ou chauffeur).
  static Future<int> adminRideCount(String userId) async {
    final rows = await db
        .from('rides')
        .select('id')
        .eq('status', 'completed')
        .or('passenger_id.eq.$userId,driver_id.eq.$userId');
    return rows.length;
  }

  /// Lien temporaire (1 h) vers une photo privée.
  static Future<String?> photoUrl(String path) async {
    try {
      return await db.storage.from('documents').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  /// Position du passager pendant sa course (visible par le chauffeur).
  static Future<void> passengerPosition(String rideId, LatLng p) async {
    await db.rpc('passenger_position', params: {'p_ride': rideId, 'p_lat': p.latitude, 'p_lng': p.longitude});
  }
}
