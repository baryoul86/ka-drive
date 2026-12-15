import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

const userAgent = 'KA-DRIVE/0.3 (ma.kadrive.ka_drive)';

/// Centres des villes couvertes.
const cityCenters = {
  'casablanca': LatLng(33.5731, -7.5898),
  'rabat': LatLng(34.0209, -6.8416),
};

/// Ville couverte la plus proche d'un point.
String nearestCity(LatLng p) {
  const d = Distance();
  return cityCenters.entries
      .reduce((a, b) => d.as(LengthUnit.Meter, p, a.value) <= d.as(LengthUnit.Meter, p, b.value) ? a : b)
      .key;
}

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
  const Place(this.label, this.point);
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

/// Nom court d'un point (géocodage inverse).
Future<String> placeName(LatLng p) async {
  try {
    final r = await http.get(
      Uri.https('nominatim.openstreetmap.org', '/reverse',
          {'lat': '${p.latitude}', 'lon': '${p.longitude}', 'format': 'jsonv2', 'zoom': '17'}),
      headers: {'User-Agent': userAgent},
    );
    if (r.statusCode == 200) {
      final name = (jsonDecode(r.body)['display_name'] ?? '') as String;
      if (name.isNotEmpty) return name.split(',').take(2).join(',');
    }
  } catch (_) {}
  return '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
}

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
