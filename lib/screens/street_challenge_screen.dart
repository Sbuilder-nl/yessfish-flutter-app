import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/street_widgets.dart';
import 'settings_screen.dart';

/// Stadsbaars-challenge (web /streetfishing/challenge): ranglijst per stad per maand + winnaar vorige maand.
/// Geen dobbers of punten, alleen eer. Publieke ranglijst alleen 16+ (zelfde grens als Vangst van de week),
/// zonder jeugd-/testaccounts en met opt-out in de instellingen — dat filtert de API.
class StreetChallengeScreen extends StatefulWidget {
  const StreetChallengeScreen({super.key});
  @override
  State<StreetChallengeScreen> createState() => _StreetChallengeScreenState();
}

class _StreetChallengeScreenState extends State<StreetChallengeScreen> {
  List<String> _cities = [];
  String _stad = '';
  Map? _d;
  bool _laden = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final c = await Street.cities();
        if (!mounted) return;
        setState(() { _cities = c.map((x) => '${x['city']}').toList(); if (_stad.isEmpty && _cities.isNotEmpty) _stad = _cities.first; });
      } catch (_) {}
      _laad();
    });
  }

  Future<void> _laad() async {
    if (_stad.isEmpty) { setState(() => _laden = false); return; }
    setState(() => _laden = true);
    try {
      final r = await Api.get('/street/challenge?city=${Uri.encodeQueryComponent(_stad)}&lang=${stLang(context)}');
      if (mounted) setState(() => _d = r as Map);
    } catch (_) {
      if (mounted) setState(() => _d = null);
    } finally {
      if (mounted) setState(() => _laden = false);
    }
  }

  String _maand(String? ym) {
    if (ym == null) return '';
    final p = ym.split('-');
    if (p.length != 2) return ym;
    return Street.maandNaam(context, int.tryParse(p[1]) ?? 1, year: int.tryParse(p[0]));
  }

  Widget _foto(String? url) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: url != null && url.isNotEmpty
            ? CachedNetworkImage(imageUrl: url, width: 40, height: 40, fit: BoxFit.cover,
                errorWidget: (_, __, ___) => _leeg())
            : _leeg(),
      );
  Widget _leeg() => Container(width: 40, height: 40, color: const Color(0xFFF1F5F9), alignment: Alignment.center, child: const Text('🐟'));

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final lijst = (d?['leaderboard'] as List?) ?? const [];
    final vorige = d?['previous_winner'] is Map ? d!['previous_winner'] as Map : null;
    final me = d?['me'] is Map ? d!['me'] as Map : null;
    return Scaffold(
      appBar: AppBar(title: Text('🏆 ${st(context, 'challenge')}')),
      body: RefreshIndicator(
        onRefresh: _laad,
        child: ListView(padding: streetListPadding(context), children: [
          StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              key: ValueKey('chal-city-${_cities.length}'),
              initialValue: _stad.isEmpty ? null : _stad,
              isExpanded: true,
              decoration: streetInput(st(context, 'pickCity')),
              items: _cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (v) { if (v == null) return; setState(() => _stad = v); _laad(); },
            ),
            if (d?['rules'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${d!['rules']}', style: const TextStyle(fontSize: 12, color: Colors.black54))),
          ])),
          if (_laden && d == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (d != null) ...[
            if (vorige != null) StreetCard(child: Row(children: [
              const Text('🥇', style: TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${st(context, 'prevWinner')} · ${_maand(d['previous_month']?.toString())}'.toUpperCase(), style: const TextStyle(fontSize: 11, color: Colors.black45)),
                Text('@${vorige['username']} · ${Street.num1(vorige['length_cm'] as num)} cm', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
              ])),
            ])),
            StreetCard(child: Column(key: const Key('leaderboard'), crossAxisAlignment: CrossAxisAlignment.start, children: [
              StreetTitle('🏆 ${st(context, 'leaderboard')} — ${d['city']}, ${_maand(d['month']?.toString())}'),
              if (lijst.isEmpty) Text(st(context, 'noEntries'), style: const TextStyle(color: Colors.black45)),
              ...lijst.map((r) {
                final rank = r['rank'] as int;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    SizedBox(width: 30, child: Text(rank == 1 ? '🥇' : rank == 2 ? '🥈' : rank == 3 ? '🥉' : '$rank', textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black54))),
                    const SizedBox(width: 8),
                    _foto(r['photo']?.toString()),
                    const SizedBox(width: 10),
                    Expanded(child: Text('@${r['username']}', style: const TextStyle(fontWeight: FontWeight.w500))),
                    Text('${Street.num1(r['length_cm'] as num)} cm', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
                  ]),
                );
              }),
            ])),
            StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(st(context, 'youBest').toUpperCase(), style: const TextStyle(fontSize: 11, color: Colors.black45)),
              Text(me?['best_length_cm'] != null ? '${Street.num1(me!['best_length_cm'] as num)} cm' : '–', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              if (me?['opted_out'] == true)
                Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(st(context, 'optedOut'), style: const TextStyle(color: Colors.black54)),
                  TextButton(
                    onPressed: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())); _laad(); },
                    child: Text(st(context, 'settings')),
                  ),
                ]))
              else if (me?['participates'] != true)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text(st(context, 'notIn'), style: const TextStyle(color: Colors.black54))),
            ])),
          ],
        ]),
      ),
    );
  }
}
