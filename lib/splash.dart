import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Écran d'ouverture : la mascotte arrive de la droite, puis le nom apparaît.
class MascotSplash extends StatefulWidget {
  const MascotSplash({super.key});
  @override
  State<MascotSplash> createState() => _MascotSplashState();
}

class _MascotSplashState extends State<MascotSplash> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..forward();
  late final Animation<double> arrive = CurvedAnimation(parent: c, curve: const Interval(0.0, 0.5, curve: Curves.easeOutBack));
  late final Animation<double> glow = CurvedAnimation(parent: c, curve: const Interval(0.0, 0.6, curve: Curves.easeOut));
  late final Animation<double> title = CurvedAnimation(parent: c, curve: const Interval(0.45, 0.75, curve: Curves.easeOut));
  late final Animation<double> sub = CurvedAnimation(parent: c, curve: const Interval(0.6, 0.9, curve: Curves.easeOut));

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final size = math.min(w * 0.88, 420.0);
    return Scaffold(
      backgroundColor: const Color(0xFF08080A),
      body: AnimatedBuilder(
        animation: c,
        builder: (context, _) => Stack(children: [
          // halo bleu
          Positioned.fill(
            child: Opacity(
              opacity: glow.value,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.25),
                    radius: 0.75,
                    colors: [Color(0x661E5ADC), Color(0x0008080A)],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(children: [
              const Spacer(flex: 3),
              // la mascotte arrive de la droite avec un petit rebond
              Transform.translate(
                offset: Offset((1 - arrive.value) * w, 0),
                child: Transform.rotate(
                  angle: (1 - arrive.value) * 0.12,
                  child: Image.asset('assets/mascot.png', width: size, height: size, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 12),
              Opacity(
                opacity: title.value,
                child: Transform.translate(
                  offset: Offset(0, (1 - title.value) * 24),
                  child: const Text('KA DRIVE',
                      style: TextStyle(color: Colors.white, fontSize: 54, fontWeight: FontWeight.w900, letterSpacing: 1)),
                ),
              ),
              const SizedBox(height: 6),
              Opacity(
                opacity: sub.value,
                child: const Column(children: [
                  Text('RIDE  •  TRAVEL  •  ENJOY',
                      style: TextStyle(color: Color(0xFF40A0FF), fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 2)),
                  SizedBox(height: 10),
                  Text('Votre mobilité, notre priorité',
                      style: TextStyle(color: Color(0xFFC8CDD7), fontSize: 17, fontStyle: FontStyle.italic, fontWeight: FontWeight.w700)),
                ]),
              ),
              const Spacer(flex: 2),
              // points de chargement
              Opacity(
                opacity: sub.value,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(3, (i) {
                    final t = ((c.value * 3 - i * 0.25) % 1.0);
                    final a = 0.35 + 0.65 * (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0);
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 7),
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF40A0FF).withOpacity(a)),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 40),
              const Text('MAROC  •  المغرب  •  MOROCCO',
                  style: TextStyle(color: Color(0xFF787D87), fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
              const SizedBox(height: 20),
            ]),
          ),
        ]),
      ),
    );
  }
}
