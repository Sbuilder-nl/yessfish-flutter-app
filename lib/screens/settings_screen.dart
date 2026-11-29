import 'package:flutter/material.dart';
import '../core/rondleiding.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/auth.dart';
import '../core/api.dart';
import '../core/units.dart';
import '../core/config.dart';
import '../core/leeftijd_i18n.dart';
import '../core/i18n.dart';
import '../core/disciplines_i18n.dart';
import '../core/parental_i18n.dart';
import '../core/street_i18n.dart';
import 'disciplines_screen.dart';
import 'parental_screen.dart';
import 'wachtwoord_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map _s = {};
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try { final r = await Api.get('/profile/settings'); setState(() { _s = r; _loading = false; }); }
    catch (_) { setState(() => _loading = false); }
  }
  Future<void> _setUnit(String? v) async {
    if (v == null) return;
    setState(() => _s['weight_unit'] = v);
    Units.unit = v;
    try { await Api.put('/profile/settings', {'weight_unit': v}); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : context.tr('common.error')))); }
  }

  Future<void> _setZichtbaarheid(String? v) async {
    if (v == null) return;
    final vorige = _s['profile_visibility'];
    setState(() => _s['profile_visibility'] = v);
    try {
      await Api.put('/profile/settings', {'profile_visibility': v});
    } catch (e) {
      if (!mounted) return;
      setState(() => _s['profile_visibility'] = vorige);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : context.tr('common.error'))));
    }
  }

  Future<void> _set(String key, bool v) async {
    setState(() => _s[key] = v);
    try { await Api.put('/profile/settings', {key: v}); }
    catch (e) { if (mounted) setState(() => _s[key] = !v); if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : context.tr('common.error')))); }
  }

  Future<void> _deleteAccount() async {
    final pw = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(context.tr('settings.delete_title')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(context.tr('settings.delete_body')),
        const SizedBox(height: 12),
        TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: context.tr('settings.delete_password'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('settings.cancel'))),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('settings.delete'))),
      ],
    ));
    if (ok != true) return;
    try {
      await Api.delete('/account', {'password': pw.text, 'confirm': true});
      if (!mounted) return;
      final nav = Navigator.of(context);
      await context.read<AuthState>().logout();
      nav.popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings.title'))),
      body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16) + EdgeInsets.only(bottom: 16 + MediaQuery.of(context).padding.bottom), children: [
        TourAnker(id: 'set-taal', child: Card(child: ListTile(
          leading: const Icon(Icons.language, color: AppColors.teal),
          title: Text(context.tr('settings.language')),
          trailing: DropdownButton<String>(
            value: context.watch<I18n>().locale,
            underline: const SizedBox.shrink(),
            items: I18n.languages.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) { if (v != null) context.read<I18n>().setLocale(v); },
          ),
        ))),
        const SizedBox(height: 12),
        Card(child: ListTile(
          leading: const Icon(Icons.scale, color: AppColors.teal),
          title: Text(context.tr('settings.weight_unit')),
          trailing: DropdownButton<String>(
            value: (_s['weight_unit'] == 'lb') ? 'lb' : 'kg',
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 'kg', child: Text('kg')),
              DropdownMenuItem(value: 'lb', child: Text('lb (pounds)')),
            ],
            onChanged: _setUnit,
          ),
        )),
        const SizedBox(height: 12),
        Card(child: ListTile(
          leading: const Icon(Icons.style_outlined, color: AppColors.teal),
          title: Text(dui(context, 'title')),
          subtitle: Text(dui(context, 'hint')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DisciplinesScreen())),
        )),
        const SizedBox(height: 12),
        Card(child: ListTile(
          leading: const Icon(Icons.family_restroom, color: AppColors.teal),
          title: Text(pt(context, 'title')),
          subtitle: Text(pt(context, 'intro'), maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentalScreen())),
        )),
        const SizedBox(height: 12),
        TourAnker(id: 'set-meldingen', child: Card(child: Column(children: [
          SwitchListTile(activeThumbColor: AppColors.teal, title: Text(context.tr('settings.email_notifications')),
            value: _s['email_notifications'] != false, onChanged: (v) => _set('email_notifications', v)),
          SwitchListTile(activeThumbColor: AppColors.teal, title: Text(context.tr('settings.share_catches')),
            subtitle: Text(context.tr('settings.share_catches_sub')),
            value: _s['share_catches_community'] != false, onChanged: (v) => _set('share_catches_community', v)),
          // Vangst van de week (21-10-2026): alleen tonen als de API het veld meestuurt, zodat de
          // schakelaar niet zichtbaar is (en niets opslaat) zolang de server het nog niet kent.
          // 31-10-2026: wie mag je een privébericht sturen (alleen als de API het veld kent).
          if (_s.containsKey('allow_messages'))
            ListTile(
              title: Text(lft(context, 'dm_title')),
              trailing: DropdownButton<String>(
                value: const ['everyone', 'friends', 'none'].contains('${_s['allow_messages']}') ? '${_s['allow_messages']}' : 'everyone',
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem(value: 'everyone', child: Text(lft(context, 'dm_everyone'))),
                  DropdownMenuItem(value: 'friends', child: Text(lft(context, 'dm_friends'))),
                  DropdownMenuItem(value: 'none', child: Text(lft(context, 'dm_none'))),
                ],
                onChanged: (v) async {
                  if (v == null) return;
                  final vorige = _s['allow_messages'];
                  setState(() => _s['allow_messages'] = v);
                  try {
                    await Api.put('/profile/settings', {'allow_messages': v});
                    final s = await Api.get('/profile/settings'); // 13-15: server maakt van 'everyone' 'friends'
                    if (mounted && s is Map) setState(() => _s['allow_messages'] = s['allow_messages']);
                  } catch (_) {
                    if (mounted) setState(() => _s['allow_messages'] = vorige);
                  }
                },
              ),
            ),
          if (_s.containsKey('allow_catch_of_week'))
            SwitchListTile(activeThumbColor: AppColors.teal, title: Text(context.tr('settings.catch_of_week')),
              subtitle: Text(context.tr('settings.catch_of_week_sub'), style: const TextStyle(fontSize: 12)),
              value: _s['allow_catch_of_week'] != false, onChanged: (v) => _set('allow_catch_of_week', v)),
          // 29-11-2026 Streetfishing: opt-out openbare stadsbaars-ranglijst (zelfde schakelaar als het web).
          if (_s.containsKey('allow_street_challenge'))
            SwitchListTile(key: const Key('set-street-challenge'), activeThumbColor: AppColors.teal, title: Text(st(context, 'chalSetT')),
              subtitle: Text(st(context, 'chalSetD'), style: const TextStyle(fontSize: 12)),
              value: _s['allow_street_challenge'] != false, onChanged: (v) => _set('allow_street_challenge', v)),
          // Deze drie stonden alleen op het web. Pushmeldingen niet kunnen uitzetten in de app
          // terwijl het op de site wel kan, was de vreemdste van de drie (20-09-2026).
          SwitchListTile(activeThumbColor: AppColors.teal, title: Text(context.tr('settings.push_notif')),
            value: _s['push_notifications'] != false, onChanged: (v) => _set('push_notifications', v)),
          SwitchListTile(activeThumbColor: AppColors.teal, title: Text(context.tr('settings.auto_translate')),
            subtitle: Text(context.tr('settings.auto_translate_desc'), style: const TextStyle(fontSize: 12)),
            value: _s['auto_translate'] == true, onChanged: (v) => _set('auto_translate', v)),
        ]))),
        const SizedBox(height: 12),
        Card(child: ListTile(
          key: const Key('instellingen-wachtwoord'),
          leading: const Icon(Icons.key_outlined, color: AppColors.teal),
          title: Text(wwT(context, 'titel')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WachtwoordScreen())),
        )),
        const SizedBox(height: 12),
        TourAnker(id: 'set-privacy', child: Card(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.shield_outlined, size: 17, color: AppColors.teal),
              const SizedBox(width: 6),
              Text(context.tr('settings.privacy'), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
            ]),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: const ['public', 'friends_only', 'private'].contains('${_s['profile_visibility']}')
                  ? '${_s['profile_visibility']}' : 'public',
              decoration: InputDecoration(isDense: true, labelText: context.tr('settings.visibility'), border: const OutlineInputBorder()),
              items: [
                DropdownMenuItem(value: 'public', child: Text(context.tr('vis.public'))),
                DropdownMenuItem(value: 'friends_only', child: Text(context.tr('vis.friends'))),
                DropdownMenuItem(value: 'private', child: Text(context.tr('vis.private'))),
              ],
              onChanged: (v) => _setZichtbaarheid(v),
            ),
          ]),
        ))),
        const SizedBox(height: 16),
        Card(child: ListTile(
          leading: const Icon(Icons.gavel_outlined, color: AppColors.teal),
          title: Text(context.tr('settings.huisregels')),
          trailing: const Icon(Icons.open_in_new, size: 18),
          onTap: () => launchUrl(Uri.parse('https://yessfish.com/huisregels'), mode: LaunchMode.externalApplication),
        )),
        const SizedBox(height: 8),
        Card(child: ListTile(
          leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.teal),
          title: Text(context.tr('priv.title')),
          trailing: const Icon(Icons.open_in_new, size: 18),
          onTap: () => launchUrl(Uri.parse('https://yessfish.com/privacy'), mode: LaunchMode.externalApplication),
        )),
        const SizedBox(height: 8),
        TourAnker(id: 'set-account', child: Card(child: ListTile(leading: const Icon(Icons.logout), title: Text(context.tr('settings.logout')),
          onTap: () async { final nav = Navigator.of(context); await context.read<AuthState>().logout(); nav.popUntil((r) => r.isFirst); }))),
        const SizedBox(height: 8),
        Card(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFFECDD3))),
          child: ListTile(leading: const Icon(Icons.delete_forever, color: AppColors.danger),
            title: Text(context.tr('settings.delete_account'), style: const TextStyle(color: AppColors.danger)), onTap: _deleteAccount)),
        const SizedBox(height: 20),
        Center(child: Text('YessFish · ${context.tr('settings.version')} ${Config.appVersion}', style: const TextStyle(color: Colors.black38, fontSize: 12))),
      ]),
    );
  }
}
