import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/report.dart';
import '../widgets/street_widgets.dart';

/// Samen vissen (web /streetfishing/samen): groepsafspraak op een openbare plek, ALLEEN 18+.
/// Jonger of onbekend → blokscherm (de API geeft dan ook geen afspraken terug en weigert aanmaken/aanmelden).
/// Melden via de bestaande meldknop (type street_meetup).
class StreetTogetherScreen extends StatefulWidget {
  const StreetTogetherScreen({super.key});
  @override
  State<StreetTogetherScreen> createState() => _StreetTogetherScreenState();
}

class _StreetTogetherScreenState extends State<StreetTogetherScreen> {
  Map? _d;
  bool _laden = true;
  List<String> _cities = [];
  String _city = '';
  DateTime? _wanneer;
  final _title = TextEditingController(), _place = TextEditingController(), _desc = TextEditingController();
  int _max = 6;
  String _fout = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Street.minder(context)) { setState(() { _d = {'age_blocked': true, 'meetups': []}; _laden = false; }); return; }
      _laad();
      try { final c = await Street.cities(); if (mounted) setState(() => _cities = c.map((x) => '${x['city']}').toList()); } catch (_) {}
    });
  }

  @override
  void dispose() { _title.dispose(); _place.dispose(); _desc.dispose(); super.dispose(); }

  Future<void> _laad() async {
    try {
      final r = await Api.get('/street/meetups?lang=${stLang(context)}');
      if (mounted) setState(() => _d = r as Map);
    } catch (e) {
      // 403 (leeftijd) → blokscherm; overige fouten → melding.
      if (mounted) setState(() => _d = (e is ApiException && e.status == 403) ? {'age_blocked': true, 'meetups': [], 'message': Street.fout(context, e)} : _d);
      if (mounted && !(e is ApiException && e.status == 403)) setState(() => _fout = Street.fout(context, e));
    } finally {
      if (mounted) setState(() => _laden = false);
    }
  }

  Future<void> _actie(int id, String a) async {
    if (a == 'cancel') {
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        scrollable: true,
        content: Text(st(context, 'confirmCancel')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(st(context, 'back'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(st(context, 'cancelMeet'), style: const TextStyle(color: Colors.red))),
        ],
      ));
      if (ok != true) return;
    }
    try { await Api.post('/street/meetups/$id/$a'); await _laad(); } catch (e) { if (mounted) streetSnack(context, Street.fout(context, e)); }
  }

  Future<void> _kiesTijd() async {
    final nu = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: nu, lastDate: nu.add(const Duration(days: 89)), initialDate: _wanneer ?? nu.add(const Duration(days: 1)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_wanneer ?? DateTime(nu.year, nu.month, nu.day, 10)));
    if (t == null) return;
    setState(() => _wanneer = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _plaats() async {
    setState(() { _fout = ''; _busy = true; });
    try {
      await Api.post('/street/meetups', {
        'city': _city, 'title': _title.text.trim(), 'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'starts_at': _wanneer!.toUtc().toIso8601String(), 'meet_place': _place.text.trim(), 'max_people': _max,
      });
      _title.clear(); _place.clear(); _desc.clear();
      await _laad();
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _blok(String? msg) => Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(key: const Key('age-blocked'), mainAxisSize: MainAxisSize.min, children: [
          const Text('🔞', style: TextStyle(fontSize: 56)),
          const SizedBox(height: 12),
          Text(st(context, 'adultsTitle'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.navy)),
          const SizedBox(height: 8),
          Text(msg ?? st(context, 'adultsOnly'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Colors.black54)),
          const SizedBox(height: 20),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(st(context, 'back'))),
        ]),
      ));

  Widget _afspraak(Map m) {
    final vol = (m['count'] as int) >= (m['max_people'] as int);
    final deelnemers = ((m['participants'] as List?) ?? const []).map((p) => '@$p').join(', ');
    return StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('🤝 ${m['title']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
      const SizedBox(height: 2),
      Text('📅 ${Street.datum(context, m['starts_at']?.toString(), tijd: true)} · 📍 ${m['meet_place']}, ${m['city']}', style: const TextStyle(fontSize: 14, color: Color(0xFF475569))),
      if ((m['description'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${m['description']}', style: const TextStyle(fontSize: 14, color: Colors.black54))),
      const SizedBox(height: 4),
      Text('${st(context, 'organizer')}: @${m['organizer']} · ${m['count']}/${m['max_people']} ${st(context, 'people')}${deelnemers.isNotEmpty ? ' · $deelnemers' : ''}',
          style: const TextStyle(fontSize: 12, color: Colors.black45)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (m['is_mine'] == true)
          ElevatedButton(onPressed: () => _actie(m['id'] as int, 'cancel'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFEF2F2), foregroundColor: const Color(0xFFB91C1C), elevation: 0),
              child: Text(st(context, 'cancelMeet')))
        else if (m['joined'] == true)
          ElevatedButton(onPressed: () => _actie(m['id'] as int, 'leave'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF1F5F9), foregroundColor: const Color(0xFF334155), elevation: 0),
              child: Text(st(context, 'leave')))
        else
          ElevatedButton(onPressed: vol ? null : () => _actie(m['id'] as int, 'join'),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: Colors.white),
              child: Text(vol ? st(context, 'full') : st(context, 'join'))),
        if (m['is_mine'] != true) OutlinedButton.icon(
          key: ValueKey('report-meet-${m['id']}'),
          onPressed: () => showReportSheet(context, type: 'street_meetup', targetId: m['id'] as int),
          icon: const Icon(Icons.flag_outlined, size: 16),
          label: Text(st(context, 'report')),
        ),
      ]),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final geblokkeerd = d?['age_blocked'] == true;
    final lijst = (d?['meetups'] as List?) ?? const [];
    final kan = _city.isNotEmpty && _title.text.trim().isNotEmpty && _wanneer != null && _place.text.trim().isNotEmpty && !_busy;
    return Scaffold(
      appBar: AppBar(title: Text('🤝 ${st(context, 'together')}')),
      body: geblokkeerd ? _blok(d?['message']?.toString()) : RefreshIndicator(
        onRefresh: _laad,
        child: ListView(padding: streetListPadding(context), children: [
          if (d?['safety'] != null) Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12)),
            child: Text('🛡️ ${st(context, 'safety')}: ${d!['safety']}', style: const TextStyle(fontSize: 12, color: Color(0xFF92400E))),
          ),
          if (_laden) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
          if (!_laden && lijst.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(st(context, 'none'), style: const TextStyle(color: Colors.black45))),
          ...lijst.map((m) => _afspraak(m as Map)),
          StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            StreetTitle('＋ ${st(context, 'newMeet')}'),
            DropdownButtonFormField<String>(
              key: ValueKey('mcity-${_cities.length}'),
              initialValue: _city.isEmpty ? null : _city,
              isExpanded: true,
              decoration: streetInput(st(context, 'city')),
              items: _cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (v) => setState(() => _city = v ?? ''),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _kiesTijd,
              icon: const Icon(Icons.event),
              label: Text(_wanneer == null ? '${st(context, 'when')} — ${st(context, 'pickDate')}' : '${st(context, 'when')}: ${Street.datum(context, _wanneer!.toIso8601String(), tijd: true)}'),
            ),
            const SizedBox(height: 10),
            TextField(controller: _title, maxLength: 120, onChanged: (_) => setState(() {}), decoration: streetInput(st(context, 'titleF')).copyWith(counterText: '')),
            const SizedBox(height: 10),
            TextField(controller: _place, maxLength: 160, onChanged: (_) => setState(() {}), decoration: streetInput(st(context, 'where')).copyWith(counterText: '')),
            const SizedBox(height: 10),
            TextField(controller: _desc, maxLength: 1000, maxLines: 2, decoration: streetInput(st(context, 'descF')).copyWith(counterText: '')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: Text(st(context, 'maxPeople'))),
              IconButton(onPressed: _max > 3 ? () => setState(() => _max--) : null, icon: const Icon(Icons.remove_circle_outline)),
              Text('$_max', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              IconButton(onPressed: _max < 20 ? () => setState(() => _max++) : null, icon: const Icon(Icons.add_circle_outline)),
            ]),
            if (_fout.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_fout, style: const TextStyle(color: Colors.red))),
            const SizedBox(height: 8),
            ElevatedButton(key: const Key('post-meet'), style: streetBtn(AppColors.teal), onPressed: kan ? _plaats : null, child: Text(st(context, 'newMeet'))),
          ])),
        ]),
      ),
    );
  }
}
