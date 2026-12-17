import 'dart:io';

import 'package:flutter/material.dart';

import 'admin.dart';
import 'admin_users.dart';
import 'backend.dart';
import 'geo.dart';
import 'i18n.dart';
import 'main.dart';
import 'prefs.dart';
import 'register.dart';
import 'tarifs.dart';
import 'theme.dart';

const appVersion = '0.9.0';

/// Bouton « Paramètres » pour les barres du haut.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('settings'),
        icon: const Icon(Icons.settings_outlined, color: KA.gold),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
      );
}

/// Paramètres : profil, langue, GPS, tarifs, administration, déconnexion.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Profile.instance;
    final driver = p.role == Role.driver;
    final local = p.photos['profile_photo'];
    final hasImg = local != null && File(local).existsSync();
    final t = Tarifs.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          KCard(
            goldEdge: true,
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: KA.goldBorder,
                backgroundImage: hasImg ? FileImage(File(local)) : null,
                child: hasImg ? null : const Icon(Icons.person, color: KA.gold, size: 32),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(p.phone, style: const TextStyle(color: KA.muted)),
                  Text('${driver ? tr('f_driver') : tr('f_passenger')} · ${p.city}', style: const TextStyle(color: KA.muted)),
                  if (driver && p.carModel.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(children: [
                        const Icon(Icons.directions_car, color: KA.gold, size: 18),
                        const SizedBox(width: 6),
                        Expanded(child: Text(p.carModel, style: const TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          if (driver)
            GoldButton(
              label: Prefs.passengerMode ? tr('driver_mode') : tr('passenger_mode'),
              icon: Icons.swap_horiz,
              onPressed: () {
                Prefs.passengerMode = !Prefs.passengerMode;
                Prefs.save();
                Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => homeWidget()), (r) => false);
              },
            )
          else
            OutlineGoldButton(
              label: tr('become_driver'),
              icon: Icons.local_taxi_outlined,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen(role: Role.driver))),
            ),
          const SizedBox(height: 18),
          _section(tr('language')),
          KCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: ValueListenableBuilder<String>(
              valueListenable: appLang,
              builder: (context, lang, _) => Column(
                children: langNames.entries
                    .map((e) => ListTile(
                          title: Text(e.value),
                          trailing: lang == e.key ? const Icon(Icons.check_circle, color: KA.gold) : null,
                          onTap: () => appLang.value = e.key,
                        ))
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _section('GPS'),
          KCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.my_location, color: KA.gold),
                title: Text(tr('gps_settings')),
                subtitle: Text(tr('gps_settings_text'), style: const TextStyle(color: KA.muted, fontSize: 12)),
                onTap: openGpsSettings,
              ),
              ListTile(
                leading: const Icon(Icons.app_settings_alt_outlined, color: KA.gold),
                title: Text(tr('app_permissions')),
                onTap: openAppSettings,
              ),
            ]),
          ),
          const SizedBox(height: 18),
          _section(tr('ride_requests')),
          StatefulBuilder(
            builder: (context, setLocal) => KCard(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(children: [
                if (driver)
                  SwitchListTile(
                    secondary: const Icon(Icons.notifications_active_outlined, color: KA.gold),
                    title: Text(tr('sound_requests')),
                    subtitle: Text(tr('sound_requests_text'), style: const TextStyle(color: KA.muted, fontSize: 12)),
                    value: Prefs.sound,
                    onChanged: (v) => setLocal(() {
                      Prefs.sound = v;
                      Prefs.save();
                    }),
                  ),
                SwitchListTile(
                  secondary: const Icon(Icons.bolt, color: KA.gold),
                  title: Text(tr('auto_accept_on')),
                  value: Prefs.autoAccept,
                  onChanged: (v) => setLocal(() {
                    Prefs.autoAccept = v;
                    Prefs.save();
                  }),
                ),
                ListTile(
                  leading: const Icon(Icons.navigation_outlined, color: KA.gold),
                  title: Text(tr('navigator')),
                  trailing: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'google', label: Text('Maps')),
                      ButtonSegment(value: 'waze', label: Text('Waze')),
                    ],
                    selected: {Prefs.navigator},
                    onSelectionChanged: (v) => setLocal(() {
                      Prefs.navigator = v.first;
                      Prefs.save();
                    }),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          _section(tr('fares')),
          KCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final c in t.cities.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Text(c.name, style: const TextStyle(color: KA.muted)),
                    const Spacer(),
                    Text('${mad(c.base)} + ${mad(c.perKm)}/km', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
              const Divider(color: Color(0xFF2A2A2A)),
              Text(
                  '${tr('discount')} : − ${mad(t.discount)} · ${tr('abs_min')} : ${mad(t.absoluteMin)} · '
                  '${tr('night_s')} : +${(t.nightSurcharge * 100).round()} %',
                  style: const TextStyle(fontSize: 12, color: KA.muted, height: 1.5)),
              if (driver)
                Text('${tr('commission')} : ${(t.commission * 100).round()} %',
                    style: const TextStyle(fontSize: 12, color: KA.muted, height: 1.5)),
              Text('${tr('sub_price')} : ${mad(t.subscriptionPrice)} / ${t.subscriptionDays} ${tr('days')}',
                  style: const TextStyle(fontSize: 12, color: KA.muted, height: 1.5)),
              if (Backend.isAdminCached) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: GoldButton(
                    label: tr('edit_fares'),
                    icon: Icons.edit,
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminScreen())),
                  ),
                ),
              ],
            ]),
          ),
          if (Backend.isAdminCached) ...[
            const SizedBox(height: 18),
            _section(tr('admin_space')),
            KCard(
              goldEdge: true,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined, color: KA.gold),
                title: Text(tr('admin_space')),
                subtitle: Text(tr('admin_space_text'), style: const TextStyle(color: KA.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right, color: KA.muted),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHome())),
              ),
            ),
          ],
          const SizedBox(height: 24),
          OutlineGoldButton(
            label: tr('signout'),
            icon: Icons.logout,
            onPressed: () async {
              await Backend.signOut();
              if (context.mounted) Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
            },
          ),
          const SizedBox(height: 16),
          const Text('KA DRIVE · v$appVersion', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: KA.muted)),
        ]),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4, right: 4),
        child: Text(title.toUpperCase(),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: KA.gold)),
      );
}
