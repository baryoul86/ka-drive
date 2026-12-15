import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'i18n.dart';
import 'theme.dart';

/// Carte réelle OpenStreetMap, style sombre.
class KaMap extends StatelessWidget {
  final MapController? controller;
  final LatLng center;
  final double zoom;
  final LatLng? me;
  final LatLng? destination;
  final LatLng? car;
  final List<LatLng> route;
  final void Function(LatLng)? onTap;

  const KaMap({
    super.key,
    this.controller,
    required this.center,
    this.zoom = 15,
    this.me,
    this.destination,
    this.car,
    this.route = const [],
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: center,
        initialZoom: zoom,
        onTap: onTap == null ? null : (_, p) => onTap!(p),
      ),
      children: [
        ColorFiltered(
          // Assombrit la carte pour l'identité noir et doré.
          colorFilter: const ColorFilter.matrix([
            -0.55, 0, 0, 0, 200, //
            0, -0.55, 0, 0, 195, //
            0, 0, -0.55, 0, 185, //
            0, 0, 0, 1, 0,
          ]),
          child: TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ma.kadrive.ka_drive',
          ),
        ),
        if (route.length > 1)
          PolylineLayer(polylines: [Polyline(points: route, strokeWidth: 5, color: KA.gold)]),
        MarkerLayer(markers: [
          if (me != null)
            Marker(
              point: me!,
              width: 28,
              height: 28,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: KA.black,
                  border: Border.all(color: KA.gold, width: 4),
                ),
              ),
            ),
          if (destination != null)
            Marker(
              point: destination!,
              width: 44,
              height: 44,
              alignment: Alignment.topCenter,
              child: const Icon(Icons.location_on, color: KA.gold, size: 44),
            ),
          if (car != null)
            Marker(
              point: car!,
              width: 40,
              height: 40,
              child: Container(
                decoration: const BoxDecoration(shape: BoxShape.circle, color: KA.goldLight),
                child: const Icon(Icons.local_taxi, color: KA.black, size: 24),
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
