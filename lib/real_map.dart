import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'i18n.dart';
import 'theme.dart';

/// Voiture proche affichée sur la carte (position + direction en degrés).
class NearCar {
  final LatLng point;
  final double heading;
  const NearCar(this.point, this.heading);
}

/// Voiture vue de dessus, dessinée (blanche ou dorée).
class TopCar extends StatelessWidget {
  final double heading; // degrés, 0 = nord
  final Color body;
  const TopCar({super.key, this.heading = 0, this.body = Colors.white});
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: heading * math.pi / 180,
        child: CustomPaint(size: const Size(22, 44), painter: _CarPainter(body)),
      );
}

class _CarPainter extends CustomPainter {
  final Color body;
  _CarPainter(this.body);
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shadow = Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(1, 2, w - 2, h - 2), const Radius.circular(8)), shadow);
    final bodyR = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), const Radius.circular(8));
    canvas.drawRRect(bodyR, Paint()..color = body);
    canvas.drawRRect(bodyR, Paint()
      ..color = const Color(0xFF555555)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1);
    final glass = Paint()..color = const Color(0xFF2B3440);
    // pare-brise (avant = haut)
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(3, h * 0.22, w - 6, h * 0.17), const Radius.circular(3)), glass);
    // lunette arrière
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(3.5, h * 0.72, w - 7, h * 0.12), const Radius.circular(3)), glass);
    // toit
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(3.5, h * 0.40, w - 7, h * 0.31), const Radius.circular(3)),
        Paint()..color = Color.lerp(body, Colors.black, 0.08)!);
    // phares
    final light = Paint()..color = const Color(0xFFFFF3B0);
    canvas.drawCircle(Offset(4.5, 2.5), 1.6, light);
    canvas.drawCircle(Offset(w - 4.5, 2.5), 1.6, light);
  }

  @override
  bool shouldRepaint(covariant _CarPainter old) => old.body != body;
}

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
  final List<NearCar> cars; // voitures en ligne à proximité
  final double carHeading; // direction du taxi suivi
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
    this.carHeading = 0,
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
        // Fond de carte clair, proche de Google Maps (CARTO Voyager), net sur les écrans haute définition.
        TileLayer(
          urlTemplate: 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          retinaMode: RetinaMode.isHighDensity(context),
          maxZoom: 20,
          userAgentPackageName: 'ma.kadrive.ka_drive',
        ),
        if (route.length > 1)
          PolylineLayer(polylines: [
            Polyline(points: route, strokeWidth: 9, color: Colors.white),
            Polyline(points: route, strokeWidth: 6, color: const Color(0xFF1A73E8)),
          ]),
        MarkerLayer(markers: [
          for (final c in cars)
            Marker(point: c.point, width: 46, height: 46, child: Center(child: TopCar(heading: c.heading))),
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
              width: 56,
              height: 56,
              child: Center(child: Transform.scale(scale: 1.25, child: TopCar(heading: carHeading, body: KA.goldLight))),
            ),
        ]),
        const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap'), TextSourceAttribution('© CARTO')]),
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
