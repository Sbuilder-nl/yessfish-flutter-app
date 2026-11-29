import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/street_widgets.dart';

/// Kunstaasdoos (web /streetfishing/aasdoos): eigen aas bijhouden, wat werkt (eigen data) en anoniem per stad.
class StreetLuresScreen extends StatefulWidget {
  const StreetLuresScreen({super.key});
  @override
  State<StreetLuresScreen> createState() => _StreetLuresScreenState();
}

class _StreetLuresScreenState extends State<StreetLuresScreen> {
  Map<String, dynamic>? _meta;
  List _lures = [];
  Map? _stats;
  Map? _comm;
  List<String> _cities = [];
  String _stad = '';
  String _kind = 'shad';
  final _brand = TextEditingController(), _name = TextEditingController(), _size = TextEditingController(),
      _weight = TextEditingController(), _color = TextEditingController();
  String _fout = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try { final m = await Street.meta(stLang(context)); if (mounted) setState(() => _meta = m); } catch (_) {}
      try { final c = await Street.cities(); if (mounted) setState(() => _cities = c.map((x) => '${x['city']}').toList()); } catch (_) {}
      _laad();
      _laadComm();
    });
  }

  @override
  void dispose() { for (final c in [_brand, _name, _size, _weight, _color]) { c.dispose(); } super.dispose(); }

  Future<void> _laad() async {
    final lang = stLang(context);
    try { final r = await Api.get('/street/lures?lang=$lang') as Map; if (mounted) setState(() => _lures = (r['lures'] as List?) ?? []); } catch (_) {}
    try { final r = await Api.get('/street/lures/stats?lang=$lang'); if (mounted) setState(() => _stats = r as Map); } catch (_) {}
  }

  Future<void> _laadComm() async {
    try {
      final r = await Api.get('/street/lures/community?${_stad.isNotEmpty ? 'city=${Uri.encodeQueryComponent(_stad)}&' : ''}lang=${stLang(context)}');
      if (mounted) setState(() => _comm = r as Map);
    } catch (_) {}
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _toevoegen() async {
    setState(() { _fout = ''; _busy = true; });
    final body = <String, dynamic>{'kind': _kind};
    if (_brand.text.trim().isNotEmpty) body['brand'] = _brand.text.trim();
    if (_name.text.trim().isNotEmpty) body['name'] = _name.text.trim();
    if (_color.text.trim().isNotEmpty) body['color'] = _color.text.trim();
    if (_num(_size) != null) body['size_cm'] = _num(_size);
    if (_num(_weight) != null) body['weight_g'] = _num(_weight);
    try {
      await Api.post('/street/lures', body);
      for (final c in [_brand, _name, _size, _weight, _color]) { c.clear(); }
      await _laad();
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _weg(int id) async {
    try { await Api.delete('/street/lures/$id'); await _laad(); } catch (e) { if (mounted) streetSnack(context, Street.fout(context, e)); }
  }

  @override
  Widget build(BuildContext context) {
    final soorten = Street.labels(_meta, 'lure_kinds');
    final actief = _lures.where((l) => l['active'] == true).toList();
    final werkt = (_stats?['lures'] as List?) ?? const [];
    final perMaand = (_stats?['by_month'] as List?) ?? const [];
    final groepen = (_comm?['groups'] as List?) ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text('🧰 ${st(context, 'box')}')),
      body: ListView(padding: streetListPadding(context), children: [
        StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          StreetTitle('＋ ${st(context, 'addLure')}'),
          DropdownButtonFormField<String>(
            key: ValueKey('kind-${soorten.length}'),
            initialValue: soorten.containsKey(_kind) || soorten.isEmpty ? _kind : soorten.keys.first,
            isExpanded: true,
            decoration: streetInput(st(context, 'kindLure')),
            items: (soorten.isEmpty ? {'shad': 'Shad'} : soorten).entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: _size, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: streetInput(st(context, 'size')))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: streetInput(st(context, 'weight')))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: _color, maxLength: 60, decoration: streetInput(st(context, 'color')).copyWith(counterText: ''))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _brand, maxLength: 80, decoration: streetInput(st(context, 'brand')).copyWith(counterText: ''))),
          ]),
          const SizedBox(height: 10),
          TextField(controller: _name, maxLength: 120, decoration: streetInput(st(context, 'name')).copyWith(counterText: '')),
          if (_fout.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fout, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 12),
          ElevatedButton(key: const Key('add-lure'), style: streetBtn(AppColors.teal), onPressed: _busy ? null : _toevoegen, child: Text(st(context, 'addLure'))),
        ])),
        StreetCard(child: Column(key: const Key('lure-list'), crossAxisAlignment: CrossAxisAlignment.start, children: [
          StreetTitle('🧰 ${st(context, 'box')} (${actief.length})'),
          if (actief.isEmpty) Text(st(context, 'empty'), style: const TextStyle(color: Colors.black45)),
          ...actief.map((l) => Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
            child: Row(children: [
              Expanded(child: Text.rich(TextSpan(children: [
                TextSpan(text: '${l['kind_label']} ', style: const TextStyle(fontWeight: FontWeight.bold)),
                TextSpan(text: '${l['label'] ?? ''}'),
              ]))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
                child: Text('🐟 ${l['catch_count'] ?? 0}', style: const TextStyle(fontSize: 12)),
              ),
              TextButton(onPressed: () => _weg(l['id'] as int), child: Text(st(context, 'remove'), style: const TextStyle(color: Colors.red, fontSize: 12))),
            ]),
          )),
        ])),
        StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StreetTitle('📈 ${st(context, 'worksBest')}'),
          if (werkt.isEmpty) Text(st(context, 'noData'), style: const TextStyle(color: Colors.black45)),
          ...werkt.map((l) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(child: Text('${l['kind_label']} ${l['label'] ?? ''}')),
              Text('${l['catches']}×${l['best_length_cm'] != null ? ' · ${Street.num1(l['best_length_cm'] as num)} cm' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          )),
          if (perMaand.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(st(context, 'perMonth').toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: 0.5, color: Colors.black45, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 16, runSpacing: 4, children: perMaand.map((m) => Text(
                '${Street.maandNaam(context, m['month'] as int, lang: false)}: ${m['kind_label']} ${m['catches']}×', style: const TextStyle(fontSize: 13))).toList()),
          ],
        ])),
        StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('👥 ${st(context, 'community')}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy))),
            Flexible(child: DropdownButton<String>(
              value: _stad,
              isExpanded: true,
              items: [
                DropdownMenuItem(value: '', child: Text(st(context, 'allCities'), overflow: TextOverflow.ellipsis)),
                ..._cities.map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (v) { setState(() => _stad = v ?? ''); _laadComm(); },
            )),
          ]),
          const SizedBox(height: 6),
          if (groepen.isEmpty) Text(st(context, 'noData'), style: const TextStyle(color: Colors.black45)),
          ...groepen.map((g) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text('${g['kind_label']}${g['size_cm'] != null ? ' ${g['size_cm']} cm' : ''}${g['color'] != null ? ' · ${g['color']}' : ''} — ${g['catches']}×'),
          )),
          const SizedBox(height: 6),
          Text(st(context, 'communityNote'), style: const TextStyle(fontSize: 11, color: Colors.black45)),
        ])),
      ]),
    );
  }
}
