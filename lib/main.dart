import 'dart:async';

import 'package:flutter/material.dart';

import 'admin.dart';
import 'backend.dart';
import 'driver.dart';
import 'i18n.dart';
import 'register.dart';
import 'ride.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Backend.init();
  runApp(const KaDriveApp());
}

class KaDriveApp extends StatelessWidget {
  const KaDriveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, _) => MaterialApp(
        title: 'KA DRIVE',
        debugShowCheckedModeBanner: false,
        theme: KA.theme(),
        builder: (context, child) => Directionality(textDirection: appDirection, child: child!),
        home: const LanguageScreen(),
      ),
    );
  }
}

/// 1 · Choix de la langue : العربية / Français / English
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget langButton(String code) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OutlineGoldButton(
            label: langNames[code]!,
            onPressed: () {
              appLang.value = code;
              Navigator.push(context, MaterialPageRoute(builder: (_) => const RoleScreen()));
            },
          ),
        );
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -1), radius: 1.2, colors: [Color(0xFF1E1A10), KA.black]),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Spacer(),
              const Center(child: KaLogo()),
              const Spacer(),
              const Text('اختر لغتك · Choisissez votre langue · Choose your language',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: KA.muted)),
              const SizedBox(height: 16),
              langButton('ar'),
              langButton('fr'),
              langButton('en'),
              const SizedBox(height: 8),
              const Text('MAROC • المغرب • MOROCCO',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic, letterSpacing: 3, color: KA.gold)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 2 · Passager ou chauffeur
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void go(Role r) => Navigator.push(context, MaterialPageRoute(builder: (_) => LoginScreen(role: r)));
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: tr('admin'),
            icon: const Icon(Icons.admin_panel_settings_outlined, color: KA.muted),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminScreen())),
          ),
          const LangPicker(),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            const Center(child: KaLogo(size: 0.8)),
            const SizedBox(height: 14),
            Text(tr('tagline'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontStyle: FontStyle.italic, fontWeight: FontWeight.w600, color: Color(0xFFD8D2C4))),
            const Spacer(),
            GoldButton(label: tr('i_am_passenger'), icon: Icons.person_outline, onPressed: () => go(Role.passenger)),
            const SizedBox(height: 14),
            OutlineGoldButton(label: tr('i_am_driver'), icon: Icons.local_taxi_outlined, onPressed: () => go(Role.driver)),
          ]),
        ),
      ),
    );
  }
}

/// 3 · Connexion Google, puis inscription (ou accueil si déjà inscrit)
class LoginScreen extends StatefulWidget {
  final Role role;
  const LoginScreen({super.key, required this.role});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  StreamSubscription? sub;
  bool waiting = false;
  bool routed = false;

  @override
  void initState() {
    super.initState();
    if (Backend.ready) {
      sub = Backend.authChanges.listen((s) {
        if (s.session != null) _afterLogin();
      });
      if (Backend.user != null) WidgetsBinding.instance.addPostFrameCallback((_) => _afterLogin());
    }
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  Future<void> _google() async {
    if (!Backend.ready) {
      // Mode démo (aucun serveur configuré).
      Navigator.push(context, MaterialPageRoute(builder: (_) => RegisterScreen(role: widget.role)));
      return;
    }
    setState(() => waiting = true);
    try {
      await Backend.signInWithGoogle();
    } catch (e) {
      if (mounted) {
        setState(() => waiting = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('error')} : $e')));
      }
    }
  }

  Future<void> _afterLogin() async {
    if (routed || !mounted) return;
    routed = true;
    Map<String, dynamic>? profile;
    try {
      profile = await Backend.myProfile();
    } catch (_) {}
    if (!mounted) return;
    final role = widget.role == Role.driver ? 'driver' : 'passenger';
    if (profile != null && profile['role'] == role) {
      final p = Profile.instance
        ..role = widget.role
        ..name = (profile['full_name'] ?? '').toString()
        ..phone = (profile['phone'] ?? '').toString()
        ..city = (profile['city'] ?? 'Casablanca').toString();
      p.carModel = (profile['car_model'] ?? '').toString();
      p.plate = (profile['plate'] ?? '').toString();
      final Widget next = widget.role == Role.driver ? const DriverHome() : const PriceScreen();
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => next), (r) => r.isFirst);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RegisterScreen(role: widget.role)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    return Scaffold(
      appBar: AppBar(title: Text(role == Role.driver ? tr('signup_driver') : tr('signup_passenger'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 24),
            const Center(child: KaLogo(size: 0.6)),
            const SizedBox(height: 28),
            Text(tr('welcome'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(tr('login_text'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.5, color: KA.muted)),
            const SizedBox(height: 12),
            Text(tr('step_google'), textAlign: TextAlign.center, style: const TextStyle(color: KA.gold, fontWeight: FontWeight.w700)),
            const SizedBox(height: 28),
            SizedBox(
              height: 56,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1F1F1F),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: waiting ? null : _google,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('G', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF4285F4))),
                  const SizedBox(width: 12),
                  Text(tr('google'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
              ),
            ),
            if (waiting) ...[
              const SizedBox(height: 16),
              Text(tr('google_wait'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
              TextButton(onPressed: () => setState(() => waiting = false), child: Text(tr('retry'))),
            ],
            const Spacer(),
            if (!Backend.ready)
              KCard(
                child: Row(children: [
                  const Icon(Icons.info_outline, color: KA.gold, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr('demo_note'), style: const TextStyle(fontSize: 12, height: 1.5, color: KA.muted))),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
