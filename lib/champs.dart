import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'football.dart';
import 'main.dart';
import 'sources.dart';

class Champs extends StatefulWidget {
  final Future<List<Channel>> channels;
  const Champs(this.channels, {super.key});
  @override
  State<Champs> createState() => _ChampsState();
}

class _ChampsState extends State<Champs> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final sections = <String, bool Function(String)>{
      'الأهم': top.contains,
      'العربية': arabComps.contains,
      'المنتخبات': isInternational,
      'أوروبا': (s) => !top.contains(s) && !arabComps.contains(s) && !isInternational(s),
    };
    return ListView(padding: const EdgeInsets.all(14), children: [
      TextField(decoration: dec('ابحث عن بطولة', Icons.search_rounded), onChanged: (v) => setState(() => q = norm(v))),
      for (final sec in sections.entries) ...[
        if (leagues.keys.any((s) => sec.value(s) && norm(leagues[s]!.$1).contains(q))) heading(sec.key),
        for (final s in leagues.keys.where((s) => sec.value(s) && norm(leagues[s]!.$1).contains(q)))
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Tap(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Comp(s, widget.channels))),
                  child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: deco(panel),
                      child: Row(children: [
                        Icon(Icons.emoji_events_rounded, color: leagues[s]!.$2, size: 32),
                        const SizedBox(width: 12),
                        Expanded(child: Text(leagues[s]!.$1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                        const Icon(Icons.chevron_right_rounded, color: gold),
                      ])))),
      ],
    ]);
  }
}

Future<List<dynamic>> _table(String slug) async {
  final r = await http.get(Uri.https('site.api.espn.com', '/apis/v2/sports/soccer/$slug/standings')).timeout(const Duration(seconds: 30));
  if (r.statusCode != 200) throw 'الترتيب غير متاح لهذه البطولة';
  return [
    for (final c in jsonDecode(utf8.decode(r.bodyBytes))['children'] ?? [])
      ...[c['name'], ...c['standings']['entries']]
  ];
}

String _stat(dynamic row, String n) {
  for (final s in row['stats']) {
    if (s['name'] == n) return '${s['displayValue']}';
  }
  return '-';
}

class Comp extends StatefulWidget {
  final String slug;
  final Future<List<Channel>> channels;
  const Comp(this.slug, this.channels, {super.key});
  @override
  State<Comp> createState() => _CompState();
}

class _CompState extends State<Comp> {
  late final games = loadGames([widget.slug]);
  late final table = _table(widget.slug);
  @override
  Widget build(BuildContext context) => DefaultTabController(
      length: 3,
      child: Scaffold(
          appBar: AppBar(
              title: Text(leagues[widget.slug]!.$1),
              bottom: const TabBar(tabs: [Tab(text: 'المباريات'), Tab(text: 'الترتيب'), Tab(text: 'معلومات')])),
          body: TabBarView(children: [
            loader<Game>(games, 'لا مباريات خلال أسبوعين', (all) {
              final list = [...all]..sort(compareGames);
              return ListView(children: [
                for (final g in list)
                  ListTile(
                      title: Text('${g.team('home')} - ${g.team('away')}'),
                      subtitle: Text('${dayLabel(g.time)} ${clockOf(g.time)}'),
                      trailing: g.upcoming ? null : Text('${g.score('home')} - ${g.score('away')}'),
                      onTap: () => watchGame(context, widget.channels, g)),
              ]);
            }),
            loader<dynamic>(table, 'لا يوجد ترتيب لهذه البطولة', (rows) => ListView(children: [
                  for (final r in rows)
                    r is Map
                        ? ListTile(
                            dense: true,
                            leading: Text(_stat(r, 'rank')),
                            title: Text('${r['team']['displayName']}'),
                            trailing: Text('${_stat(r, 'gamesPlayed')} لعب   ${_stat(r, 'points')} نقطة'))
                        : heading('${r ?? ''}'),
                ])),
            const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('المصدر: ESPN\nالمباريات من يومين قبل إلى 14 يوماً بعد', textAlign: TextAlign.center))),
          ])));
}
