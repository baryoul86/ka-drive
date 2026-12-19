import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

const userAgent = 'KA-DRIVE/0.3 (ma.kadrive.ka_drive)';

/// Principales villes du Maroc (pour l'inscription et l'affichage).
const moroccoCities = <String, LatLng>{
  'Casablanca': LatLng(33.5731, -7.5898),
  'Rabat': LatLng(34.0209, -6.8416),
  'Salé': LatLng(34.0331, -6.7985),
  'Témara': LatLng(33.9287, -6.9063),
  'Mohammedia': LatLng(33.6861, -7.3829),
  'Kénitra': LatLng(34.2610, -6.5802),
  'Marrakech': LatLng(31.6295, -7.9811),
  'Fès': LatLng(34.0181, -5.0078),
  'Meknès': LatLng(33.8935, -5.5473),
  'Tanger': LatLng(35.7595, -5.8340),
  'Tétouan': LatLng(35.5889, -5.3626),
  'Agadir': LatLng(30.4278, -9.5981),
  'Oujda': LatLng(34.6814, -1.9086),
  'Nador': LatLng(35.1681, -2.9335),
  'El Jadida': LatLng(33.2316, -8.5007),
  'Safi': LatLng(32.2994, -9.2372),
  'Essaouira': LatLng(31.5085, -9.7595),
  'Béni Mellal': LatLng(32.3373, -6.3498),
  'Khouribga': LatLng(32.8811, -6.9063),
  'Settat': LatLng(33.0010, -7.6166),
  'Ouarzazate': LatLng(30.9189, -6.8934),
  'Errachidia': LatLng(31.9314, -4.4243),
  'Al Hoceïma': LatLng(35.2517, -3.9372),
  'Laâyoune': LatLng(27.1253, -13.1625),
  'Dakhla': LatLng(23.6848, -15.9580),
  'Guelmim': LatLng(28.9870, -10.0574),
};

/// Zone tarifaire d'un point : grand Casablanca, grand Rabat, ou reste du Maroc.
String tariffZone(LatLng p) {
  const d = Distance();
  if (d.as(LengthUnit.Kilometer, p, moroccoCities['Casablanca']!) <= 30) return 'casablanca';
  if (d.as(LengthUnit.Kilometer, p, moroccoCities['Rabat']!) <= 25) return 'rabat';
  return 'maroc';
}

/// Ville la plus proche.
String nearestCityName(LatLng p) {
  const d = Distance();
  return moroccoCities.entries
      .reduce((a, b) => d.as(LengthUnit.Meter, p, a.value) <= d.as(LengthUnit.Meter, p, b.value) ? a : b)
      .key;
}

/// Grossièrement à l'intérieur du Maroc (secours si la recherche d'adresse échoue).
bool roughlyInMorocco(LatLng p) =>
    p.latitude > 20.7 && p.latitude < 36.0 && p.longitude > -17.2 && p.longitude < -0.9;

class GpsResult {
  final LatLng? position;
  final String? error; // 'service_off' | 'denied' | 'denied_forever'
  const GpsResult({this.position, this.error});
}

/// Vérifie que le GPS est activé et autorisé, puis renvoie la position actuelle.
Future<GpsResult> currentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) return const GpsResult(error: 'service_off');
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  if (perm == LocationPermission.denied) return const GpsResult(error: 'denied');
  if (perm == LocationPermission.deniedForever) return const GpsResult(error: 'denied_forever');
  final p = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
  );
  return GpsResult(position: LatLng(p.latitude, p.longitude));
}

/// Suivi continu de la position (chauffeur).
Stream<LatLng> positionStream() => Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15),
    ).map((p) => LatLng(p.latitude, p.longitude));

Future<void> openGpsSettings() => Geolocator.openLocationSettings();
Future<void> openAppSettings() => Geolocator.openAppSettings();

class Place {
  final String label;
  final LatLng point;
  final String subtitle;
  const Place(this.label, this.point, [this.subtitle = '']);
}

/// Mots que les gens tapent → mots que la carte connaît (FR / AR / darija / EN).
const _synonyms = <String, String>{
  'centre commercial': 'mall',
  'centre-commercial': 'mall',
  'cc ': 'mall ',
  'mol ': 'mall ',
  'مول': 'mall',
  'المركز التجاري': 'mall',
  'gare routiere': 'gare routière',
  'gare ': 'gare ',
  'محطة القطار': 'gare',
  'aeroport': 'aéroport',
  'airport': 'aéroport',
  'مطار': 'aéroport',
  'hopital': 'hôpital',
  'مستشفى': 'hôpital',
  'fac ': 'faculté ',
  'universite': 'université',
  'جامعة': 'université',
  'medina': 'médina',
  'المدينة القديمة': 'médina',
};

/// Centres commerciaux connus : le nom tapé → le vrai nom sur la carte.
const _knownNames = <String, String>{
  'agdal mall': 'Arribat Center',
  'mall agdal': 'Arribat Center',
  'centre agdal': 'Arribat Center',
  'arribat': 'Arribat Center',
  'rabat mall': 'Arribat Center',
  'mega mall': 'Mega Mall Rabat',
  'morocco mall': 'Morocco Mall',
  'anfa place': 'Anfa Place',
  'marina shopping': 'Marina Shopping Center',
  'tachfine': 'Tachfine Center',
  'socco alto': 'Socco Alto',
  'menara mall': 'Menara Mall',
  'carre eden': 'Carré Eden',
  'borj fez': 'Borj Fez',
  'rabat ville': 'Gare de Rabat-Ville',
  'casa port': 'Gare de Casa-Port',
  'casa voyageurs': 'Gare de Casa-Voyageurs',
};

String _norm(String s) {
  const from = 'àâäáãéèêëíìîïóòôöúùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ';
  const to = 'aaaaaeeeeiiiioooouuuucAAAEEEEIIOOUUUC';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i].toLowerCase() : ch);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Les versions de la recherche à envoyer à la carte.
List<String> _variants(String q) {
  final raw = q.trim();
  final n = _norm(raw);
  final out = <String>{raw};
  var syn = ' $n ';
  _synonyms.forEach((k, v) => syn = syn.replaceAll(k, v));
  syn = syn.trim();
  if (syn != n) out.add(syn);
  _knownNames.forEach((k, v) {
    if (n.contains(k) || (k.length > 5 && k.startsWith(n) && n.length >= 5)) out.add(v);
  });
  // « Agdal Rabat », « centre Agdal » : on garde aussi le lieu sans le mot générique
  final stripped = syn.replaceAll(RegExp(r'\b(mall|centre|center|quartier|hay|rue|avenue|av)\b'), '').trim();
  if (stripped.length >= 3 && stripped != syn) out.add(stripped);
  return out.take(4).toList();
}

/// Villes : « Rabat », « Rabat centre », « centre ville Casa » → le centre de la ville.
List<Place> _cityMatches(String q) {
  final n = _norm(q).replaceAll(RegExp(r'\b(centre|center|ville|centre-ville|downtown|وسط|المدينة)\b'), '').trim();
  if (n.length < 2) return [];
  final alias = {'casa': 'casablanca', 'fes': 'fes', 'fez': 'fes', 'tanger': 'tanger', 'tangier': 'tanger'};
  final key = alias[n] ?? n;
  final out = <Place>[];
  moroccoCities.forEach((name, p) {
    final c = _norm(name);
    if (c == key || (key.length >= 3 && c.startsWith(key))) {
      out.add(Place('$name centre', p, '$name · centre-ville'));
    }
  });
  return out;
}

Future<List<Place>> _photon(String q, LatLng? near, String lang) async {
  try {
    final params = {
      'q': q,
      'limit': '10',
      'lang': ['fr', 'en', 'de', 'it'].contains(lang) ? lang : 'fr',
      'bbox': '-17.2,20.7,-0.9,36.0',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
      if (near != null) 'location_bias_scale': '0.3',
    };
    final r = await http
        .get(Uri.https('photon.komoot.io', '/api/', params), headers: {'User-Agent': userAgent})
        .timeout(const Duration(seconds: 7));
    if (r.statusCode != 200) return [];
    final out = <Place>[];
    for (final f in (jsonDecode(r.body)['features'] ?? []) as List) {
      final p = (f['properties'] ?? {}) as Map;
      if (p['countrycode'] != null && p['countrycode'].toString().toUpperCase() != 'MA') continue;
      final c = (f['geometry']['coordinates'] as List);
      final street = [p['street'], p['housenumber']].where((x) => x != null).join(' ');
      final name = (p['name'] ?? (street.isNotEmpty ? street : null) ?? p['city'] ?? '').toString();
      if (name.isEmpty) continue;
      final sub = [
        if (p['name'] != null && street.isNotEmpty) street,
        p['district'] ?? p['locality'],
        p['city'] ?? p['county'],
      ].where((x) => x != null && x.toString().isNotEmpty && x.toString() != name).join(', ');
      out.add(Place(name, LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()), sub));
    }
    return out;
  } catch (_) {
    return [];
  }
}

Future<List<Place>> _nominatim(String q, LatLng? near) async {
  try {
    final params = {
      'q': q,
      'format': 'jsonv2',
      'countrycodes': 'ma',
      'limit': '8',
      'addressdetails': '1',
      'accept-language': 'fr',
      if (near != null) 'viewbox': '${near.longitude - 0.5},${near.latitude + 0.5},${near.longitude + 0.5},${near.latitude - 0.5}',
    };
    final r = await http
        .get(Uri.https('nominatim.openstreetmap.org', '/search', params), headers: {'User-Agent': userAgent})
        .timeout(const Duration(seconds: 7));
    if (r.statusCode != 200) return [];
    return (jsonDecode(r.body) as List).map((e) {
      final a = (e['address'] ?? {}) as Map;
      final parts = (e['display_name'] as String).split(',').map((s) => s.trim()).toList();
      final name = (e['name'] as String?)?.isNotEmpty == true ? e['name'] as String : parts.first;
      final sub = [a['suburb'] ?? a['neighbourhood'] ?? a['road'], a['city'] ?? a['town'] ?? a['village']]
          .where((x) => x != null && x.toString() != name)
          .join(', ');
      return Place(name, LatLng(double.parse(e['lat'] as String), double.parse(e['lon'] as String)), sub);
    }).toList();
  } catch (_) {
    return [];
  }
}

/// Recherche « comme Google » pendant la frappe : villes, plusieurs versions de la
/// recherche, deux sources de carte, résultats proches de l'utilisateur en premier.
Future<List<Place>> autocompletePlaces(String q, {LatLng? near, String lang = 'fr'}) async {
  if (q.trim().length < 2) return [];
  final vs = _variants(q);
  final futures = <Future<List<Place>>>[
    for (final v in vs) _photon(v, near, lang),
    if (q.trim().length >= 3) _nominatim(vs.length > 1 ? vs[1] : vs.first, near),
    if (q.trim().length >= 3 && vs.length > 1) _nominatim(vs.first, near),
  ];
  final lists = await Future.wait(futures);
  final all = <Place>[..._cityMatches(q)];
  for (final l in lists) {
    all.addAll(l);
  }
  // doublons : même nom à moins de 300 m
  const d = Distance();
  final out = <Place>[];
  for (final p in all) {
    final dup = out.any((o) =>
        _norm(o.label) == _norm(p.label) && d.as(LengthUnit.Meter, o.point, p.point) < 300);
    if (!dup) out.add(p);
  }
  final nq = _norm(q);
  double score(Place p) {
    final nl = _norm(p.label);
    var s = 0.0;
    if (nl.startsWith(nq)) s -= 30;
    else if (nl.contains(nq)) s -= 15;
    for (final w in nq.split(' ').where((w) => w.length >= 3)) {
      if (nl.contains(w) || _norm(p.subtitle).contains(w)) s -= 6;
    }
    if (near != null) s += d.as(LengthUnit.Kilometer, near, p.point).clamp(0, 400) / 8;
    return s;
  }
  final cities = out.where((p) => p.subtitle.endsWith('centre-ville')).toList();
  final rest = out.where((p) => !cities.contains(p)).toList()..sort((a, b) => score(a).compareTo(score(b)));
  return [...cities, ...rest].take(10).toList();
}

/// Recherche d'adresse au Maroc (utilisée aussi quand on appuie sur « Rechercher »).
Future<List<Place>> searchPlaces(String q, {LatLng? near}) => autocompletePlaces(q, near: near);

class PlaceInfo {
  final String label;
  final String? countryCode; // 'ma' au Maroc
  final String? city;
  const PlaceInfo(this.label, this.countryCode, this.city);
}

/// Nom court d'un point, pays et ville (géocodage inverse).
Future<PlaceInfo> placeInfo(LatLng p) async {
  try {
    final r = await http.get(
      Uri.https('nominatim.openstreetmap.org', '/reverse',
          {'lat': '${p.latitude}', 'lon': '${p.longitude}', 'format': 'jsonv2', 'zoom': '17'}),
      headers: {'User-Agent': userAgent},
    ).timeout(const Duration(seconds: 10));
    if (r.statusCode == 200) {
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final a = (j['address'] ?? {}) as Map<String, dynamic>;
      final name = (j['display_name'] ?? '') as String;
      final city = (a['city'] ?? a['town'] ?? a['village'] ?? a['municipality']) as String?;
      if (name.isNotEmpty) return PlaceInfo(name.split(',').take(2).join(','), a['country_code'] as String?, city);
    }
  } catch (_) {}
  return PlaceInfo('${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}', null, null);
}

Future<String> placeName(LatLng p) async => (await placeInfo(p)).label;

class RouteInfo {
  final double km;
  final int minutes;
  final List<LatLng> points;
  const RouteInfo(this.km, this.minutes, this.points);
}

/// Itinéraire routier réel (OSRM). En cas d'échec : distance à vol d'oiseau × 1,3.
Future<RouteInfo> route(LatLng a, LatLng b) async {
  try {
    final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}?overview=full&geometries=geojson');
    final r = await http.get(url, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 12));
    if (r.statusCode == 200) {
      final route = (jsonDecode(r.body)['routes'] as List).first;
      final coords = (route['geometry']['coordinates'] as List)
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();
      return RouteInfo((route['distance'] as num) / 1000, ((route['duration'] as num) / 60).ceil(), coords);
    }
  } catch (_) {}
  final km = const Distance().as(LengthUnit.Meter, a, b) / 1000 * 1.3;
  return RouteInfo(km, (km / 0.4).ceil(), [a, b]);
}
