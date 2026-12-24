import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;
String cfg(String k, [String d = '']) => prefs.getString(k) ?? d;

class Channel {
  final String name, url, group, logo;
  Channel(this.name, this.url, this.group, this.logo);
}

class Game {
  final String league;
  final dynamic e;
  Game(this.league, this.e);
  dynamic side(String s) => (e['competitions'][0]['competitors'] as List).firstWhere((c) => c['homeAway'] == s);
  String team(String s) => '${side(s)['team']['displayName']}';
  String logo(String s) => '${side(s)['team']['logo'] ?? ''}';
  String score(String s) => '${side(s)['score'] ?? 0}';
  String get state => '${e['status']['type']['state']}';
  String get detail => '${e['status']['type']['shortDetail']}';
  String get clock => '${e['status']['displayClock'] ?? ''}';
  DateTime get time => DateTime.parse(e['date']).toLocal();
  String get stage => '${e['season']?['slug'] ?? ''}';
  bool get live => state == 'in';
  bool get upcoming => state == 'pre';
}


Future<String> _get(Uri u) async {
  final r = await http.get(u).timeout(const Duration(seconds: 20));
  if (r.statusCode != 200) throw 'خطأ من السيرفر: ${r.statusCode}';
  return utf8.decode(r.bodyBytes, allowMalformed: true);
}

List<Channel> known = [];
Future<List<Channel>>? _loading;
Future<List<Channel>> loadChannels() => _loading ??= _loadChannels().whenComplete(() => _loading = null);

// All servers are embedded in the app (no Xtream, no secrets, no build-time config).
// Every URL is fetched in parallel on each refresh; dead ones are skipped silently,
// so the list renews itself whenever a source updates or dies.
const List<String> kServers = [
  'https://iptv-org.github.io/iptv/index.m3u',
  'https://iptv-org.github.io/iptv/categories/sports.m3u',
  'https://iptv-org.github.io/iptv/categories/news.m3u',
  'https://iptv-org.github.io/iptv/categories/movies.m3u',
  'https://iptv-org.github.io/iptv/categories/entertainment.m3u',
  'https://iptv-org.github.io/iptv/categories/kids.m3u',
  'https://iptv-org.github.io/iptv/categories/music.m3u',
  'https://iptv-org.github.io/iptv/categories/documentary.m3u',
  'https://iptv-org.github.io/iptv/countries/ae.m3u',
  'https://iptv-org.github.io/iptv/countries/sa.m3u',
  'https://iptv-org.github.io/iptv/countries/eg.m3u',
  'https://iptv-org.github.io/iptv/countries/qa.m3u',
  'https://iptv-org.github.io/iptv/countries/kw.m3u',
  'https://iptv-org.github.io/iptv/countries/ma.m3u',
  'https://iptv-org.github.io/iptv/countries/dz.m3u',
  'https://iptv-org.github.io/iptv/countries/tn.m3u',
  'https://iptv-org.github.io/iptv/countries/iq.m3u',
  'https://iptv-org.github.io/iptv/countries/jo.m3u',
  'https://iptv-org.github.io/iptv/countries/lb.m3u',
  'https://iptv-org.github.io/iptv/countries/ps.m3u',
  'https://iptv-org.github.io/iptv/countries/ye.m3u',
  'https://iptv-org.github.io/iptv/countries/om.m3u',
  'https://iptv-org.github.io/iptv/countries/bh.m3u',
  'https://iptv-org.github.io/iptv/countries/uk.m3u',
  'https://iptv-org.github.io/iptv/countries/us.m3u',
  'https://raw.githubusercontent.com/Free-TV/IPTV/master/playlist.m3u8',
];

Future<List<Channel>> _loadChannels() async {
  final seen = <String>{};
  final out = <Channel>[];
  Future<void> fetchOne(String url) async {
    try {
      final text = await _get(Uri.parse('$url${url.contains('?') ? '&' : '?'}t=${DateTime.now().millisecondsSinceEpoch}'));
      for (final c in await compute(parseM3u, text)) {
        if (seen.add(c.url)) out.add(c);
      }
    } catch (_) {} // one dead server must not kill the rest
  }
  await Future.wait([for (final u in kServers) fetchOne(u)]);
  if (out.isNotEmpty) return known = out;
  if (known.isNotEmpty) return known; // keep last good list instead of an empty screen
  throw 'تعذر تحميل القنوات، تحقق من الإنترنت';
}

// Arabic-first ranking: beIN, then Arabic-script names, then SSC / Abu Dhabi / Dubai / Al-Kass...
int _chanScore(Channel c) {
  final n = c.name.toLowerCase();
  if (n.contains('bein') || n.contains('بين')) return 100;
  if (RegExp(r'[\u0600-\u06FF]').hasMatch(c.name)) return 80;
  if (['ssc', 'روشن', 'أبوظبي', 'ابوظبي', 'دبي', 'الكأس', 'الكويت', 'الرياضية', 'on time', 'on sport', 'النيل']
      .any((k) => n.contains(k))) return 70;
  if (n.contains('sport') || n.contains('رياضة') || n.contains('football')) return 40;
  return 10;
}

List<Channel> rankChannels(List<Channel> all) => [...all]..sort((a, b) => _chanScore(b).compareTo(_chanScore(a)));

Future<bool> _probe(String url) async {
  try {
    final r = await http.head(Uri.parse(url)).timeout(const Duration(seconds: 5));
    if (r.statusCode < 400) return true;
  } catch (_) {}
  try {
    final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
    return r.statusCode < 400;
  } catch (_) {
    return false;
  }
}

// Pick the best Arabic channel whose link actually answers; fall back to the top-ranked one.
Future<Channel?> pickForGame(List<Channel> all) async {
  if (all.isEmpty) return null;
  final ranked = rankChannels(all);
  for (final c in ranked.take(4)) {
    if (await _probe(c.url)) return c;
  }
  return ranked.first;
}



List<Channel> parseM3u(String text) {
  final out = <Channel>[];
  String? info;
  String attr(String k) => RegExp('$k="([^"]*)"').firstMatch(info!)?.group(1) ?? '';
  for (var line in const LineSplitter().convert(text)) {
    line = line.trim();
    if (line.startsWith('#EXTINF')) {
      info = line;
    } else if (info != null && line.isNotEmpty && !line.startsWith('#')) {
      final g = attr('group-title');
      out.add(Channel(info.substring(info.lastIndexOf(',') + 1).trim(), line,
          g.isEmpty ? 'أخرى' : g, attr('tvg-logo')));
      info = null;
    }
  }
  return out;
}

final _cache = <String, (DateTime, List<Game>)>{};

// ESPN (unofficial, no key): 2 days back, 14 days ahead. 4 requests at a time.
Future<List<Game>> loadGames(Iterable<String> slugs, {bool force = false}) async {
  final now = DateTime.now();
  final from = now.subtract(const Duration(days: 2)), to = now.add(const Duration(days: 14));
  final months = {for (final t in [from, now, to]) '${t.year}${'${t.month}'.padLeft(2, '0')}'};
  final jobs = [for (final s in slugs) for (final m in months) (s, m)];
  final out = <Game>[];
  var next = 0, failed = 0;
  Future<void> worker() async {
    while (next < jobs.length) {
      final (s, m) = jobs[next++];
      final key = '$s|$m';
      var hit = _cache[key];
      final ttl = hit != null && hit.$2.any((g) => g.live) ? 45 : 600;
      if (force || hit == null || now.difference(hit.$1).inSeconds > ttl) {
        try {
          final j = jsonDecode(await _get(Uri.https('site.api.espn.com', '/apis/site/v2/sports/soccer/$s/scoreboard', {'dates': m, 'limit': '500'})));
          hit = _cache[key] = (DateTime.now(), [for (final e in j['events']) Game(s, e)]);
        } catch (_) {
          failed++;
        }
      }
      out.addAll(hit?.$2 ?? const []);
    }
  }

  await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  if (out.isEmpty && failed > 0) throw 'تعذر جلب المباريات، تحقق من الإنترنت';
  return out.where((g) => g.time.isAfter(from) && g.time.isBefore(to)).toList();
}
