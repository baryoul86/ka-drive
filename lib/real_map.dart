import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'i18n.dart';
import 'theme.dart';

/// Carte réelle OpenStreetMap (claire, comme un GPS classique).
class KaMap extends StatelessWidget {
  final MapController? controller;
  final LatLng center;
  final double zoom;
  final LatLng? me; // point bleu : ma position
  final LatLng? client; // position du client (vue chauffeur)
  final LatLng? pickup; // point de prise en charge
  final LatLng? destination;
  final LatLng? car; // taxi
  final List<LatLng> route;
  final List<LatLng> cars; // voitures en ligne à proximité
  final void Function(LatLng)? onTap;
  final void Function(LatLng center, bool gesture)? onMoved;

  const KaMap({
    super.key,
    this.controller,
    required this.center,
    this.zoom = 15,
    this.me,
    this.client,
    this.pickup,
    this.destination,
    this.car,
    this.route = const [],
    this.cars = const [],
    this.onTap,
    this.onMoved,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: center,
        initialZoom: zoom,
        onTap: onTap == null ? null : (_, p) => onTap!(p),
        onPositionChanged: onMoved == null ? null : (camera, gesture) => onMoved!(camera.center, gesture),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'ma.kadrive.ka_drive',
        ),
        if (route.length > 1)
          PolylineLayer(polylines: [
            Polyline(points: route, strokeWidth: 9, color: Colors.white),
            Polyline(points: route, strokeWidth: 6, color: const Color(0xFF1A73E8)),
          ]),
        MarkerLayer(markers: [
          for (final c in cars)
            Marker(
              point: c,
              width: 34,
              height: 34,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: KA.black, width: 2),
                ),
                child: const Icon(Icons.local_taxi, color: KA.black, size: 20),
              ),
            ),
          if (pickup != null)
            Marker(
              point: pickup!,
              width: 22,
              height: 22,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: KA.black, width: 5),
                ),
              ),
            ),
          if (destination != null)
            Marker(
              point: destination!,
              width: 46,
              height: 46,
              alignment: Alignment.topCenter,
              child: const Icon(Icons.location_on, color: KA.black, size: 46),
            ),
          if (client != null)
            Marker(
              point: client!,
              width: 44,
              height: 44,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1A73E8),
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
                ),
                child: const Icon(Icons.person, color: Colors.white, size: 24),
              ),
            ),
          if (me != null)
            Marker(
              point: me!,
              width: 26,
              height: 26,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1A73E8),
                  border: Border.all(color: Colors.white, width: 4),
                  boxShadow: const [BoxShadow(color: Color(0x551A73E8), blurRadius: 10, spreadRadius: 4)],
                ),
              ),
            ),
          if (car != null)
            Marker(
              point: car!,
              width: 50,
              height: 50,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: KA.black,
                  border: Border.all(color: KA.gold, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8)],
                ),
                child: const Icon(Icons.local_taxi, color: KA.goldLight, size: 28),
              ),
            ),
        ]),
        const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap')]),
      ],
    );
  }
}

/// Écran affiché quand le GPS est coupé ou refusé.
class GpsGate extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const GpsGate({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final off = error == 'service_off';
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.location_off_outlined, color: KA.gold, size: 64),
        const SizedBox(height: 16),
        Text(off ? tr('gps_off') : tr('gps_denied'),
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.4)),
        const SizedBox(height: 24),
        GoldButton(
          label: off ? tr('enable_gps') : tr('allow_gps'),
          icon: Icons.my_location,
          onPressed: () async {
            if (off) {
              await openGpsSettings();
            } else if (error == 'denied_forever') {
              await openAppSettings();
            }
            onRetry();
          },
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: onRetry, child: Text(tr('retry'))),
      ]),
    );
  }
}
