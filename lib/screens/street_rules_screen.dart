import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/street_widgets.dart';
import 'street_map_screen.dart';

/// "Mag ik hier vissen?" (web /streetfishing/regels): stad zoeken, regels met bron en datum, stadswater
/// filteren en — alleen met toestemming — een check op de plek waar je staat (locatie wordt niet bewaard).
class StreetRulesScreen extends StatefulWidget {
  const StreetRulesScreen({super.key});
  @override
  State<StreetRulesScreen> createState() => _StreetRulesScreenState();
}

class _StreetRulesScreenState extends State<StreetRulesScreen> {
  final _q = TextEditingController();
  Timer? _deb;
  List<Map<String, dynamic>> _cities = [];
  String _stad = '';
  List _rules = [];
  List _waters = [];
  String _type = '';
  Map<String, dynamic>? _meta;
  Map? _hier;
  bool _locBusy = false;
  String? _locFout;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try { final m = await Street.meta(stLang(context)); if (mounted) setState(() => _meta = m); } catch (_) {}
      _zoek();
    });
  }

  @override
  void dispose() { _deb?.cancel(); _q.dispose(); super.dispose(); }

  Future<void> _zoek() async {
    try { final c = await Street.cities(q: _q.text.trim()); if (mounted) setState(() => _cities = c); } catch (_) {}
  }

  Future<void> _kies(String stad) async {
    setState(() { _stad = stad; _rules = []; _waters = []; });
    final lang = stLang(context);
    try {
      final r = await Api.get('/street/cities/${Uri.encodeComponent(stad)}/rules?lang=$lang') as Map;
      if (mounted && _stad == stad) setState(() => _rules = (r['rules'] as List?) ?? []);
    } catch (_) {}
    _laadWaters();
  }

  Future<void> _laadWaters() async {
    if (_stad.isEmpty) return;
    final stad = _stad;
    try {
      final r = await Api.get('/street/waters?city=${Uri.encodeQueryComponent(stad)}${_type.isNotEmpty ? '&type=$_type' : ''}&lang=${stLang(context)}') as Map;
      if (mounted && _stad == stad) setState(() => _waters = (r['waters'] as List?) ?? []);
    } catch (_) {}
  }

  Future<void> _checkHier() async {
    setState(() { _locBusy = true; _locFout = null; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception();
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw Exception();
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final r = await Api.get('/street/permit?lat=${p.latitude}&lng=${p.longitude}&lang=${stLang(context)}');
      if (mounted) setState(() => _hier = r as Map);
    } catch (e) {
      if (mounted) setState(() => _locFout = e is ApiException ? Street.fout(context, e) : st(context, 'locDenied'));
    } finally {
      if (mounted) setState(() => _locBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statussen = Street.labels(_meta, 'permit_statuses');
    final typen = Street.labels(_meta, 'water_types');
    final stadRegels = _rules.where((r) => r['national'] != true).toList();
    final landelijk = _rules.where((r) => r['national'] == true).toList();
    return Scaffold(
      appBar: AppBar(title: Text('📜 ${st(context, 'rules')}')),
      body: ListView(padding: streetListPadding(context), children: [
        StreetCard(child: Column(children: [
          ElevatedButton.icon(
            key: const Key('btn-here'),
            style: streetBtn(AppColors.teal),
            onPressed: _locBusy ? null : _checkHier,
            icon: _locBusy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.my_location),
            label: Text(st(context, 'hereCheck')),
          ),
          const SizedBox(height: 4),
          Text(st(context, 'locNeeded'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black45)),
          if (_locFout != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_locFout!, style: const TextStyle(color: Color(0xFFB45309), fontSize: 13))),
          if (_hier != null) Padding(padding: const EdgeInsets.only(top: 12), child: PermitBox(p: _hier!)),
        ])),
        StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            key: const Key('city-search'),
            controller: _q,
            decoration: streetInput(st(context, 'searchCity')).copyWith(prefixIcon: const Icon(Icons.search)),
            onChanged: (_) { _deb?.cancel(); _deb = Timer(const Duration(milliseconds: 250), _zoek); },
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: _cities.take(24).map((c) {
            final naam = '${c['city']}';
            final actief = naam == _stad;
            return ChoiceChip(
              label: Text('${c['has_rules'] == true ? '📜 ' : ''}$naam${(c['total'] ?? 0) > 0 ? '  ${c['total']}' : ''}'),
              selected: actief,
              selectedColor: AppColors.navy,
              labelStyle: TextStyle(color: actief ? Colors.white : const Color(0xFF334155)),
              showCheckmark: false,
              onSelected: (_) => _kies(naam),
            );
          }).toList()),
        ])),
        if (_stad.isNotEmpty) StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StreetTitle('${st(context, 'cityRules')} $_stad'),
          if (stadRegels.isEmpty)
            Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              StatusBadge(status: 'onbekend', label: statussen['onbekend'] ?? '—'),
              Text(st(context, 'noRules'), style: const TextStyle(fontSize: 13, color: Colors.black54)),
            ])
          else
            ...stadRegels.map((r) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                StatusBadge(status: '${r['status']}', label: statussen['${r['status']}'] ?? '${r['status']}'),
                if (r['category'] != 'alle') Text(typen['${r['category']}'] ?? '${r['category']}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ]),
              const SizedBox(height: 4),
              RuleItem(r: r as Map),
            ])),
          if (landelijk.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(st(context, 'national'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                children: landelijk.map((r) => RuleItem(r: r as Map)).toList(),
              ),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(st(context, 'waters'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
            DropdownButton<String>(
              value: _type,
              items: [
                DropdownMenuItem(value: '', child: Text(st(context, 'allTypes'))),
                ...typen.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))),
              ],
              onChanged: (v) { setState(() => _type = v ?? ''); _laadWaters(); },
            ),
          ]),
          ..._waters.map((w) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Text.rich(TextSpan(children: [
                TextSpan(text: '${w['name']}', style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                TextSpan(text: '  · ${w['type_label']}', style: const TextStyle(fontSize: 12, color: Colors.black45)),
              ]))),
              Flexible(child: StatusBadge(status: '${w['permit_status']}', label: '${w['permit_label']}')),
              IconButton(
                tooltip: st(context, 'openMap'),
                icon: const Icon(Icons.map_outlined, color: AppColors.teal),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StreetMapScreen(
                    startLat: (w['lat'] as num).toDouble(), startLng: (w['lng'] as num).toDouble(), startZoom: 16))),
              ),
            ]),
          )),
        ])),
      ]),
    );
  }
}
