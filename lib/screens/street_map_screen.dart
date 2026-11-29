import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';
import '../widgets/report.dart';
import '../widgets/street_widgets.dart';
import 'street_together_screen.dart';

/// Interactieve streetfishing-kaart (web components/street/StreetMap.tsx), met de kaartbibliotheek die de app
/// al heeft (flutter_map + marker_cluster). Lagen aan/uit, filters, onderpaneel met regels (met bron), beste aas
/// en eigen vangsten; stek toevoegen door te tikken; route tekenen langs eigen stekken; 'waar ben ik' alleen met
/// toestemming (wordt niet opgeslagen); OSM-gegevens onder ODbL met bronvermelding.
class StreetMapScreen extends StatefulWidget {
  final double? startLat, startLng, startZoom;
  final Map? toonRonde;
  const StreetMapScreen({super.key, this.startLat, this.startLng, this.startZoom, this.toonRonde});
  @override
  State<StreetMapScreen> createState() => _StreetMapScreenState();
}

class _StreetMapScreenState extends State<StreetMapScreen> {
  final _map = MapController();
  Map<String, dynamic>? _meta;
  final Map<String, bool> _lagen = {'water': true, 'osm': true, 'mine': true, 'shared': true, 'routes': true, 'meet': false, 'chal': false};
  String _paneel = 'none';
  String _kind = '', _soort = '', _maand = '', _stad = '';
  List<Map<String, dynamic>> _cities = [];
  String _bbox = '';
  double _zoom = 14;
  List _waters = [], _spots = [], _osm = [], _routes = [], _meets = [], _chal = [];
  int _osmPending = 0;
  String _mode = 'view'; // view | add | route
  final List<Map> _routePts = [];
  LatLng? _ik;
  String _melding = '';
  Timer? _deb;
  Timer? _osmTimer;
  int _osmPoging = 0;
  bool _minder = false;

  static const _osmCopyright = 'https://www.openstreetmap.org/copyright';

  @override
  void initState() {
    super.initState();
    _zoom = widget.startZoom ?? 14;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _minder = Street.minder(context);
      try { final m = await Street.meta(stLang(context)); if (mounted) setState(() => _meta = m); } catch (_) {}
      try { final c = await Street.cities(); if (mounted) setState(() => _cities = c); } catch (_) {}
      _laadRoutes();
    });
  }

  @override
  void dispose() { _deb?.cancel(); _osmTimer?.cancel(); super.dispose(); }

  // ───────────────────────── Data ─────────────────────────

  void _opBeweging(MapCamera cam) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      final b = cam.visibleBounds;
      final s = [b.south, b.west, b.north, b.east].map((x) => x.toStringAsFixed(5)).join(',');
      setState(() { _bbox = s; _zoom = cam.zoom; });
      _laadAlles();
    });
  }

  void _laadAlles() {
    _laadWaters();
    _laadSpots();
    _laadOsm();
    _laadChal();
    _laadMeets();
  }

  Future<void> _laadWaters() async {
    if (_bbox.isEmpty || _lagen['water'] != true) { setState(() => _waters = []); return; }
    try {
      final r = await Api.get('/street/waters?${_stad.isNotEmpty ? 'city=${Uri.encodeQueryComponent(_stad)}' : 'bbox=$_bbox'}&lang=${stLang(context)}') as Map;
      if (mounted) setState(() => _waters = (r['waters'] as List?) ?? []);
    } catch (_) {}
  }

  Future<void> _laadSpots() async {
    if (_bbox.isEmpty) return;
    if (_lagen['mine'] != true && _lagen['shared'] != true && _mode != 'route') { setState(() => _spots = []); return; }
    final q = <String, String>{'bbox': _bbox};
    if (_kind.isNotEmpty) q['kind'] = _kind;
    if (_soort.isNotEmpty) q['species_id'] = _soort;
    if (_maand.isNotEmpty) q['month'] = _maand;
    try {
      final r = await Api.get('/street/spots?${Uri(queryParameters: q).query}') as Map;
      if (mounted) setState(() => _spots = (r['spots'] as List?) ?? []);
    } catch (_) {}
  }

  Future<void> _laadOsm() async {
    _osmTimer?.cancel();
    if (_bbox.isEmpty || _lagen['osm'] != true || _zoom < 14) { setState(() { _osm = []; _osmPending = 0; }); return; }
    _osmPoging = 0;
    final bbox = _bbox;
    Future<void> haal() async {
      try {
        final r = await Api.get('/street/osm?bbox=$bbox') as Map;
        if (!mounted || bbox != _bbox) return;
        setState(() { _osm = (r['features'] as List?) ?? []; _osmPending = (r['pending'] as num?)?.toInt() ?? 0; });
        if (_osmPending > 0 && _osmPoging++ < 6) _osmTimer = Timer(const Duration(seconds: 8), haal);
      } catch (_) {}
    }
    await haal();
  }

  Future<void> _laadRoutes() async {
    if (_lagen['routes'] != true) { setState(() => _routes = []); return; }
    try {
      final r = await Api.get('/street/routes${_stad.isNotEmpty ? '?city=${Uri.encodeQueryComponent(_stad)}' : ''}') as Map;
      if (mounted) setState(() => _routes = (r['routes'] as List?) ?? []);
    } catch (_) {}
  }

  Future<void> _laadMeets() async {
    if (_lagen['meet'] != true || _minder) { if (_meets.isNotEmpty) setState(() => _meets = []); return; }
    try {
      final r = await Api.get('/street/meetups${_stad.isNotEmpty ? '?city=${Uri.encodeQueryComponent(_stad)}' : ''}') as Map;
      if (mounted) setState(() => _meets = (r['meetups'] as List?) ?? []);
    } catch (_) {}
  }

  Future<void> _laadChal() async {
    if (_lagen['chal'] != true) { if (_chal.isNotEmpty) setState(() => _chal = []); return; }
    try {
      final r = await Api.get('/street/challenge/map${_maand.isNotEmpty ? '?month=$_maand' : ''}') as Map;
      final l = ((r['catches'] as List?) ?? []).where((c) => _stad.isEmpty || c['city'] == _stad).toList();
      if (mounted) setState(() => _chal = l);
    } catch (_) {}
  }

  // ───────────────────────── Acties ─────────────────────────

  Future<void> _waarBenIk() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception();
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw Exception();
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final ll = LatLng(p.latitude, p.longitude);
      setState(() { _ik = ll; _melding = ''; });
      _map.move(ll, 16);
    } catch (_) {
      if (mounted) setState(() => _melding = st(context, 'locDenied'));
    }
  }

  void _kiesStad(String c) {
    setState(() => _stad = c);
    final x = _cities.firstWhere((k) => k['city'] == c, orElse: () => {});
    if (x['lat'] != null && x['lng'] != null) {
      _map.move(LatLng((x['lat'] as num).toDouble(), (x['lng'] as num).toDouble()), 14);
    }
    _laadAlles();
    _laadRoutes();
  }

  void _toggleLaag(String k) {
    setState(() => _lagen[k] = !(_lagen[k] ?? false));
    switch (k) {
      case 'water': _laadWaters(); break;
      case 'osm': _laadOsm(); break;
      case 'mine': case 'shared': _laadSpots(); break;
      case 'routes': _laadRoutes(); break;
      case 'meet': _laadMeets(); break;
      case 'chal': _laadChal(); break;
    }
  }

  void _onSpotTap(Map s) {
    if (_mode == 'route') {
      if (s['is_mine'] == true) {
        setState(() { if (!_routePts.any((x) => x['id'] == s['id'])) _routePts.add(s); });
      } else {
        streetSnack(context, st(context, 'onlyOwn'));
      }
      return;
    }
    _sheet((c) => _SpotInfo(s: s, meta: _meta));
  }

  void _onMapTap(LatLng ll) {
    if (_mode != 'add') return;
    _sheet((c) => _NieuweStek(lat: ll.latitude, lng: ll.longitude, meta: _meta ?? {}, minder: _minder)).then((ok) {
      if (!mounted) return;
      setState(() { _mode = 'view'; if (ok == true) _lagen['mine'] = true; });
      if (ok == true) { streetSnack(context, st(context, 'spotSaved')); _laadSpots(); }
    });
  }

  Future<T?> _sheet<T>(Widget Function(BuildContext) b) => showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (c) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(c).padding.bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Spacer(),
                  Container(width: 48, height: 5, decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(3))),
                  Expanded(child: Align(alignment: Alignment.centerRight, child: IconButton(
                    tooltip: st(context, 'close'), onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)))),
                ]),
                b(c),
              ]),
            ),
          ),
        ),
      );

  // ───────────────────────── Markers ─────────────────────────

  Widget _pin(String emoji, Color ring, double size, {VoidCallback? onTap, Key? key}) => GestureDetector(
        key: key,
        onTap: onTap,
        child: Container(
          width: size, height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: ring, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 1))]),
          child: Text(emoji, style: TextStyle(fontSize: size * 0.48, height: 1)),
        ),
      );

  Widget _cluster(Color kleur, List<Marker> m) {
    final n = m.length;
    final s = n < 10 ? 34.0 : n < 100 ? 40.0 : 46.0;
    return Container(
      width: s, height: s,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: kleur, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 6, offset: Offset(0, 2))]),
      child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
    );
  }

  Widget _clusterLaag(List<Marker> markers, Color kleur) => MarkerClusterLayerWidget(
        key: ValueKey('cl-${kleur.toARGB32()}-${markers.length}'),
        options: MarkerClusterLayerOptions(
          markers: markers,
          maxClusterRadius: 45,
          disableClusteringAtZoom: 17,
          size: const Size(46, 46),
          markerChildBehavior: true,
          showPolygon: false,
          builder: (c, m) => _cluster(kleur, m),
        ),
      );

  LatLng _ll(Map x, [String a = 'lat', String b = 'lng']) => LatLng((x[a] as num).toDouble(), (x[b] as num).toDouble());

  // ───────────────────────── UI ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final mijn = _spots.where((s) => s['is_mine'] == true && (_lagen['mine'] == true || _mode == 'route')).toList();
    final gedeeld = _spots.where((s) => s['is_mine'] != true && _lagen['shared'] == true).toList();
    final exact = gedeeld.where((s) => s['vague'] != true).toList();
    final vaag = gedeeld.where((s) => s['vague'] == true).toList();
    final ronde = widget.toonRonde;
    final bottom = MediaQuery.of(context).padding.bottom;
    const half = Street.raster / 2;

    return Scaffold(
      appBar: AppBar(title: Text('🗺️ ${st(context, 'map')}')),
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: LatLng(widget.startLat ?? 52.0907, widget.startLng ?? 5.1214),
            initialZoom: widget.startZoom ?? 14,
            minZoom: 5, maxZoom: 19,
            onMapReady: () => _opBeweging(_map.camera),
            onPositionChanged: (cam, _) => _opBeweging(cam),
            onTap: (_, ll) => _onMapTap(ll),
          ),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'nl.sbuilder.yessfish',
                maxZoom: 19, tileProvider: CancellableNetworkTileProvider()),
            if (_lagen['shared'] == true && vaag.isNotEmpty) PolygonLayer(polygons: vaag.map((s) {
              final c = _ll(s as Map);
              return Polygon(points: [
                LatLng(c.latitude - half, c.longitude - half), LatLng(c.latitude - half, c.longitude + half),
                LatLng(c.latitude + half, c.longitude + half), LatLng(c.latitude + half, c.longitude - half),
              ], color: const Color(0x268B5CF6), borderColor: const Color(0xFF8B5CF6), borderStrokeWidth: 1,
                  pattern: StrokePattern.dashed(segments: const [4, 4]));
            }).toList()),
            if (_lagen['routes'] == true || ronde != null) PolylineLayer(polylines: [
              ..._routes.where((r) => (r['points'] as List).length > 1).map((r) => Polyline(
                points: (r['points'] as List).map((p) => _ll(p as Map)).toList(),
                color: r['is_mine'] == true ? const Color(0xD9F59E0B) : const Color(0xD9A855F7),
                strokeWidth: 5,
                pattern: r['is_mine'] == true ? const StrokePattern.solid() : StrokePattern.dashed(segments: const [8, 6]),
              )),
              if (ronde != null && (ronde['points'] as List).length > 1) Polyline(
                points: (ronde['points'] as List).map((p) => _ll(p as Map)).toList(), color: const Color(0xFFF59E0B), strokeWidth: 6),
              if (_mode == 'route' && _routePts.length > 1) Polyline(points: _routePts.map(_ll).toList(), color: const Color(0xFFF59E0B), strokeWidth: 6),
            ]),
            if (_lagen['chal'] == true && _chal.isNotEmpty) CircleLayer(circles: _chal.map((c) => CircleMarker(
              point: _ll(c as Map), radius: 7, color: const Color(0xCCFCA5A5), borderColor: const Color(0xFFDC2626), borderStrokeWidth: 2)).toList()),
            if (_lagen['water'] == true && _waters.isNotEmpty) _clusterLaag(_waters.map((w) => Marker(
              point: _ll(w as Map), width: 32, height: 32,
              child: _pin('🏙️', Street.statusRing[w['permit_status']] ?? const Color(0xFF64748B), 32,
                  onTap: _mode == 'view' ? () => _sheet((c) => _WaterInfo(w: w)) : null),
            )).toList(), AppColors.navy),
            if (_lagen['osm'] == true && _zoom >= 14 && _mode != 'route' && _osm.isNotEmpty) _clusterLaag(_osm.map((o) => Marker(
              point: _ll(o as Map), width: 26, height: 26,
              child: _pin(Street.osmIcon[o['kind']] ?? '•', const Color(0xFF0EA5E9), 26,
                  onTap: _mode == 'view' ? () => _sheet((c) => _OsmInfo(o: o, meta: _meta)) : null),
            )).toList(), const Color(0xFF0EA5E9)),
            if (exact.isNotEmpty) _clusterLaag(exact.map((s) => Marker(
              point: _ll(s as Map), width: 30, height: 30,
              child: _pin(Street.kindIcon[s['kind'] ?? 'overig'] ?? '📍', const Color(0xFF8B5CF6), 30, onTap: () => _onSpotTap(s)),
            )).toList(), const Color(0xFF8B5CF6)),
            if (vaag.isNotEmpty) MarkerLayer(markers: vaag.map((s) => Marker(
              point: _ll(s as Map), width: 30, height: 30,
              child: GestureDetector(onTap: () => _onSpotTap(s), child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), shape: BoxShape.circle, border: Border.all(color: const Color(0xFF8B5CF6))),
                child: Text(Street.kindIcon[s['kind'] ?? 'overig'] ?? '📍', style: const TextStyle(fontSize: 13)),
              )),
            )).toList()),
            if (mijn.isNotEmpty) _clusterLaag(mijn.map((s) {
              final gekozen = _routePts.indexWhere((x) => x['id'] == s['id']);
              return Marker(
                point: _ll(s as Map), width: 36, height: 36,
                child: gekozen >= 0
                    ? GestureDetector(onTap: () => _onSpotTap(s), child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: const Color(0xFFF59E0B), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                        child: Text('${gekozen + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))))
                    : _pin(Street.kindIcon[s['kind'] ?? 'overig'] ?? '📍', AppColors.navy, 36, onTap: () => _onSpotTap(s), key: ValueKey('my-spot-${s['id']}')),
              );
            }).toList(), AppColors.navy),
            if (_lagen['routes'] == true && _mode == 'view') MarkerLayer(markers: _routes.where((r) => (r['points'] as List).isNotEmpty).map((r) => Marker(
              point: _ll((r['points'] as List).first as Map), width: 28, height: 28, alignment: Alignment.topCenter,
              child: _pin('🧭', r['is_mine'] == true ? const Color(0xFFF59E0B) : const Color(0xFFA855F7), 28, onTap: () => _sheet((c) => _RouteInfo(r: r))),
            )).toList()),
            if (_lagen['meet'] == true && _meets.isNotEmpty) _clusterLaag(_meets.where((m) => m['meet_lat'] != null && m['meet_lng'] != null).map((m) => Marker(
              point: _ll(m as Map, 'meet_lat', 'meet_lng'), width: 34, height: 34,
              child: _pin('🤝', AppColors.teal, 34, onTap: () => _sheet((c) => _MeetInfo(m: m))),
            )).toList(), AppColors.teal),
            if (_ik != null) CircleLayer(circles: [CircleMarker(point: _ik!, radius: 9, color: const Color(0xFF2563EB), borderColor: Colors.white, borderStrokeWidth: 3)]),
          ],
        ),

        // Bovenbalk: lagen + filters
        Positioned(top: 12, left: 12, right: 12, child: Row(children: [
          _knop('🗂️ ${st(context, 'layers')}', () => setState(() => _paneel = _paneel == 'layers' ? 'none' : 'layers'), key: const Key('btn-layers')),
          const SizedBox(width: 8),
          _knop('⚙️ ${st(context, 'filters')}', () => setState(() => _paneel = _paneel == 'filters' ? 'none' : 'filters'), key: const Key('btn-filters')),
        ])),
        if (_paneel == 'layers') Positioned(top: 68, left: 12, child: _paneelBox(Column(key: const Key('panel-layers'), mainAxisSize: MainAxisSize.min, children: [
          for (final l in <(String, String, String)>[
            ('water', 'lyrWater', '🏙️'), ('osm', 'lyrOsm', '🌉'), ('mine', 'lyrMine', '📍'), ('shared', 'lyrShared', '🟪'),
            ('routes', 'lyrRoutes', '🧭'), if (!_minder) ('meet', 'lyrMeet', '🤝'), ('chal', 'lyrChal', '🏆'),
          ])
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.teal,
              title: Text('${l.$3} ${st(context, l.$2)}', style: const TextStyle(fontSize: 14)),
              value: _lagen[l.$1] == true,
              onChanged: (_) => _toggleLaag(l.$1),
            ),
          if (_lagen['osm'] == true && _zoom < 14) Text(st(context, 'zoomIn'), style: const TextStyle(fontSize: 12, color: Color(0xFFB45309))),
        ]))),
        if (_paneel == 'filters') Positioned(top: 68, left: 12, child: _paneelBox(Column(key: const Key('panel-filters'), mainAxisSize: MainAxisSize.min, children: [
          _filterDd(st(context, 'city'), _stad, {'': st(context, 'allCities'), for (final c in _cities) '${c['city']}': '${c['city']}'}, _kiesStad),
          _filterDd(st(context, 'kind'), _kind, {'': st(context, 'allKinds'), ...Street.labels(_meta, 'spot_kinds').map((k, v) => MapEntry(k, '${Street.kindIcon[k] ?? ''} $v'))},
              (v) { setState(() => _kind = v); _laadSpots(); }),
          _filterDd(st(context, 'species'), _soort, {'': '—', for (final s in ((_meta?['species'] as List?) ?? const [])) '${s['id']}': '${s['name']}'},
              (v) { setState(() => _soort = v); _laadSpots(); }),
          _filterDd(st(context, 'month'), _maand, {'': st(context, 'allMonths'), for (var i = 1; i <= 12; i++) '$i': Street.maandNaam(context, i)},
              (v) { setState(() => _maand = v); _laadSpots(); _laadChal(); }),
        ]))),
        if (_osmPending > 0 && _lagen['osm'] == true && _zoom >= 14) Positioned(top: 68, left: 40, right: 40, child: _toast('⏳ ${st(context, 'osmLoading')}')),
        if (_melding.isNotEmpty) Positioned(top: 120, left: 40, right: 40, child: GestureDetector(onTap: () => setState(() => _melding = ''), child: _toast(_melding, warn: true))),

        // ODbL-bronvermelding (altijd zichtbaar)
        Positioned(right: 4, bottom: 4 + bottom + (_mode == 'route' ? 170 : (_mode == 'add' ? 64 : 116)), child: GestureDetector(
          onTap: () => launchUrl(Uri.parse(_osmCopyright), mode: LaunchMode.externalApplication),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            color: Colors.white.withValues(alpha: 0.85),
            child: Text('© OpenStreetMap (ODbL)', key: const Key('odbl'), style: const TextStyle(fontSize: 10, color: Color(0xFF334155))),
          ),
        )),

        // Onderbalk (duimbereik)
        Positioned(left: 8, right: 8, bottom: MediaQuery.of(context).padding.bottom + 8, child: _onderbalk()),
      ]),
    );
  }

  Widget _onderbalk() {
    if (_mode == 'add') {
      return Center(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text('👆 ${st(context, 'tapMap')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
          TextButton(onPressed: () => setState(() => _mode = 'view'), child: Text(st(context, 'cancel'), style: const TextStyle(color: Colors.white, decoration: TextDecoration.underline))),
        ]),
      ));
    }
    if (_mode == 'route') {
      return _RouteBar(
        pts: _routePts,
        minder: _minder,
        onUndo: () => setState(() { if (_routePts.isNotEmpty) _routePts.removeLast(); }),
        onCancel: () => setState(() { _mode = 'view'; _routePts.clear(); }),
        onSaved: () {
          setState(() { _mode = 'view'; _routePts.clear(); _lagen['routes'] = true; });
          streetSnack(context, st(context, 'routeSaved'));
          _laadRoutes();
        },
      );
    }
    return Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
      _knop('📍 ${st(context, 'whereAmI')}', _waarBenIk, key: const Key('btn-locate')),
      _knop('＋ ${st(context, 'addSpot')}', () => setState(() { _mode = 'add'; _paneel = 'none'; }), bg: AppColors.teal, fg: Colors.white, key: const Key('btn-add')),
      _knop('🧭 ${st(context, 'drawRoute')}', () { setState(() { _mode = 'route'; _routePts.clear(); _paneel = 'none'; }); _laadSpots(); }, key: const Key('btn-route')),
    ]);
  }

  Widget _knop(String t, VoidCallback on, {Color bg = Colors.white, Color fg = AppColors.navy, Key? key}) => Material(
        key: key,
        color: bg,
        elevation: 4,
        shape: const StadiumBorder(side: BorderSide(color: Color(0xFFE2E8F0))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: on,
          child: SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
              ]),
            ),
          ),
        ),
      );

  Widget _paneelBox(Widget child) => Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: (MediaQuery.of(context).size.width - 24).clamp(0, 330).toDouble(),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(child: child),
        ),
      );

  Widget _filterDd(String label, String value, Map<String, String> opties, void Function(String) on) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DropdownButtonFormField<String>(
          key: ValueKey('f-$label-${opties.length}-$value'),
          initialValue: opties.containsKey(value) ? value : '',
          isExpanded: true,
          decoration: streetInput(label),
          items: opties.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) => on(v ?? ''),
        ),
      );

  Widget _toast(String t, {bool warn = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: warn ? const Color(0xFFFFFBEB) : Colors.white.withValues(alpha: 0.95), borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)]),
        child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: warn ? const Color(0xFF92400E) : const Color(0xFF475569))),
      );
}

// ───────────────────────── Onderpaneel-inhoud ─────────────────────────

class _WaterInfo extends StatefulWidget {
  final Map w;
  const _WaterInfo({required this.w});
  @override
  State<_WaterInfo> createState() => _WaterInfoState();
}

class _WaterInfoState extends State<_WaterInfo> {
  Map? _p;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try { final r = await Api.get('/street/permit?water_id=${widget.w['id']}&lang=${stLang(context)}'); if (mounted) setState(() => _p = r as Map); } catch (_) {}
    });
  }
  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('🏙️ ${w['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy)),
      Text('${w['type_label']} · ${w['city']}', style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 8),
      _p != null ? PermitBox(p: _p!) : StatusBadge(status: '${w['permit_status']}', label: '${w['permit_label']}'),
    ]);
  }
}

class _OsmInfo extends StatefulWidget {
  final Map o;
  final Map<String, dynamic>? meta;
  const _OsmInfo({required this.o, this.meta});
  @override
  State<_OsmInfo> createState() => _OsmInfoState();
}

class _OsmInfoState extends State<_OsmInfo> {
  Map? _p;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try { final r = await Api.get('/street/permit?lat=${widget.o['lat']}&lng=${widget.o['lng']}&lang=${stLang(context)}'); if (mounted) setState(() => _p = r as Map); } catch (_) {}
    });
  }
  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final soort = Street.labels(widget.meta, 'osm_kinds')['${o['kind']}'] ?? '${o['kind']}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${Street.osmIcon[o['kind']] ?? ''} ${o['name'] ?? soort}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy)),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$soort · ', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        InkWell(
          onTap: () => launchUrl(Uri.parse('${o['osm'] ?? 'https://www.openstreetmap.org/copyright'}'), mode: LaunchMode.externalApplication),
          child: Text(st(context, 'osmSource'), style: const TextStyle(fontSize: 12, color: AppColors.teal, decoration: TextDecoration.underline)),
        ),
        const Text(' (ODbL)', style: TextStyle(fontSize: 12, color: Colors.black54)),
      ]),
      const SizedBox(height: 8),
      if (_p != null) PermitBox(p: _p!),
    ]);
  }
}

class _SpotInfo extends StatefulWidget {
  final Map s;
  final Map<String, dynamic>? meta;
  const _SpotInfo({required this.s, this.meta});
  @override
  State<_SpotInfo> createState() => _SpotInfoState();
}

class _SpotInfoState extends State<_SpotInfo> {
  Map? _d;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try { final r = await Api.get('/street/spots/${widget.s['id']}?lang=${stLang(context)}'); if (mounted) setState(() => _d = r as Map); } catch (_) {}
    });
  }
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final soort = s['kind'] != null ? (Street.labels(widget.meta, 'spot_kinds')['${s['kind']}'] ?? '') : '';
    final water = s['water'] is Map ? s['water'] as Map : const {};
    final aas = (_d?['best_lures'] as List?) ?? const [];
    final vangsten = (_d?['catches'] as List?) ?? const [];
    final kop = TextStyle(fontSize: 11, letterSpacing: 0.5, fontWeight: FontWeight.w600, color: Colors.black.withValues(alpha: 0.45));
    return Column(key: const Key('spot-info'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${Street.kindIcon[s['kind'] ?? 'overig'] ?? '📍'} ${s['name'] ?? st(context, 'spotVague')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy)),
      Text([
        if (soort.isNotEmpty) soort,
        if (water['name'] != null) '${water['name']}',
        if (s['user'] != null) '${st(context, 'by')} @${s['user']}',
        if (s['vague'] == true) st(context, 'vague'),
      ].join(' · '), style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 8),
      if (_d?['permit'] is Map) PermitBox(p: _d!['permit'] as Map),
      if (s['is_mine'] == true) ...[
        const SizedBox(height: 10),
        Text(st(context, 'bestLure').toUpperCase(), style: kop),
        if (aas.isEmpty) Text(st(context, 'noData'), style: const TextStyle(color: Colors.black45)),
        ...aas.take(3).map((l) => Text('🎣 ${l['kind_label']} ${l['label'] ?? ''} · ${l['catches']}×')),
        const SizedBox(height: 10),
        Text(st(context, 'yourCatches').toUpperCase(), style: kop),
        if (vangsten.isEmpty) Text(st(context, 'noData'), style: const TextStyle(color: Colors.black45)),
        ...vangsten.map((c) => Text('🐟 ${c['species'] ?? ''}${c['length_cm'] != null ? ' · ${Street.num1(c['length_cm'] as num)} cm' : ''} · ${Street.datum(context, c['caught_at']?.toString())}')),
      ],
    ]);
  }
}

class _RouteInfo extends StatelessWidget {
  final Map r;
  const _RouteInfo({required this.r});
  @override
  Widget build(BuildContext context) {
    final punten = (r['points'] as List?) ?? const [];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('🧭 ${r['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy)),
      Text('@${r['owner']} · ${punten.length} ${st(context, 'spots')}${r['distance_m'] != null ? ' · ${((r['distance_m'] as num) / 1000).toStringAsFixed(1)} km' : ''}'
          '${(r['hidden_points'] ?? 0) > 0 ? ' · ${r['hidden_points']} ${st(context, 'hiddenPts')}' : ''}', style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 6),
      ...punten.asMap().entries.map((e) => Text('${e.key + 1}. ${(e.value as Map)['name'] ?? st(context, 'spotVague')}')),
      if (r['is_mine'] != true) Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton.icon(
        onPressed: () => showReportSheet(context, type: 'street_route', targetId: r['id'] as int),
        icon: const Icon(Icons.flag_outlined, size: 16), label: Text(st(context, 'report')))),
    ]);
  }
}

class _MeetInfo extends StatelessWidget {
  final Map m;
  const _MeetInfo({required this.m});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('🤝 ${m['title']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy)),
        Text('${Street.datum(context, m['starts_at']?.toString(), tijd: true)} · ${m['meet_place']}', style: const TextStyle(color: Color(0xFF475569))),
        Text('${st(context, 'organizer')}: @${m['organizer']} · ${m['count']}/${m['max_people']} ${st(context, 'people')}', style: const TextStyle(color: Colors.black54)),
        TextButton(
          onPressed: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const StreetTogetherScreen())); },
          child: Text('${st(context, 'together')} →'),
        ),
      ]);
}

class _NieuweStek extends StatefulWidget {
  final double lat, lng;
  final Map<String, dynamic> meta;
  final bool minder;
  const _NieuweStek({required this.lat, required this.lng, required this.meta, required this.minder});
  @override
  State<_NieuweStek> createState() => _NieuweStekState();
}

class _NieuweStekState extends State<_NieuweStek> {
  final _naam = TextEditingController();
  String _kind = 'brug';
  late String _privacy = widget.minder ? 'friends' : 'public';
  String _prec = 'vaag';
  String _fout = '';
  bool _busy = false;

  @override
  void dispose() { _naam.dispose(); super.dispose(); }

  Future<void> _opslaan() async {
    setState(() { _busy = true; _fout = ''; });
    final soorten = Street.labels(widget.meta, 'spot_kinds');
    try {
      await Api.post('/street/spots', {
        'name': _naam.text.trim().isEmpty ? (soorten[_kind] ?? _kind) : _naam.text.trim(),
        'latitude': widget.lat, 'longitude': widget.lng, 'kind': _kind, 'privacy': _privacy, 'share_precision': _prec,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final soorten = Street.labels(widget.meta, 'spot_kinds');
    final m = widget.minder;
    return Column(key: const Key('new-spot'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('＋ ${st(context, 'addSpot')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy)),
      const SizedBox(height: 10),
      TextField(controller: _naam, maxLength: 120, decoration: streetInput(st(context, 'name')).copyWith(counterText: '')),
      const SizedBox(height: 10),
      Text(st(context, 'kind'), style: const TextStyle(fontSize: 12, color: Colors.black54)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: soorten.entries.map((e) => ChoiceChip(
        label: Text('${Street.kindIcon[e.key] ?? ''} ${e.value}'),
        selected: _kind == e.key,
        showCheckmark: false,
        selectedColor: AppColors.navy,
        labelStyle: TextStyle(color: _kind == e.key ? Colors.white : const Color(0xFF334155)),
        onSelected: (_) => setState(() => _kind = e.key),
      )).toList()),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        initialValue: _privacy,
        isExpanded: true,
        decoration: streetInput(st(context, 'privacy')),
        items: [
          if (!m) DropdownMenuItem(value: 'public', child: Text(st(context, 'p_public'))),
          DropdownMenuItem(value: 'friends', child: Text(st(context, 'p_friends'))),
          DropdownMenuItem(value: 'private', child: Text(st(context, 'p_private'))),
        ],
        onChanged: (v) => setState(() => _privacy = v ?? _privacy),
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        initialValue: _prec,
        isExpanded: true,
        decoration: streetInput(st(context, 'precision')),
        items: [
          DropdownMenuItem(value: 'vaag', child: Text(st(context, 'vague'))),
          if (!m) DropdownMenuItem(value: 'precies', child: Text(st(context, 'exact'))),
        ],
        onChanged: m ? null : (v) => setState(() => _prec = v ?? _prec),
      ),
      const SizedBox(height: 6),
      Text(m ? st(context, 'minorNote') : st(context, 'vagueNote'), style: const TextStyle(fontSize: 11, color: Colors.black45)),
      if (_fout.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_fout, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 10),
      ElevatedButton(key: const Key('save-spot'), style: streetBtn(AppColors.teal), onPressed: _busy ? null : _opslaan, child: Text(st(context, 'save'))),
    ]);
  }
}

class _RouteBar extends StatefulWidget {
  final List<Map> pts;
  final bool minder;
  final VoidCallback onUndo, onCancel, onSaved;
  const _RouteBar({required this.pts, required this.minder, required this.onUndo, required this.onCancel, required this.onSaved});
  @override
  State<_RouteBar> createState() => _RouteBarState();
}

class _RouteBarState extends State<_RouteBar> {
  final _naam = TextEditingController();
  String _privacy = 'private';
  String _fout = '';

  @override
  void dispose() { _naam.dispose(); super.dispose(); }

  Future<void> _opslaan() async {
    setState(() => _fout = '');
    try {
      await Api.post('/street/routes', {
        'name': _naam.text.trim().isEmpty ? st(context, 'routes') : _naam.text.trim(),
        'spot_ids': widget.pts.map((p) => p['id']).toList(), 'privacy': _privacy,
      });
      widget.onSaved();
    } catch (e) {
      if (mounted) setState(() => _fout = Street.fout(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.pts.length;
    return Material(
      key: const Key('route-bar'),
      elevation: 8,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('🧭 ${st(context, 'tapSpots')} ($n)', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.navy)),
          if (n > 1) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: _naam, decoration: streetInput(st(context, 'name')))),
              const SizedBox(width: 8),
              Expanded(child: DropdownButtonFormField<String>(
                initialValue: _privacy,
                isExpanded: true,
                decoration: streetInput(st(context, 'privacy')),
                items: [
                  DropdownMenuItem(value: 'private', child: Text(st(context, 'p_private'))),
                  DropdownMenuItem(value: 'friends', child: Text(st(context, 'p_friends'))),
                  if (!widget.minder) DropdownMenuItem(value: 'public', child: Text(st(context, 'p_public'))),
                ],
                onChanged: (v) => setState(() => _privacy = v ?? _privacy),
              )),
            ]),
          ],
          if (_fout.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_fout, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: widget.onCancel, child: Text(st(context, 'cancel')))),
            if (n > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: OutlinedButton(onPressed: widget.onUndo, child: const Text('↶'))),
            if (n == 0) const SizedBox(width: 8),
            Expanded(child: ElevatedButton(
              key: const Key('save-route'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
              onPressed: n < 2 ? null : _opslaan,
              child: Text(st(context, 'saveRoute'), overflow: TextOverflow.ellipsis),
            )),
          ]),
        ]),
      ),
    );
  }
}
