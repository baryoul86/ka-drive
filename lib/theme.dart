import 'package:flutter/material.dart';

/// Identité KA DRIVE : noir et doré.
class KA {
  static const black = Color(0xFF0B0B0B);
  static const surface = Color(0xFF141414);
  static const surface2 = Color(0xFF1A1A1A);
  static const border = Color(0xFF262626);
  static const goldBorder = Color(0xFF3A3018);
  static const gold = Color(0xFFE9C46A);
  static const goldLight = Color(0xFFF3D27A);
  static const goldDark = Color(0xFFC9982F);
  static const text = Color(0xFFF5F1E6);
  static const muted = Color(0xFFB9B2A3);
  static const danger = Color(0xFFF2A65A);

  static const goldGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [goldLight, goldDark],
  );

  static ThemeData theme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: black,
      colorScheme: const ColorScheme.dark(
        primary: gold,
        secondary: goldLight,
        surface: surface,
        onPrimary: black,
        onSurface: text,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: black,
        foregroundColor: text,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: text),
      ),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? gold : muted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? goldBorder : border),
      ),
      sliderTheme: const SliderThemeData(activeTrackColor: gold, thumbColor: gold, inactiveTrackColor: border),
    );
  }
}

/// Bouton doré principal.
class GoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  const GoldButton({super.key, required this.label, this.onPressed, this.icon});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Container(
        height: 56,
        decoration: BoxDecoration(gradient: KA.goldGradient, borderRadius: BorderRadius.circular(16)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, color: KA.black, size: 22), const SizedBox(width: 10)],
                Text(label, style: const TextStyle(color: KA.black, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton contour doré.
class OutlineGoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  const OutlineGoldButton({super.key, required this.label, this.onPressed, this.icon, this.color = KA.gold});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 10)],
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ]),
      ),
    );
  }
}

/// Carte sombre.
class KCard extends StatelessWidget {
  final Widget child;
  final bool goldEdge;
  final EdgeInsets padding;
  const KCard({super.key, required this.child, this.goldEdge = false, this.padding = const EdgeInsets.all(14)});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: KA.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: goldEdge ? KA.goldBorder : KA.border),
        ),
        child: child,
      );
}

/// Logo texte KA DRIVE.
class KaLogo extends StatelessWidget {
  final double size;
  const KaLogo({super.key, this.size = 1});

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.location_on, color: KA.gold, size: 64 * size),
      ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFBE7A1), KA.gold, Color(0xFFB8892B)],
        ).createShader(r),
        child: Text('KA',
            style: TextStyle(fontSize: 72 * size, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: Colors.white, height: 1)),
      ),
      Text('DRIVE',
          style: TextStyle(fontSize: 42 * size, fontWeight: FontWeight.w800, fontStyle: FontStyle.italic, color: KA.text, height: 1.05)),
      SizedBox(height: 10 * size),
      Text('RIDE • TRAVEL • ENJOY',
          style: TextStyle(fontSize: 12 * size, fontWeight: FontWeight.w700, letterSpacing: 3, color: KA.gold)),
    ]);
  }
}

/// Avatar à initiales.
class InitialsAvatar extends StatelessWidget {
  final String initials;
  final double size;
  const InitialsAvatar(this.initials, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF2A2410),
          border: Border.all(color: KA.goldDark, width: 1.5),
        ),
        child: Text(initials, style: TextStyle(color: KA.goldLight, fontWeight: FontWeight.w800, fontSize: size * 0.32)),
      );
}

/// Fausse carte (démo, sans GPS réel).
class DemoMap extends StatelessWidget {
  final double height;
  final double progress; // 0..1 position du véhicule sur l'itinéraire
  final bool showCar;
  const DemoMap({super.key, required this.height, this.progress = 0, this.showCar = false});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _MapPainter(progress, showCar)),
      );
}

class _MapPainter extends CustomPainter {
  final double progress;
  final bool showCar;
  _MapPainter(this.progress, this.showCar);

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF16181B));
    final grid = Paint()
      ..color = const Color(0xFF22252A)
      ..strokeWidth = 2;
    for (double x = 0; x < s.width; x += 64) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), grid);
    }
    for (double y = 0; y < s.height; y += 64) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), grid);
    }
    final start = Offset(s.width * 0.22, s.height * 0.78);
    final end = Offset(s.width * 0.78, s.height * 0.26);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(s.width * 0.35, s.height * 0.6, s.width * 0.5, s.height * 0.62, s.width * 0.52, s.height * 0.5)
      ..cubicTo(s.width * 0.55, s.height * 0.38, s.width * 0.68, s.height * 0.34, end.dx, end.dy);
    canvas.drawPath(
        path,
        Paint()
          ..color = KA.gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(start, 10, Paint()..color = KA.black);
    canvas.drawCircle(
        start,
        10,
        Paint()
          ..color = KA.gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    canvas.drawCircle(end, 12, Paint()..color = KA.gold);
    canvas.drawCircle(end, 5, Paint()..color = KA.black);
    if (showCar) {
      final metric = path.computeMetrics().first;
      final t = metric.getTangentForOffset(metric.length * progress.clamp(0.0, 1.0));
      if (t != null) {
        canvas.drawCircle(t.position, 16, Paint()..color = KA.goldLight);
        canvas.drawCircle(t.position, 6, Paint()..color = KA.black);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.progress != progress || old.showCar != showCar;
}
