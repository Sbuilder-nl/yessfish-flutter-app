import 'dart:async';
import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import 'street_widgets.dart';

/// Jigkop-adviseur (gratis, ook zonder YessFish+). Rekent op de API (/street/jighead), zodat app en web
/// precies hetzelfde advies geven (0,5–3 g ultralight in ondiep stadswater).
class StreetJigTool extends StatefulWidget {
  final bool compact;
  const StreetJigTool({super.key, this.compact = false});
  @override
  State<StreetJigTool> createState() => _StreetJigToolState();
}

class _StreetJigToolState extends State<StreetJigTool> {
  static const _soorten = ['baars', 'snoekbaars', 'snoek', 'roofblei', 'winde', 'kopvoorn', 'zeebaars'];
  String _soort = 'baars';
  double _shad = 4;
  double _diepte = 1.5;
  String _flow = 'geen';
  String _wind = 'stil';
  Map? _a;
  bool _fout = false;
  Timer? _t;
  String? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = stLang(context);
    if (l != _lang) { _lang = l; _laad(); }
  }

  @override
  void dispose() { _t?.cancel(); super.dispose(); }

  void _laad() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 200), () async {
      final q = 'species=$_soort&shad_cm=${Street.num1(_shad)}&depth_m=${Street.num1(_diepte)}&flow=$_flow&wind=$_wind&lang=${_lang ?? 'nl'}';
      try {
        final r = await Api.get('/street/jighead?$q');
        if (mounted) setState(() { _a = r as Map; _fout = false; });
      } catch (_) {
        if (mounted) setState(() => _fout = true);
      }
    });
  }

  String _g(num v) => Street.num1(v).replaceAll('.', stLang(context) == 'en' ? '.' : ',');

  Widget _dd<T>(String label, T value, List<T> opts, String Function(T) lbl, void Function(T) on) => DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        decoration: streetInput(label),
        items: opts.map((o) => DropdownMenuItem<T>(value: o, child: Text(lbl(o), overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) { if (v != null) { setState(() => on(v)); _laad(); } },
      );

  Widget _stepper(String label, double v, double min, double max, double step, void Function(double) on) => InputDecorator(
        decoration: streetInput(label),
        child: Row(children: [
          InkWell(onTap: v - step < min ? null : () { setState(() => on(v - step)); _laad(); },
              child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.remove_circle_outline, color: AppColors.teal))),
          Expanded(child: Text(_g(v), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          InkWell(onTap: v + step > max ? null : () { setState(() => on(v + step)); _laad(); },
              child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.add_circle_outline, color: AppColors.teal))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final a = _a;
    return StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('🏙️ ${st(context, 'jig')}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(20)),
          child: Text(st(context, 'free'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF047857))),
        ),
      ]),
      const SizedBox(height: 12),
      _dd<String>(st(context, 'species'), _soort, _soorten, (s) => st(context, 'sp_$s'), (v) => _soort = v),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _stepper(st(context, 'shad'), _shad, 1, 30, 0.5, (v) => _shad = v)),
        const SizedBox(width: 10),
        Expanded(child: _stepper(st(context, 'depth'), _diepte, 0.5, 20, 0.5, (v) => _diepte = v)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _dd<String>(st(context, 'flow'), _flow, const ['geen', 'licht', 'matig', 'sterk'], (f) => st(context, 'flow_$f'), (v) => _flow = v)),
        const SizedBox(width: 10),
        Expanded(child: _dd<String>(st(context, 'wind'), _wind, const ['stil', 'matig', 'hard'], (w) => st(context, 'wind_$w'), (v) => _wind = v)),
      ]),
      if (_fout && a == null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(st(context, 'error'), style: const TextStyle(color: Colors.red))),
      if (a != null) ...[
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF0EA5E9).withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(st(context, 'advice').toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: 0.5, color: Colors.black45)),
            Text('${_g(a['min_g'] as num)}–${_g(a['max_g'] as num)} g', key: const Key('jig-range'),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.navy)),
            if (a['label'] != null)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(20)),
                child: Text('${a['label']}'.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: StreetMini(st(context, 'ideal'), '${_g(a['ideal_g'] as num)} g')),
          const SizedBox(width: 8),
          Expanded(child: StreetMini(st(context, 'hook'), '${a['hook'] ?? '—'}')),
        ]),
        const SizedBox(height: 10),
        Text('🎯 ${a['tip'] ?? ''}', style: const TextStyle(fontSize: 14, color: Color(0xFF475569))),
        if (!widget.compact) ...[
          const SizedBox(height: 4),
          Text('💡 ${a['general_tip'] ?? ''}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ],
      ],
    ]));
  }
}
