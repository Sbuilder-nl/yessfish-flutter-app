import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/report.dart';
import '../widgets/street_widgets.dart';
import 'street_map_screen.dart';

/// Streetrondes (web /streetfishing/rondes): eigen rondes + gedeelde; deel-link
/// https://yessfish.com/streetfishing/rondes?code=… opent (via de deep-link) direct in dit scherm.
class StreetRoutesScreen extends StatefulWidget {
  final String? code;
  const StreetRoutesScreen({super.key, this.code});
  @override
  State<StreetRoutesScreen> createState() => _StreetRoutesScreenState();
}

/// Haalt de 10-tekens-code uit een gedeelde link of uit losse invoer.
String? streetRouteCode(String invoer) {
  final s = invoer.trim();
  final uri = Uri.tryParse(s);
  final q = uri?.queryParameters['code'];
  final kandidaat = (q ?? s).toLowerCase();
  return RegExp(r'^[a-z0-9]{10}$').hasMatch(kandidaat) ? kandidaat : null;
}

class _StreetRoutesScreenState extends State<StreetRoutesScreen> {
  Map? _gedeeld;
  String? _gedeeldFout;
  List _routes = [];
  List _spots = [];
  final List<int> _kies = [];
  final _naam = TextEditingController();
  final _codeCtl = TextEditingController();
  String _privacy = 'private';
  String _fout = '';
  bool _laden = true;

  @override
  void initState() {
    super.initState();
    _laad();
    if (widget.code != null) _openCode(widget.code!);
  }

  @override
  void dispose() { _naam.dispose(); _codeCtl.dispose(); super.dispose(); }

  Future<void> _laad() async {
    try { final r = await Api.get('/street/routes') as Map; if (mounted) setState(() => _routes = (r['routes'] as List?) ?? []); } catch (_) {}
    try { final r = await Api.get('/street/spots?mine=1') as Map; if (mounted) setState(() => _spots = (r['spots'] as List?) ?? []); } catch (_) {}
    if (mounted) setState(() => _laden = false);
  }

  Future<void> _openCode(String invoer) async {
    final code = streetRouteCode(invoer);
    if (code == null) { setState(() { _gedeeld = null; _gedeeldFout = st(context, 'notFound'); }); return; }
    try {
      final r = await Api.get('/street/routes/code/$code') as Map;
      if (mounted) setState(() { _gedeeld = r['route'] as Map; _gedeeldFout = null; });
    } catch (_) {
      if (mounted) setState(() { _gedeeld = null; _gedeeldFout = st(context, 'notFound'); });
    }
  }

  Future<void> _maak() async {
    setState(() => _fout = '');
    try {
      await Api.post('/street/routes', {'name': _naam.text.trim().isEmpty ? st(context, 'routes') : _naam.text.trim(), 'spot_ids': _kies, 'privacy': _privacy});
      _kies.clear();
      _naam.clear();
      if (mounted) streetSnack(context, st(context, 'routeSaved'));
      await _laad();
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    }
  }

  Future<void> _verwijder(Map r) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      scrollable: true,
      content: Text(st(context, 'confirmDel')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(st(context, 'cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(st(context, 'del'), style: const TextStyle(color: Colors.red))),
      ],
    ));
    if (ok != true) return;
    try { await Api.delete('/street/routes/${r['id']}'); await _laad(); } catch (e) { if (mounted) streetSnack(context, Street.fout(context, e)); }
  }

  Widget _kaart(Map r) {
    final punten = (r['points'] as List?) ?? const [];
    final eerste = punten.isNotEmpty ? punten.first as Map : null;
    final afstand = r['distance_m'] != null ? ' · ${st(context, 'distance')} ${((r['distance_m'] as num) / 1000).toStringAsFixed(1)} km' : '';
    final mijn = r['is_mine'] == true;
    return StreetCard(child: Column(key: ValueKey('route-${r['id']}'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('🧭 ${r['name']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
          Text('@${r['owner']}${r['city'] != null ? ' · ${r['city']}' : ''} · ${punten.length} ${st(context, 'spots')}$afstand',
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ])),
        if (eerste != null) TextButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StreetMapScreen(
              startLat: (eerste['lat'] as num).toDouble(), startLng: (eerste['lng'] as num).toDouble(), startZoom: 15, toonRonde: r))),
          icon: const Icon(Icons.map_outlined, size: 18),
          label: Text(st(context, 'openMap')),
        ),
      ]),
      const SizedBox(height: 6),
      ...punten.asMap().entries.map((e) {
        final p = e.value as Map;
        return Text('${e.key + 1}. ${p['name'] ?? st(context, 'spotVague')}${p['vague'] == true ? ' (± 400 m)' : ''}', style: const TextStyle(fontSize: 14, color: Color(0xFF334155)));
      }),
      if ((r['hidden_points'] ?? 0) > 0) Text('${r['hidden_points']} ${st(context, 'hiddenPts')}', style: const TextStyle(fontSize: 12, color: Colors.black45)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (mijn && r['share_code'] != null && r['privacy'] != 'private') ActionChip(
          avatar: const Icon(Icons.link, size: 16, color: Colors.white),
          backgroundColor: AppColors.navy,
          labelStyle: const TextStyle(color: Colors.white),
          label: Text(st(context, 'share')),
          onPressed: () => Share.share('${st(context, 'shareMsg')}: ${r['name']}\n${Config.webOrigin}/streetfishing/rondes?code=${r['share_code']}'),
        ),
        if (mijn) ActionChip(
          backgroundColor: const Color(0xFFFEF2F2),
          labelStyle: const TextStyle(color: Color(0xFFB91C1C)),
          label: Text(st(context, 'del')),
          onPressed: () => _verwijder(r),
        ),
        if (!mijn) ActionChip(
          avatar: const Icon(Icons.flag_outlined, size: 16),
          label: Text(st(context, 'report')),
          onPressed: () => showReportSheet(context, type: 'street_route', targetId: r['id'] as int),
        ),
      ]),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final minder = Street.minder(context);
    final mijn = _routes.where((r) => r['is_mine'] == true).toList();
    final anderen = _routes.where((r) => r['is_mine'] != true).toList();
    if (minder && _privacy == 'public') _privacy = 'friends';
    return Scaffold(
      appBar: AppBar(title: Text('🧭 ${st(context, 'routes')}')),
      body: RefreshIndicator(
        onRefresh: _laad,
        child: ListView(padding: streetListPadding(context), children: [
          // Gedeelde ronde via link of code
          StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: TextField(key: const Key('route-code'), controller: _codeCtl, decoration: streetInput(st(context, 'enterCode')))),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: () => _openCode(_codeCtl.text), child: Text(st(context, 'open'))),
            ]),
            if (_gedeeldFout != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_gedeeldFout!, style: const TextStyle(color: Color(0xFFB45309)))),
          ])),
          if (_gedeeld != null) ...[
            Text(st(context, 'routeLink'), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
            const SizedBox(height: 6),
            _kaart(_gedeeld!),
          ],
          StreetTitle(st(context, 'myRoutes')),
          if (_laden) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
          ...mijn.map((r) => _kaart(r as Map)),
          StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            StreetTitle('＋ ${st(context, 'newRoute')}'),
            Text(st(context, 'routeHint'), style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 8),
            if (_spots.isEmpty && !_laden) Text(st(context, 'noSpotsYet'), style: const TextStyle(color: Colors.black45)),
            Wrap(spacing: 8, runSpacing: 8, children: _spots.map((s) {
              final i = _kies.indexOf(s['id'] as int);
              return ChoiceChip(
                label: Text('${i >= 0 ? '${i + 1}. ' : ''}${s['name'] ?? '—'}'),
                selected: i >= 0,
                showCheckmark: false,
                selectedColor: const Color(0xFFF59E0B),
                labelStyle: TextStyle(color: i >= 0 ? Colors.white : const Color(0xFF334155)),
                onSelected: (_) => setState(() { i >= 0 ? _kies.remove(s['id'] as int) : _kies.add(s['id'] as int); }),
              );
            }).toList()),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _naam, maxLength: 120, decoration: streetInput(st(context, 'name')).copyWith(counterText: ''))),
              const SizedBox(width: 8),
              Expanded(child: DropdownButtonFormField<String>(
                key: ValueKey('rpriv-$minder'),
                initialValue: _privacy,
                isExpanded: true,
                decoration: streetInput(st(context, 'privacy')),
                items: [
                  DropdownMenuItem(value: 'private', child: Text(st(context, 'p_private'))),
                  DropdownMenuItem(value: 'friends', child: Text(st(context, 'p_friends'))),
                  if (!minder) DropdownMenuItem(value: 'public', child: Text(st(context, 'p_public'))),
                ],
                onChanged: (v) => setState(() => _privacy = v ?? _privacy),
              )),
            ]),
            if (_fout.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_fout, style: const TextStyle(color: Colors.red))),
            const SizedBox(height: 10),
            ElevatedButton(key: const Key('make-route'), style: streetBtn(const Color(0xFFF59E0B)), onPressed: _kies.length < 2 ? null : _maak, child: Text(st(context, 'saveRoute'))),
          ])),
          const SizedBox(height: 8),
          StreetTitle(st(context, 'sharedRoutes')),
          ...anderen.map((r) => _kaart(r as Map)),
        ]),
      ),
    );
  }
}
