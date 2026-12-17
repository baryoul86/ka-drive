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

/// Recherche « comme Google » pendant la frappe (Photon / OpenStreetMap), limitée au Maroc.
Future<List<Place>> autocompletePlaces(String q, {LatLng? near, String lang = 'fr'}) async {
  if (q.trim().length < 2) return [];
  try {
    final params = {
      'q': q.trim(),
      'limit': '8',
      'lang': ['fr', 'en', 'de', 'it'].contains(lang) ? lang : 'fr',
      'bbox': '-17.2,20.7,-0.9,36.0',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    };
    final r = await http
        .get(Uri.https('photon.komoot.io', '/api/', params), headers: {'User-Agent': userAgent})
        .timeout(const Duration(seconds: 8));
    if (r.statusCode == 200) {
      final feats = (jsonDecode(r.body)['features'] ?? []) as List;
      final out = <Place>[];
      final seen = <String>{};
      for (final f in feats) {
        final p = (f['properties'] ?? {}) as Map;
        final c = (f['geometry']['coordinates'] as List);
        final street = [p['street'], p['housenumber']].where((x) => x != null).join(' ');
        final name = (p['name'] ?? (street.isNotEmpty ? street : null) ?? p['city'] ?? '').toString();
        if (name.isEmpty) continue;
        final sub = [
          if (p['name'] != null && street.isNotEmpty) street,
          p['district'] ?? p['locality'],
          p['city'] ?? p['county'],
        ].where((x) => x != null && x.toString().isNotEmpty && x.toString() != name).join(', ');
        if (!seen.add('$name|$sub')) continue;
        out.add(Place(name, LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()), sub));
      }
      if (out.isNotEmpty) return out;
    }
  } catch (_) {}
  return searchPlaces(q, near: near);
}

/// Recherche d'adresse au Maroc (OpenStreetMap / Nominatim).
Future<List<Place>> searchPlaces(String q, {LatLng? near}) async {
  if (q.trim().length < 3) return [];
  final params = {
    'q': q,
    'format': 'jsonv2',
    'countrycodes': 'ma',
    'limit': '6',
    if (near != null) 'viewbox': '${near.longitude - 0.4},${near.latitude + 0.4},${near.longitude + 0.4},${near.latitude - 0.4}',
  };
  final r = await http.get(Uri.https('nominatim.openstreetmap.org', '/search', params), headers: {'User-Agent': userAgent});
  if (r.statusCode != 200) return [];
  final list = jsonDecode(r.body) as List;
  return list
      .map((e) => Place(
            (e['display_name'] as String).split(',').take(3).join(','),
            LatLng(double.parse(e['lat'] as String), double.parse(e['lon'] as String)),
          ))
      .toList();
}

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
