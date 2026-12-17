import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'real_map.dart';
import 'register.dart';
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

  /// Connexion Google : ouvre la page Google, l'app reçoit la session au retour.
  static Future<void> signInWithGoogle() async {
    await db.auth.signInWithOAuth(OAuthProvider.google, redirectTo: 'kadrive://login-callback');
  }

  /// Nom fourni par Google, s'il existe.
  static String get googleName {
    final m = user?.userMetadata ?? const {};
    return (m['full_name'] ?? m['name'] ?? '').toString();
  }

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
    String vehicleType = 'course',
    String carColor = '',
    int? carYear,
  }) async {
    final u = user!;
    // Garde les photos déjà envoyées (ex. passager qui devient chauffeur).
    final existing = await db.from('profiles').select('photos').eq('id', u.id).maybeSingle();
    final paths = <String, String>{
      if (existing != null && existing['photos'] is Map)
        for (final e in (existing['photos'] as Map).entries) e.key.toString(): e.value.toString(),
    };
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
      'vehicle_type': vehicleType,
      'car_color': carColor.isEmpty ? null : carColor,
      'car_year': carYear,
    });
  }

  /// Position du chauffeur (en ligne / hors ligne).
  static Future<void> updateDriverLocation(double lat, double lng, bool online, {double? heading}) async {
    final u = user;
    if (u == null) return;
    await db.from('driver_locations').upsert({
      'driver_id': u.id,
      'lat': lat,
      'lng': lng,
      'online': online,
      if (heading != null) 'heading': heading,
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
          t.confortFactor = ((st['confort_factor'] ?? 1.3) as num).toDouble();
          t.motoFactor = ((st['moto_factor'] ?? 0.6) as num).toDouble();
          t.subscriptionPrice = ((st['subscription_price'] ?? 200) as num).toDouble();
          t.subscriptionDays = ((st['subscription_days'] ?? 30) as num).toInt();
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
        .update({
          'discount': t.discount,
          'abs_min': t.absoluteMin,
          'night_surcharge': t.nightSurcharge,
          'commission': t.commission,
          'confort_factor': t.confortFactor,
          'moto_factor': t.motoFactor,
          'subscription_price': t.subscriptionPrice,
          'subscription_days': t.subscriptionDays,
        })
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
    String category = 'course',
  }) async {
    final r = await db
        .from('rides')
        .insert({
          'category': category,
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

  static double lastDriverHeading = 0;

  static Future<LatLng?> driverPosition(String driverId) async {
    final r = await db.from('driver_locations').select('lat,lng,heading').eq('driver_id', driverId).maybeSingle();
    if (r == null) return null;
    lastDriverHeading = ((r['heading'] ?? 0) as num).toDouble();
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

  // ---------- Notes, voitures proches, historique, portefeuille ----------

  static Future<void> rateRide(String rideId, int stars, {List<String> tags = const [], String? comment}) async {
    await db.rpc('rate_ride', params: {'p_ride': rideId, 'p_stars': stars, 'p_tags': tags, 'p_comment': comment});
  }

  static Future<List<NearCar>> nearbyDrivers(LatLng p, String category) async {
    try {
      final rows = await db.rpc('nearby_drivers', params: {'p_lat': p.latitude, 'p_lng': p.longitude, 'p_category': category});
      return [
        for (final r in rows as List)
          NearCar(LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()), ((r['heading'] ?? 0) as num).toDouble())
      ];
    } catch (_) {
      return [];
    }
  }

  /// Mes courses (passager ou chauffeur), les plus récentes d'abord.
  static Future<List<Map<String, dynamic>>> myRides() async => List<Map<String, dynamic>>.from(await db
      .from('rides')
      .select()
      .or('passenger_id.eq.${user!.id},driver_id.eq.${user!.id}')
      .inFilter('status', ['completed', 'cancelled'])
      .order('created_at', ascending: false)
      .limit(100));

  /// Destinations récentes du passager (sans doublons).
  static Future<List<Map<String, dynamic>>> recentDestinations() async {
    final rows = await db
        .from('rides')
        .select('to_label,to_lat,to_lng')
        .eq('passenger_id', user!.id)
        .order('created_at', ascending: false)
        .limit(30);
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      final label = (r['to_label'] ?? '').toString();
      if (label.isEmpty || !seen.add(label)) continue;
      out.add(r);
      if (out.length == 5) break;
    }
    return out;
  }

  static Future<List<Map<String, dynamic>>> myPayments([String? driverId]) async =>
      List<Map<String, dynamic>>.from(await db
          .from('driver_payments')
          .select()
          .eq('driver_id', driverId ?? user!.id)
          .order('created_at', ascending: false));

  static Future<void> adminAddPayment(String driverId, double amount) async {
    await db.from('driver_payments').insert({'driver_id': driverId, 'amount': amount, 'note': 'Paiement commission'});
  }

  static Future<List<Map<String, dynamic>>> driverCompletedRides(String driverId) async =>
      List<Map<String, dynamic>>.from(
          await db.from('rides').select('final_price,commission').eq('driver_id', driverId).eq('status', 'completed'));

  /// Mise à jour du profil (véhicule, objectif…).
  static Future<void> updateMyProfile(Map<String, dynamic> values) async {
    await db.from('profiles').update(values).eq('id', user!.id);
  }

  static Future<void> uploadPhoto(String key, String filePath) async {
    await db.storage.from('documents').upload('${user!.id}/$key.jpg', File(filePath),
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
  }

  static Future<List<Map<String, dynamic>>> adminRatings(String userId) async => List<Map<String, dynamic>>.from(await db
      .from('ratings')
      .select('stars,tags,comment,created_at')
      .eq('rated_id', userId)
      .order('created_at', ascending: false)
      .limit(10));

  // ---------- Abonnement ----------

  static Future<Map<String, dynamic>> createPaymentCode() async =>
      Map<String, dynamic>.from(await db.rpc('create_payment_code') as Map);

  static Future<Map<String, dynamic>?> myPendingCode() async {
    final rows = await db
        .from('payment_codes')
        .select()
        .eq('driver_id', user!.id)
        .eq('status', 'pending')
        .gte('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(1);
    return rows.isEmpty ? null : rows.first;
  }

  static Future<Map<String, dynamic>> adminConfirmCode(String code) async =>
      Map<String, dynamic>.from(await db.rpc('admin_confirm_code', params: {'p_code': code}) as Map);

  static Future<List<Map<String, dynamic>>> adminPendingCodes() async => List<Map<String, dynamic>>.from(await db
      .from('payment_codes')
      .select('*, driver:profiles!payment_codes_driver_id_fkey(full_name,phone)')
      .eq('status', 'pending')
      .gte('expires_at', DateTime.now().toUtc().toIso8601String())
      .order('created_at', ascending: false)
      .limit(100));

  static Future<void> adminSetSubscription(String userId, bool active, {int days = 0}) async {
    await db.rpc('admin_set_subscription', params: {'p_user': userId, 'p_active': active, 'p_days': days});
  }

  /// Recharge mon profil depuis le serveur.
  static Future<void> refreshProfile() async {
    final r = await myProfile();
    if (r != null) Profile.instance.fromRow(r);
  }

  // ---------- Chat et annulations ----------

  static Future<List<Map<String, dynamic>>> messages(String rideId) async => List<Map<String, dynamic>>.from(
      await db.from('messages').select().eq('ride_id', rideId).order('created_at').limit(300));

  static Future<void> sendMessage(String rideId, String body) async {
    await db.from('messages').insert({'ride_id': rideId, 'body': body});
  }

  static Future<void> cancelWithReason(String rideId, String reason) async {
    await db.rpc('cancel_ride_reason', params: {'p_ride': rideId, 'p_reason': reason});
  }

  static Future<void> driverCancel(String rideId, String reason) async {
    await db.rpc('driver_cancel_reason', params: {'p_ride': rideId, 'p_reason': reason});
  }
}
