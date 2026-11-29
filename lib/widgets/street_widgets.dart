import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config.dart';
import '../core/street.dart';
import '../core/street_i18n.dart';

/// Gedeelde bouwstenen voor de streetfishing-schermen (zelfde opbouw als web components/street/RuleCard.tsx).

class StatusBadge extends StatelessWidget {
  final String status;
  final String label;
  const StatusBadge({super.key, required this.status, required this.label});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: Street.statusBg[status] ?? Street.statusBg['onbekend'], borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Street.statusFg[status] ?? Street.statusFg['onbekend'])),
      );
}

/// Eén regel met samenvatting + bron + gecontroleerd-datum.
class RuleItem extends StatelessWidget {
  final Map r;
  const RuleItem({super.key, required this.r});
  @override
  Widget build(BuildContext context) {
    final url = r['source_url']?.toString();
    final naam = (r['source_name'] ?? url ?? '—').toString();
    final checked = r['checked_at']?.toString();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${r['summary'] ?? ''}', style: const TextStyle(fontSize: 14, color: Color(0xFF334155), height: 1.3)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${st(context, 'source')}: ', style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (url != null && url.isNotEmpty)
            InkWell(
              onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
              child: Text(naam, style: const TextStyle(fontSize: 12, color: AppColors.teal, decoration: TextDecoration.underline)),
            )
          else
            Text(naam, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (checked != null && checked.isNotEmpty)
            Text(' · ${st(context, 'checked')} ${Street.datum(context, checked)}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ]),
    );
  }
}

/// Oordeel "mag ik hier vissen" met status, havenwaarschuwing, regels met bron en disclaimer.
class PermitBox extends StatelessWidget {
  final Map p;
  const PermitBox({super.key, required this.p});
  @override
  Widget build(BuildContext context) {
    final rules = (p['rules'] as List?) ?? const [];
    final water = p['water'] is Map ? p['water'] as Map : null;
    final status = (p['status'] ?? 'onbekend').toString();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        StatusBadge(status: status, label: (p['label'] ?? status).toString()),
        if (water?['name'] != null) Text('${water!['name']}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
        if (p['city'] != null) Text('· ${p['city']}', style: const TextStyle(fontSize: 12, color: Colors.black45)),
      ]),
      if (p['harbour_note'] != null) ...[
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10)),
          child: Text('⚓ ${p['harbour_note']}', style: const TextStyle(fontSize: 12, color: Color(0xFF9A3412))),
        ),
      ],
      const SizedBox(height: 8),
      if (rules.isEmpty && status == 'onbekend') Text(st(context, 'noRules'), style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ...rules.map((r) => RuleItem(r: r as Map)),
      if (p['disclaimer'] != null) Text('${p['disclaimer']}', style: const TextStyle(fontSize: 11, color: Colors.black38)),
    ]);
  }
}

/// Witte kaart zoals op het web (.card).
class StreetCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const StreetCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: child,
      );
}

class StreetTitle extends StatelessWidget {
  final String text;
  const StreetTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
      );
}

class StreetMini extends StatelessWidget {
  final String label;
  final String value;
  const StreetMini(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: 0.5, color: Colors.black45)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        ]),
      );
}

/// Lijst-padding mét navigatiebalk-inset (ui-check-afspraak 20-08-2026).
EdgeInsets streetListPadding(BuildContext c) => EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).padding.bottom);

InputDecoration streetInput(String label) => InputDecoration(
      labelText: label,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );

ButtonStyle streetBtn(Color bg, {Color fg = Colors.white}) => ElevatedButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );

void streetSnack(BuildContext c, String msg) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(msg)));
}
