import 'package:flutter/material.dart';

import 'i18n.dart';
import 'theme.dart';

/// Niveau d'un chauffeur selon le nombre de courses terminées.
class Level {
  final int from; // courses nécessaires
  final String key; // lvl_new, lvl_bronze…
  final Color color;
  final IconData icon;
  const Level(this.from, this.key, this.color, this.icon);
  String get name => tr(key);
}

const levels = [
  Level(0, 'lvl_new', Color(0xFF9AA0A6), Icons.eco),
  Level(10, 'lvl_bronze', Color(0xFFCD7F32), Icons.military_tech),
  Level(50, 'lvl_silver', Color(0xFFC9CED6), Icons.military_tech),
  Level(150, 'lvl_gold', Color(0xFFE9C46A), Icons.workspace_premium),
  Level(400, 'lvl_platinum', Color(0xFF7FD3E8), Icons.workspace_premium),
  Level(1000, 'lvl_diamond', Color(0xFF8AB4F8), Icons.diamond),
];

Level levelFor(int rides) => levels.lastWhere((l) => rides >= l.from);
Level? nextLevel(int rides) {
  for (final l in levels) {
    if (l.from > rides) return l;
  }
  return null;
}

/// Petit badge (nom + icône), pour les cartes.
class LevelBadge extends StatelessWidget {
  final int rides;
  final double size;
  const LevelBadge({super.key, required this.rides, this.size = 13});

  @override
  Widget build(BuildContext context) {
    final l = levelFor(rides);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.6, vertical: size * 0.2),
      decoration: BoxDecoration(
        color: l.color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: l.color, width: 1.2),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(l.icon, color: l.color, size: size + 3),
        const SizedBox(width: 4),
        Text(l.name, style: TextStyle(color: l.color, fontSize: size, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Carte « Mon niveau » avec la progression vers le niveau suivant.
class LevelCard extends StatelessWidget {
  final int rides;
  const LevelCard({super.key, required this.rides});

  @override
  Widget build(BuildContext context) {
    final l = levelFor(rides);
    final n = nextLevel(rides);
    final progress = n == null ? 1.0 : (rides - l.from) / (n.from - l.from);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(colors: [l.color.withOpacity(0.28), const Color(0xFF141414)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: l.color.withOpacity(0.7)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, color: l.color.withOpacity(0.2), border: Border.all(color: l.color, width: 2)),
            child: Icon(l.icon, color: l.color, size: 38),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('my_level'), style: const TextStyle(color: KA.muted)),
              Text(l.name, style: TextStyle(color: l.color, fontSize: 28, fontWeight: FontWeight.w900)),
              Text('$rides ${tr('rides_word')}', style: const TextStyle(color: KA.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 10,
            backgroundColor: const Color(0xFF2A2A2A),
            color: n?.color ?? l.color,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          n == null ? tr('lvl_max') : tr('lvl_next').replaceAll('{n}', '${n.from - rides}').replaceAll('{level}', n.name),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: levels
              .map((x) => Opacity(
                    opacity: rides >= x.from ? 1 : 0.35,
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(x.icon, color: x.color, size: 16),
                      label: Text('${x.name} · ${x.from}', style: const TextStyle(fontSize: 11)),
                      backgroundColor: const Color(0xFF1A1A1A),
                      side: BorderSide(color: x.color.withOpacity(0.5)),
                    ),
                  ))
              .toList(),
        ),
      ]),
    );
  }
}
