import "package:yessfish/widgets/dobber_text.dart";
import '../core/street_i18n.dart';
import 'street_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/auth.dart';
import '../core/config.dart';
import '../core/api.dart';
import '../core/units.dart';
import '../core/realtime_service.dart';
import '../core/i18n.dart';
import '../widgets/avatar.dart';
import 'licenses_screen.dart';
import 'handleiding_screen.dart';
import 'leaderboard_screen.dart';
import 'toplist_screen.dart';
import 'clubs_screen.dart';
import 'friends_screen.dart';
import 'species_screen.dart';
import 'weather_screen.dart';
import 'messages_screen.dart';
import 'notifications_screen.dart';
import 'map_screen.dart';
import 'edit_profile_screen.dart';
import 'tournaments_screen.dart';
import 'albums_screen.dart';
import 'tackle_screen.dart';
import 'identify_screen.dart';
import 'vis_ai_screen.dart';
import '../core/app_config.dart';
import 'moderation_screen.dart';
import 'settings_screen.dart';
import 'mijn_data_screen.dart';
import 'sterren_screen.dart';
import 'discipline_dashboards_screen.dart';
import 'vistijl_tools_screen.dart';
import '../core/vistijl_tools_i18n.dart';
import '../core/disciplines_i18n.dart';
import '../core/gids_i18n.dart';
import 'gids_screen.dart';
import 'wedstrijd_screen.dart';
import 'winacties_screen.dart';
import 'fotograaf_portaal_screen.dart';
import '../core/fotograaf_i18n.dart';
import 'schone_stek_screen.dart';
import '../core/rondleiding.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int? _bobbers; // AI-dobbers-saldo (⭐) — zichtbaar in de kop, tik = Mijn data

  Future<void> _loadBobbers() async {
    try { final c = await Api.get('/coins'); if (c is Map && mounted) setState(() => _bobbers = (c['ai_points'] as num?)?.toInt()); } catch (_) {}
  }

  Map? _stats;
  // Partner (winkel/vereniging/fotograaf…) waar dit lid lid van is → menu toont 'Mijn partnerpaneel · naam'
  // in plaats van 'Partner worden' (06-10-2026, zelfde als het menu op de site).
  Map? _mijnPartner;
  Future<void> _loadPartner() async {
    try {
      final r = await Api.get('/partner/mine');
      final l = (r is Map && r['data'] is List) ? r['data'] as List : const [];
      if (mounted) setState(() => _mijnPartner = l.isEmpty ? null : Map.from(l.first));
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _loadBobbers();
    _loadPartner();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<RealtimeService>().refreshCounts());
    _loadStats();
  }

  Future<void> _loadStats() async {
    try { final r = await Api.get('/profile/stats'); if (mounted) setState(() => _stats = r is Map ? r : null); } catch (_) {}
  }

  Widget _statsCard() {
    final s = _stats;
    if (s == null) return const SizedBox.shrink();
    Widget pill(IconData ic, String val, String lbl) => Expanded(child: Column(children: [
      Icon(ic, color: AppColors.teal, size: 20), const SizedBox(height: 4),
      Text(val, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppColors.navy)),
      Text(lbl, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)),
    ]));
    final big = s['biggest'];
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(children: [
        Row(children: [
          pill(Icons.set_meal, '${s['catches'] ?? 0}', context.tr('stats.catches')),
          pill(Icons.calendar_month, '${s['this_month'] ?? 0}', context.tr('stats.this_month')),
          pill(Icons.menu_book_outlined, '${s['species'] ?? 0}', context.tr('stats.species')),
        ]),
        if (big != null && big['weight_kg'] != null) ...[
          const Divider(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.emoji_events, color: Color(0xFFD4A017), size: 18), const SizedBox(width: 6),
            Text('${context.tr('stats.biggest')}: ', style: const TextStyle(color: Colors.black54)),
            Flexible(child: Text('${big['species'] ?? ''} \u00b7 ${Units.weight(big['weight_kg'])}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy))),
          ]),
        ],
      ]),
    );
  }

  void _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) context.read<RealtimeService>().refreshCounts();
  }

  /// [anker] geeft de rondleiding een handvat om deze tegel aan te wijzen — hetzelfde idee als
  /// `data-tour="..."` op het web (Richard 19-09-2026).
  Widget _tile(IconData ic, String label, Widget screen, {int badge = 0, String? anker}) {
    final tegel = _tileInhoud(ic, label, screen, badge: badge);
    return anker == null ? tegel : TourAnker(id: anker, child: tegel);
  }

  Widget _tileInhoud(IconData ic, String label, Widget screen, {int badge = 0}) => InkWell(
    onTap: () => _open(screen),
    borderRadius: BorderRadius.circular(14),
    child: Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(clipBehavior: Clip.none, children: [
          Icon(ic, color: AppColors.teal, size: 26),
          if (badge > 0) Positioned(right: -8, top: -6, child: Container(
            padding: const EdgeInsets.all(4), constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
            decoration: const BoxDecoration(color: Color(0xFFFF5A5A), shape: BoxShape.circle),
            child: Text(badge > 9 ? '9+' : '$badge', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)))),
        ]),
        const SizedBox(height: 7),
        Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5, height: 1.1, color: Color(0xFF334155), fontWeight: FontWeight.w500)),
      ]),
    ),
  );

  /// Tegel die een websitepagina opent in de app-browser.
  Widget _webTile(IconData ic, String label, String pad) => InkWell(
    onTap: () => openWebPagina(pad),
    borderRadius: BorderRadius.circular(14),
    child: Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(ic, color: AppColors.teal, size: 26),
        const SizedBox(height: 7),
        Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5, height: 1.1, color: Color(0xFF334155), fontWeight: FontWeight.w500)),
      ]),
    ),
  );

  /// De rondleiding nog eens doen. Staat bewust in het menu en niet alleen bij de eerste keer:
  /// een lid moet hem altijd terug kunnen kijken (Richard 19-09-2026).
  Widget _rondleidingTegel() => TourAnker(id: 'menu-rondleiding', child: InkWell(
    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HandleidingScreen())),
    borderRadius: BorderRadius.circular(14),
    child: Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.explore_outlined, color: AppColors.teal, size: 26),
        const SizedBox(height: 7),
        Text(_rt(const {'nl': 'Handleiding', 'en': 'Guide', 'de': 'Anleitung', 'fr': 'Guide', 'es': 'Guía', 'pl': 'Przewodnik'}),
          textAlign: TextAlign.center, maxLines: 2,
          style: const TextStyle(fontSize: 11.5, height: 1.1, color: Color(0xFF334155), fontWeight: FontWeight.w500)),
      ]),
    ),
  ));

  String _rt(Map<String, String> m) { final l = context.read<I18n>().locale; return m[l] ?? m['en'] ?? m['nl'] ?? ''; }

  Widget _section(String title, List<Widget> tiles) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Padding(padding: const EdgeInsets.fromLTRB(2, 18, 0, 8), child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.navy))),
    GridView.count(crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.92, children: tiles),
  ]);

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthState>().user;
    final rt = context.watch<RealtimeService>();
    // Bewust géén ListView: die bouwt alleen wat in beeld staat, en dan bestaan de tegels
    // verderop nog niet. De rondleiding kon ze daardoor niet vinden en sloeg die stappen stil
    // over (20-09-2026). Het zijn een stuk of dertig tegeltjes met iconen — die mogen in één
    // keer gebouwd worden.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16) + EdgeInsets.only(bottom: 16 + MediaQuery.of(context).padding.bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      Center(child: Avatar(name: u?.username, src: u?.avatarPath, size: 84)),
      const SizedBox(height: 10),
      Center(child: Text(u?.firstName ?? u?.username ?? '', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: AppColors.navy))),
      Center(child: Text('@${u?.username ?? ''}', style: const TextStyle(color: Colors.black54))),
      if (_bobbers != null) Padding(padding: const EdgeInsets.only(top: 8), child: Center(child: InkWell(
        onTap: () async { await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SterrenScreen())); if (mounted) _loadBobbers(); },
        borderRadius: BorderRadius.circular(20),
        child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: const Color(0xFFFFF7E0), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFF0DFA8))),
          child: DobberText('⭐ $_bobbers ${mdt(context, 'stars')}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF8a6d1f))))))),
      const SizedBox(height: 12),
      Center(child: OutlinedButton.icon(onPressed: () => _open(const EditProfileScreen()), icon: const Icon(Icons.edit, size: 16), label: Text(context.tr('p.edit')))),
      _statsCard(),
      TourAnker(id: 'menu-inhoud', child: _section(context.tr('sec.social'), [
        _tile(Icons.notifications_outlined, context.tr('p.notifications'), const NotificationsScreen(), badge: rt.unread),
        _tile(Icons.chat_bubble_outline, context.tr('p.messages'), const MessagesScreen(), badge: rt.messagesUnread, anker: 'menu-berichten'),
        _tile(Icons.people_outline, context.tr('p.friends'), const FriendsScreen(), badge: rt.pendingFriends),
        _tile(Icons.emoji_events_outlined, context.tr('p.leaderboard'), const LeaderboardScreen()),
        _tile(Icons.leaderboard_outlined, context.tr('toplist.title'), const ToplistScreen()),
        _tile(Icons.groups_outlined, context.tr('nav.clubs'), const ClubsScreen()),
      ])),
      _section(context.tr('sec.fishing'), [
        _tile(Icons.style_outlined, dui(context, 'title'), const DisciplineDashboardsScreen()),
        _tile(Icons.handyman_outlined, vtt(context, 'title'), const VistijlToolsScreen()),
        _tile(Icons.location_city_outlined, st(context, 'menuTile'), const StreetHomeScreen()),
        _tile(Icons.photo_album_outlined, context.tr('p.albums'), const AlbumsScreen(), anker: 'menu-albums'),
        _tile(Icons.phishing, context.tr('p.tackle'), const TackleScreen(), anker: 'menu-uitrusting'),
        _tile(Icons.military_tech_outlined, context.tr('p.tournaments'), const TournamentsScreen(), anker: 'menu-wedstrijden'),
        _tile(Icons.emoji_events_outlined, _rt(const {'nl': 'Wedstrijd', 'en': 'Contest', 'de': 'Wettbewerb', 'fr': 'Concours', 'es': 'Concurso', 'pl': 'Konkurs'}), const WedstrijdScreen(), anker: 'menu-wedstrijd'),
        _tile(Icons.cleaning_services_outlined, _rt(const {'nl': 'Schone stek', 'en': 'Clean spot', 'de': 'Saubere Stelle', 'fr': 'Spot propre', 'es': 'Sitio limpio', 'pl': 'Czyste stanowisko'}), const SchoneStekScreen(), anker: 'menu-schone-stek'),
        _tile(Icons.map_outlined, context.tr('p.map'), const MapScreen()),
      ]),
      _section(context.tr('sec.tools'), [
        _tile(Icons.auto_awesome, context.tr('p.identify'), const IdentifyScreen(), anker: 'menu-herkennen'),
        if (AppConfig.aiVisible) _tile(Icons.smart_toy_outlined, visAiLabel(context), const VisAiScreen()),
        _tile(Icons.menu_book_outlined, context.tr('p.species'), const SpeciesScreen(), anker: 'menu-soorten'),
        _tile(Icons.cloud_outlined, context.tr('p.weather'), const WeatherScreen()),
        _tile(Icons.badge_outlined, context.tr('p.docs'), const LicensesScreen(), anker: 'menu-documenten'),
        _tile(Icons.upload_file_outlined, mdt(context, 'title'), const MijnDataScreen(), anker: 'menu-mijndata'),
      ]),
      _section(gt(context, 'sec_gids'), [
        _tile(Icons.anchor, gt(context, 'clubs'), const GidsScreen(startTab: 0), anker: 'menu-gids'),
        _tile(Icons.storefront_outlined, gt(context, 'shops'), const GidsScreen(startTab: 1)),
        _tile(Icons.confirmation_number_outlined, gt(context, 'p_betaalwater'), const GidsScreen(startTab: 2)),
        _tile(Icons.sailing_outlined, gt(context, 'marinas'), const GidsScreen(startTab: 3)),
        _tile(Icons.card_giftcard_outlined, _rt(const {'nl': 'Winacties', 'en': 'Giveaways', 'de': 'Gewinnspiele', 'fr': 'Jeux-concours', 'es': 'Sorteos', 'pl': 'Konkursy'}), const WinactiesScreen(), anker: 'menu-winacties'),
      ]),
      _section(gt(context, 'sec_partners'), [
        if (_mijnPartner == null) _webTile(Icons.handshake_outlined, gt(context, 'partner'), '/partner')
        else if (_mijnPartner!['type'] == 'photographer') _tile(Icons.photo_camera_outlined, ft(context, 'nav_my_partner'),
          FotograafPortaalScreen(partnerId: _mijnPartner!['id'] as int, naam: '${_mijnPartner!['name']}', slug: _mijnPartner!['slug']?.toString(), status: '${_mijnPartner!['status']}'))
        else _webTile(Icons.storefront_outlined, ft(context, 'nav_my_partner'), '/partner'),
        _webTile(Icons.campaign_outlined, gt(context, 'advertise'), '/adverteren'),
      ]),
      _section(context.tr('sec.account'), [
        _rondleidingTegel(),
        _tile(Icons.settings_outlined, context.tr('p.settings'), const SettingsScreen(), anker: 'menu-instellingen'),
        if (u?.canModerate == true) _tile(Icons.shield_outlined, context.tr('p.moderation'), const ModerationScreen()),
      ]),
    ]));
  }
}
