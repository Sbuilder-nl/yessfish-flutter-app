import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street_i18n.dart';
import '../widgets/street_jig.dart';
import '../widgets/street_widgets.dart';
import 'street_map_screen.dart';
import 'street_quick_screen.dart';
import 'street_rules_screen.dart';
import 'street_lures_screen.dart';
import 'street_challenge_screen.dart';
import 'street_routes_screen.dart';
import 'street_together_screen.dart';

/// Streetfishing-overzicht (web /streetfishing): tegels naar alle onderdelen, eigen streetstatistiek en de
/// gratis jigkop-adviseur.
class StreetHomeScreen extends StatefulWidget {
  const StreetHomeScreen({super.key});
  @override
  State<StreetHomeScreen> createState() => _StreetHomeScreenState();
}

/// Alle street-onderdelen, in dezelfde volgorde en met dezelfde iconen als het web (StreetNav.tsx).
final streetLinks = <(String, String, Widget Function())>[
  ('🗺️', 'map', () => const StreetMapScreen()),
  ('⚡', 'quick', () => const StreetQuickScreen()),
  ('📜', 'rules', () => const StreetRulesScreen()),
  ('🧰', 'box', () => const StreetLuresScreen()),
  ('🏆', 'challenge', () => const StreetChallengeScreen()),
  ('🧭', 'routes', () => const StreetRoutesScreen()),
  ('🤝', 'together', () => const StreetTogetherScreen()),
];

void openStreet(BuildContext c, String key) {
  if (key == 'title') { Navigator.push(c, MaterialPageRoute(builder: (_) => const StreetHomeScreen())); return; }
  for (final l in streetLinks) {
    if (l.$2 == key) { Navigator.push(c, MaterialPageRoute(builder: (_) => l.$3())); return; }
  }
}

class _StreetHomeScreenState extends State<StreetHomeScreen> {
  Map? _me;

  @override
  void initState() { super.initState(); _laad(); }

  Future<void> _laad() async {
    try {
      final r = await Api.get('/street/me');
      if (mounted) setState(() => _me = r as Map);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final steden = (me?['cities'] as List?) ?? const [];
    String? topStad;
    for (final c in steden) { if (c is Map && c['city'] != null) { topStad = '${c['city']}'; break; } }
    final soorten = (me?['species'] as List?) ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text('🏙️ ${st(context, 'title')}')),
      body: RefreshIndicator(
        onRefresh: _laad,
        child: ListView(padding: streetListPadding(context), children: [
          Text(st(context, 'sub'), style: const TextStyle(fontSize: 14, color: Colors.black54)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.1,
            children: streetLinks.map((l) => InkWell(
              key: Key('street-tile-${l.$2}'),
              onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => l.$3())); _laad(); },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                padding: const EdgeInsets.all(8),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(l.$1, style: const TextStyle(fontSize: 24)),
                  const SizedBox(height: 2),
                  Text(st(context, l.$2), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy)),
                ]),
              ),
            )).toList(),
          ),
          const SizedBox(height: 12),
          StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StreetTitle(st(context, 'myStats')),
            Row(children: [
              Expanded(child: StreetMini(st(context, 'catches'), '${me?['catch_count'] ?? '–'}')),
              const SizedBox(width: 8),
              Expanded(child: StreetMini(st(context, 'spots'), '${me?['spots'] ?? '–'}')),
              const SizedBox(width: 8),
              Expanded(child: StreetMini(st(context, 'lures'), '${me?['lures'] ?? '–'}')),
            ]),
            if (topStad != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('📍 ${st(context, 'topCity')} $topStad', style: const TextStyle(fontSize: 14))),
            if (soorten.isNotEmpty) Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 6, runSpacing: 6, children: soorten.map((s) {
                final m = s as Map;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.navy.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(20)),
                  child: Text('${m['s']} × ${m['n']}${m['best'] != null ? ' · ${m['best']} cm' : ''}', style: const TextStyle(fontSize: 12, color: AppColors.navy)),
                );
              }).toList()),
            ),
            const SizedBox(height: 8),
            Text(st(context, 'countNote'), style: const TextStyle(fontSize: 11, color: Colors.black45)),
          ])),
          const StreetJigTool(),
        ]),
      ),
    );
  }
}
