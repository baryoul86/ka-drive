import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import 'admin_users.dart';
import 'backend.dart';
import 'driver.dart';
import 'i18n.dart';
import 'prefs.dart';
import 'register.dart';
import 'ride.dart';
import 'splash.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Backend.init();
  await Prefs.load();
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
        home: const StartScreen(),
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
        actions: const [LangPicker()],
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

/// Ouvre l'accueil qui correspond au profil enregistré.
Future<Widget?> homeForSavedUser() async {
  if (!Backend.ready || Backend.user == null) return null;
  Map<String, dynamic>? profile;
  // On reste connecté : en cas de réseau faible, on réessaie au lieu de déconnecter.
  for (var i = 0; i < 3; i++) {
    try {
      profile = await Backend.myProfile();
      break;
    } catch (_) {
      if (i == 2) return const ReconnectScreen();
      await Future.delayed(const Duration(seconds: 2));
    }
  }
  if (profile == null) return null;
  if (profile['status'] == 'blocked') return const BlockedScreen();
  await Backend.checkAdmin();
  Profile.instance.fromRow(profile);
  await Backend.loadTariffs();
  return homeWidget();
}

/// Au démarrage : si la personne est déjà connectée, elle va directement à son accueil.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});
  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    // L'animation de la mascotte dure au moins 2,6 secondes, pendant que le compte se charge.
    final results = await Future.wait([homeForSavedUser(), Future.delayed(const Duration(milliseconds: 2600))]);
    final home = results.first as Widget?;
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => home ?? const LanguageScreen(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const MascotSplash();
}

/// 3 · Compte : téléphone + mot de passe (créer ou se connecter)
class LoginScreen extends StatefulWidget {
  final Role role;
  const LoginScreen({super.key, required this.role});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool createMode = true;
  bool busy = false;
  bool hide = true;
  final phoneCtrl = TextEditingController(text: '+212 ');
  final passCtrl = TextEditingController();
  final pass2Ctrl = TextEditingController();
  StreamSubscription<AuthState>? authSub;
  bool googleWaiting = false;

  @override
  void initState() {
    super.initState();
    if (Backend.ready) {
      authSub = Backend.authChanges.listen((s) {
        if (googleWaiting && s.session != null) {
          googleWaiting = false;
          _afterLogin();
        }
      });
    }
  }

  Future<void> _google() async {
    setState(() {
      googleWaiting = true;
      busy = true;
    });
    try {
      await Backend.signInWithGoogle();
    } catch (e) {
      if (mounted) {
        setState(() {
          googleWaiting = false;
          busy = false;
        });
        _msg('${tr('error')} : $e');
      }
    }
  }

  /// Après connexion : accueil si le profil existe, sinon inscription.
  Future<void> _afterLogin() async {
    final home = await homeForSavedUser();
    if (!mounted) return;
    setState(() => busy = false);
    if (home != null) {
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => home), (r) => false);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RegisterScreen(role: widget.role)));
    }
  }

  @override
  void dispose() {
    authSub?.cancel();
    phoneCtrl.dispose();
    passCtrl.dispose();
    pass2Ctrl.dispose();
    super.dispose();
  }

  void _msg(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _submit() async {
    final phone = phoneCtrl.text.trim();
    if (Backend.phoneDigits(phone).length < 11) {
      _msg(tr('fill_all'));
      return;
    }
    if (passCtrl.text.length < 6) {
      _msg(tr('password_short'));
      return;
    }
    if (createMode && passCtrl.text != pass2Ctrl.text) {
      _msg(tr('password_mismatch'));
      return;
    }

    Profile.instance.phone = phone;
    if (!Backend.ready) {
      // Mode démo (aucun serveur configuré).
      Navigator.push(context, MaterialPageRoute(builder: (_) => RegisterScreen(role: widget.role)));
      return;
    }
    setState(() => busy = true);
    try {
      if (createMode) {
        await Backend.signUp(phone, passCtrl.text);
      } else {
        await Backend.signIn(phone, passCtrl.text);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      final t = e.toString().toLowerCase();
      if (t.contains('already') || t.contains('registered') || t.contains('exists')) {
      _msg(tr('phone_taken'));
      return;
    }
      if (t.contains('invalid login') || t.contains('credentials')) {
      _msg(tr('bad_login'));
      return;
    }
      {
      _msg('${tr('error')} : $e');
      return;
    }
    }
    if (!mounted) return;
    final home = await homeForSavedUser();
    if (!mounted) return;
    setState(() => busy = false);
    if (home != null) {
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => home), (r) => false);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RegisterScreen(role: widget.role)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    InputDecoration deco(String label, IconData icon, {Widget? suffix}) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: KA.gold),
          suffixIcon: suffix,
          filled: true,
          fillColor: KA.surface2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        );
    final eye = IconButton(
      icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: KA.muted),
      onPressed: () => setState(() => hide = !hide),
    );
    return Scaffold(
      appBar: AppBar(title: Text(role == Role.driver ? tr('signup_driver') : tr('signup_passenger'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
          const SizedBox(height: 8),
          const Center(child: KaLogo(size: 0.55)),
          const SizedBox(height: 20),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(tr('create_tab'))),
              ButtonSegment(value: false, label: Text(tr('login_tab'))),
            ],
            selected: {createMode},
            onSelectionChanged: (s) => setState(() => createMode = s.first),
          ),
          const SizedBox(height: 14),
          Text(tr('auth_intro'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted, height: 1.5)),
          const SizedBox(height: 16),
          TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: deco(tr('phone'), Icons.phone_outlined)),
          const SizedBox(height: 10),
          TextField(controller: passCtrl, obscureText: hide, decoration: deco(tr('password'), Icons.lock_outline, suffix: eye)),
          if (createMode) ...[
            const SizedBox(height: 10),
            TextField(controller: pass2Ctrl, obscureText: hide, decoration: deco(tr('password2'), Icons.lock_outline)),
          ],
          const SizedBox(height: 20),
          busy
              ? const Center(child: CircularProgressIndicator(color: KA.gold))
              : GoldButton(label: createMode ? tr('signup_btn') : tr('login_btn'), onPressed: _submit),
          if (Backend.ready && !busy) ...[
            const SizedBox(height: 18),
            Row(children: [
              const Expanded(child: Divider(color: Color(0xFF2A2A2A))),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(tr('or'), style: const TextStyle(color: KA.muted))),
              const Expanded(child: Divider(color: Color(0xFF2A2A2A))),
            ]),
            const SizedBox(height: 18),
            SizedBox(
              height: 56,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1F1F1F),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _google,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('G', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF4285F4))),
                  const SizedBox(width: 12),
                  Text(tr('google'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
              ),
            ),
          ],
          if (googleWaiting) ...[
            const SizedBox(height: 12),
            Text(tr('google_wait'), textAlign: TextAlign.center, style: const TextStyle(color: KA.muted)),
            TextButton(onPressed: () => setState(() { googleWaiting = false; busy = false; }), child: Text(tr('cancel'))),
          ],
          if (!Backend.ready) ...[
            const SizedBox(height: 20),
            Text(tr('demo_note'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: KA.muted)),
          ],
        ]),
      ),
    );
  }
}

/// Écran principal selon le rôle et le mode choisi.
Widget homeWidget() =>
    Profile.instance.isDriver && !Prefs.passengerMode ? const DriverHome() : const PriceScreen();

/// Pas de réseau au démarrage : la session reste ouverte, on propose de réessayer.
class ReconnectScreen extends StatelessWidget {
  const ReconnectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.wifi_off, color: KA.gold, size: 64),
            const SizedBox(height: 16),
            Text(tr('no_network'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.4)),
            const SizedBox(height: 24),
            GoldButton(
              label: tr('retry'),
              icon: Icons.refresh,
              onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const StartScreen()),
                (r) => false,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
