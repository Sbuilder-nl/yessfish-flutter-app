import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'api.dart';
import 'auth.dart';
import 'street_i18n.dart';

/// Streetfishing 2.0 in de app (29-11-2026). Zelfde endpoints als het web (/api/street/*), labels uit
/// /street/meta zodat web en app precies dezelfde woorden gebruiken.
class Street {
  static final Map<String, Map<String, dynamic>> _meta = {};
  static List<Map<String, dynamic>>? _cities;

  /// Teksten/opties (stek-soorten, aas-soorten, statussen, typen, soorten) in de gevraagde taal.
  static Future<Map<String, dynamic>> meta(String lang) async {
    final m = _meta[lang];
    if (m != null) return m;
    final r = Map<String, dynamic>.from(await Api.get('/street/meta?lang=$lang') as Map);
    _meta[lang] = r;
    return r;
  }

  static Future<List<Map<String, dynamic>>> cities({String q = ''}) async {
    if (q.isEmpty && _cities != null) return _cities!;
    final r = await Api.get('/street/cities${q.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(q)}'}') as Map;
    final l = ((r['cities'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (q.isEmpty) _cities = l;
    return l;
  }

  static Map<String, String> labels(Map<String, dynamic>? meta, String key) {
    final m = meta?[key];
    if (m is Map) return m.map((k, v) => MapEntry('$k', '$v'));
    return {};
  }

  /// Jonger dan 18 of onbekend: zelfde regels als het web (geen openbare/precieze stekken, geen openbare rondes,
  /// geen samen vissen). De API dwingt dit ook af; de app laat de opties gewoon niet zien.
  static bool minder(BuildContext c) {
    try {
      final u = Provider.of<AuthState>(c, listen: false).user;
      return u != null && u.ageStatus != 'adult';
    } catch (_) {
      return false;
    }
  }

  static String fout(BuildContext c, Object e) => e is ApiException && e.data is Map && e.data['message'] != null
      ? e.data['message'].toString()
      : st(c, 'error');

  static String maandNaam(BuildContext c, int month, {bool lang = true, int? year}) {
    try {
      final d = DateTime(year ?? 2026, month, 1);
      return DateFormat(lang ? (year != null ? 'MMMM y' : 'MMMM') : 'MMM', stLang(c)).format(d);
    } catch (_) {
      return '$month';
    }
  }

  /// De API (app-tijdzone UTC) geeft tijden als "2026-11-30 09:00:00" zonder zone: dat is UTC. Zonder deze
  /// omzetting toont een NL-toestel een afspraak een uur te vroeg. Alleen een datum ("2026-11-29") blijft een datum.
  static DateTime? apiTijd(String? s) {
    if (s == null || s.isEmpty) return null;
    var v = s.trim();
    final heeftTijd = RegExp(r'^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}').hasMatch(v);
    final heeftZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(v);
    if (heeftTijd && !heeftZone) v = '${v.replaceFirst(' ', 'T')}Z';
    final d = DateTime.tryParse(v);
    return heeftTijd ? d?.toLocal() : d;
  }

  static String datum(BuildContext c, String? iso, {bool tijd = false}) {
    if (iso == null) return '';
    final d = apiTijd(iso);
    if (d == null) return iso;
    try {
      return DateFormat(tijd ? 'EEE d MMM, HH:mm' : 'd MMM y', stLang(c)).format(d);
    } catch (_) {
      return '${d.day}-${d.month}-${d.year}${tijd ? ' ${d.hour}:${d.minute.toString().padLeft(2, '0')}' : ''}';
    }
  }

  static String num1(num v) {
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  static const kindIcon = {
    'brug': '🌉', 'kade': '🧱', 'sluis': '🚪', 'instroom': '💧', 'gemaal': '⚙️',
    'havenmond': '⚓', 'damwand': '🪵', 'steiger': '🛶', 'overig': '📍',
  };
  static const osmIcon = {'brug': '🌉', 'sluis': '🚪', 'stuw': '〰️', 'gemaal': '⚙️', 'haven': '⚓'};
  static const statusRing = {
    'vispas': Color(0xFF16A34A), 'club': Color(0xFFD97706), 'verboden': Color(0xFFDC2626),
    'check_ter_plekke': Color(0xFFEA580C), 'onbekend': Color(0xFF64748B),
  };
  static const statusBg = {
    'vispas': Color(0xFFD1FAE5), 'club': Color(0xFFFEF3C7), 'verboden': Color(0xFFFEE2E2),
    'check_ter_plekke': Color(0xFFFFEDD5), 'onbekend': Color(0xFFE2E8F0),
  };
  static const statusFg = {
    'vispas': Color(0xFF065F46), 'club': Color(0xFF92400E), 'verboden': Color(0xFF991B1B),
    'check_ter_plekke': Color(0xFF9A3412), 'onbekend': Color(0xFF334155),
  };
  static const raster = 0.004; // vage stek = vakje van 0,004° (± 400 m)
}
