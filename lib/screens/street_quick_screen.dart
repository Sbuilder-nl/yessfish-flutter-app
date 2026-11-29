import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/pick_image_source.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/street_widgets.dart';

/// Snel loggen (web /streetfishing/snel): foto → soort → lengte, gemaakt voor één hand op de kade.
/// Gaat via POST /street/quick-catch (telt als streetvangst; feed/privacy/dobbers zoals altijd).
class StreetQuickScreen extends StatefulWidget {
  const StreetQuickScreen({super.key});
  @override
  State<StreetQuickScreen> createState() => _StreetQuickScreenState();
}

class _StreetQuickScreenState extends State<StreetQuickScreen> {
  static const _maten = [10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80];
  Map<String, dynamic>? _meta;
  List _lures = [];
  Map? _foto; // {path, url}
  bool _fotoKlaar = false;
  int? _soort;
  int? _lengte;
  int? _lure;
  double? _lat, _lng;
  late String _privacy;
  bool _busy = false;
  Map? _klaar;
  String _fout = '';
  final _lengteCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _privacy = 'public';
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Street.minder(context)) setState(() => _privacy = 'friends');
      final lang = stLang(context);
      try { final m = await Street.meta(lang); if (mounted) setState(() => _meta = m); } catch (_) {}
      try {
        final r = await Api.get('/street/lures?lang=$lang') as Map;
        if (mounted) setState(() => _lures = ((r['lures'] as List?) ?? []).where((l) => l['active'] == true).toList());
      } catch (_) {}
    });
  }

  @override
  void dispose() { _lengteCtl.dispose(); super.dispose(); }

  Future<void> _kiesFoto() async {
    final bron = await pickImageSource(context);
    if (bron == null) return;
    XFile? x;
    try { x = await ImagePicker().pickImage(source: bron); } catch (_) {}
    if (x == null) return;
    setState(() { _busy = true; _fout = ''; });
    try {
      var pad = x.path;
      try {
        final dir = await getTemporaryDirectory();
        final doel = '${dir.path}/yf_street_${DateTime.now().microsecondsSinceEpoch}.jpg';
        final out = await FlutterImageCompress.compressAndGetFile(pad, doel, minWidth: 1600, minHeight: 1600, quality: 85);
        if (out != null) pad = out.path;
      } catch (_) {}
      final up = await Api.uploadImage(pad);
      if (mounted) setState(() { _foto = up; _fotoKlaar = true; });
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _locatie() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception();
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw Exception();
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
          .timeout(const Duration(seconds: 12));
      if (mounted) setState(() { _lat = p.latitude; _lng = p.longitude; });
    } catch (_) {
      if (mounted) streetSnack(context, st(context, 'locDenied'));
    }
  }

  Future<void> _opslaan() async {
    if (_soort == null) return;
    setState(() { _busy = true; _fout = ''; });
    try {
      final body = <String, dynamic>{'species_id': _soort, 'privacy': _privacy};
      if (_lengte != null) body['length_cm'] = _lengte;
      if (_foto?['path'] != null) body['photo_path'] = _foto!['path'];
      if (_lat != null) { body['latitude'] = _lat; body['longitude'] = _lng; }
      if (_lure != null) body['lure_id'] = _lure;
      final r = await Api.post('/street/quick-catch', body);
      if (mounted) setState(() => _klaar = r as Map);
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _opnieuw() => setState(() { _foto = null; _fotoKlaar = false; _soort = null; _lengte = null; _lengteCtl.clear(); _klaar = null; _fout = ''; });

  Widget _groot(String txt, VoidCallback? on, {Color bg = const Color(0xFFF1F5F9), Color fg = AppColors.navy, double h = 56, Key? key}) => SizedBox(
        height: h,
        child: ElevatedButton(
          key: key,
          onPressed: on,
          style: ElevatedButton.styleFrom(backgroundColor: bg, foregroundColor: fg, elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 6)),
          child: Text(txt, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final minder = Street.minder(context);
    final stap = !_fotoKlaar ? 1 : _soort == null ? 2 : 3;
    final soorten = ((_meta?['species'] as List?) ?? const []).cast<Map>();
    final klaar = _klaar;
    return Scaffold(
      appBar: AppBar(title: Text('⚡ ${st(context, 'quick')}')),
      body: ListView(padding: streetListPadding(context), children: [
        if (klaar != null)
          StreetCard(padding: const EdgeInsets.all(24), child: Column(key: const Key('quick-done'), children: [
            const Text('🎉', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 8),
            Text(st(context, 'saved'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.navy)),
            if (klaar['city'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(
                '📍 ${klaar['city']}${klaar['water'] is Map && klaar['water']['name'] != null ? ' · ${klaar['water']['name']}' : ''}',
                style: const TextStyle(color: Colors.black54))),
            const SizedBox(height: 16),
            ElevatedButton(style: streetBtn(AppColors.teal), onPressed: _opnieuw, child: Text('＋ ${st(context, 'again')}')),
          ]))
        else
          StreetCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < 3; i++) Expanded(child: Container(
                padding: const EdgeInsets.only(bottom: 4),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 4, color: stap > i ? AppColors.teal : const Color(0xFFE2E8F0)))),
                child: Text('${i + 1}. ${st(context, ['step1', 'step2', 'step3'][i])}', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: stap > i ? AppColors.teal : Colors.black38)),
              )),
            ]),
            const SizedBox(height: 16),
            if (stap == 1) ...[
              _groot(_busy ? '…' : '📷 ${st(context, 'takePhoto')}', _busy ? null : _kiesFoto, bg: AppColors.navy, fg: Colors.white, h: 110, key: const Key('btn-photo')),
              const SizedBox(height: 12),
              _groot('${st(context, 'skipPhoto')} →', () => setState(() => _fotoKlaar = true), key: const Key('btn-nophoto')),
            ],
            if (stap == 2) ...[
              if (_foto?['url'] != null) Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network('${_foto!['url']}', height: 160, fit: BoxFit.cover)),
              ),
              if (soorten.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
              GridView.count(
                key: const Key('species-grid'),
                crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.6,
                children: soorten.map((s) => _groot('🐟 ${s['name']}', () => setState(() => _soort = s['id'] as int))).toList(),
              ),
            ],
            if (stap == 3) ...[
              Row(children: [
                Text('🐟 ${soorten.firstWhere((s) => s['id'] == _soort, orElse: () => {'name': ''})['name']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                TextButton(onPressed: () => setState(() => _soort = null), child: const Text('✎')),
              ]),
              GridView.count(
                key: const Key('length-grid'),
                crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 1.4,
                children: _maten.map((m) => _groot('$m', () => setState(() { _lengte = m; _lengteCtl.text = '$m'; }),
                    bg: _lengte == m ? AppColors.navy : const Color(0xFFF1F5F9), fg: _lengte == m ? Colors.white : const Color(0xFF334155))).toList(),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Text('${st(context, 'step3')}: ', style: const TextStyle(color: Color(0xFF475569))),
                SizedBox(width: 100, child: TextField(
                  controller: _lengteCtl,
                  keyboardType: TextInputType.number,
                  decoration: streetInput(''),
                  onChanged: (v) => setState(() => _lengte = int.tryParse(v)),
                )),
                Text('  ${st(context, 'length')}'),
              ]),
              if (_lures.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _lure,
                  isExpanded: true,
                  decoration: streetInput(st(context, 'lure')),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(st(context, 'noLure'))),
                    ..._lures.map((l) => DropdownMenuItem<int?>(value: l['id'] as int, child: Text('${l['kind_label']} ${l['label']}', overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (v) => setState(() => _lure = v),
                ),
              ],
              const SizedBox(height: 12),
              _groot('📍 ${_lat != null ? st(context, 'locOn') : st(context, 'useLocation')}', _locatie,
                  bg: _lat != null ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9), fg: _lat != null ? const Color(0xFF065F46) : const Color(0xFF334155)),
              const SizedBox(height: 4),
              Text(st(context, 'locNeeded'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black45)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('priv-$minder'),
                initialValue: _privacy,
                isExpanded: true,
                decoration: streetInput(st(context, 'visibility')),
                items: [
                  if (!minder) DropdownMenuItem(value: 'public', child: Text(st(context, 'p_public'))),
                  DropdownMenuItem(value: 'friends', child: Text(st(context, 'p_friends'))),
                  DropdownMenuItem(value: 'private', child: Text(st(context, 'p_private'))),
                ],
                onChanged: (v) => setState(() => _privacy = v ?? _privacy),
              ),
              if (_fout.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fout, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 12),
              _groot(_busy ? '…' : '✓ ${st(context, 'logIt')}', _busy ? null : _opslaan, bg: AppColors.teal, fg: Colors.white, h: 64, key: const Key('btn-save-catch')),
            ],
            if (_fout.isNotEmpty && stap != 3) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fout, style: const TextStyle(color: Colors.red))),
          ])),
      ]),
    );
  }
}
