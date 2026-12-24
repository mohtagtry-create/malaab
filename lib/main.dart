import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:media_kit/media_kit.dart' hide Player;
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'sources.dart';
import 'football.dart';
import 'champs.dart';

const bg = Color(0xFF0A1022), panel = Color(0xFF151E3A), raised = Color(0xFF222D52);
const gold = Color(0xFFFFC53D), green = gold, muted = Color(0xFFA9B3D6), red = Color(0xFFFF4D5E);
final sportRx = RegExp(r'sport|bein|رياض', caseSensitive: false);
List<String> saved(String k) => prefs.getStringList(k) ?? [];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark)
            .copyWith(primary: gold, onPrimary: bg, surface: bg),
        scaffoldBackgroundColor: bg);
    return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: base.copyWith(textTheme: GoogleFonts.tajawalTextTheme(base.textTheme)),
        builder: (_, child) => Directionality(textDirection: TextDirection.ltr, child: child!),
        home: const Shell());
  }
}

class Tap extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLong;
  const Tap({super.key, required this.onTap, this.onLong, required this.child});
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool down = false;
  void press(bool v) => setState(() {
        down = v;
      });
  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => press(true),
          onTapUp: (_) => press(false),
          onTapCancel: () => press(false),
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          onLongPress: widget.onLong,
          child: AnimatedOpacity(
              opacity: down ? 0.7 : 1,
              duration: const Duration(milliseconds: 80),
              child: widget.child)));
}

BoxDecoration deco(Color c, {Color? edge, double r = 22}) => BoxDecoration(
    color: c, borderRadius: BorderRadius.circular(r), border: Border.all(color: edge ?? Colors.white.withAlpha(20)));

Widget chip(String t, bool on, Color c, VoidCallback f) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Tap(
        onTap: f,
        child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: deco(on ? c : panel, r: 30),
            child: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: on ? bg : Colors.white)))));

Widget chips(List<Widget> c) => SizedBox(
    height: 48,
    child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: c));

Widget badge(String url, double s, IconData fallback) => Container(
    width: s,
    height: s,
    padding: EdgeInsets.all(s * .12),
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: Image.network(url, errorBuilder: (_, __, ___) => Icon(fallback, color: bg, size: s * .6)));

Widget heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
    child: Text(t, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)));

Widget message(String t) => ListView(children: [
      const Padding(padding: EdgeInsets.only(top: 60), child: Icon(Icons.stadium_rounded, size: 64, color: muted)),
      Padding(padding: const EdgeInsets.all(24), child: Text(t, textAlign: TextAlign.center)),
    ]);

Widget loader<T>(Future<List<T>> f, String empty, Widget Function(List<T>) build) => FutureBuilder<List<T>>(
    future: f,
    builder: (_, s) {
      if (s.connectionState != ConnectionState.done && !s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (s.hasError) return message('${s.error}'.replaceAll(RegExp(r'password=[^&\s]+'), 'password=***'));
      return s.data!.isEmpty ? message(empty) : build(s.data!);
    });

void play(BuildContext context, Channel c) {
  prefs.setStringList('recent', [c.name, ...saved('recent').where((n) => n != c.name)].take(30).toList());
  Navigator.push(context, MaterialPageRoute(builder: (_) => Player(c)));
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static const names = ['المباريات', 'القنوات', 'المفضلة', 'بحث', 'الأخيرة', 'البطولات'];
  static const icons = [
    Icons.sports_soccer_rounded,
    Icons.live_tv_rounded,
    Icons.star_rounded,
    Icons.search_rounded,
    Icons.history_rounded,
    Icons.emoji_events_rounded
  ];
  int page = 0;
  bool failed = false;
  Timer? _chanTimer;
  late Future<List<Channel>> channels = load();

  @override
  void initState() {
    super.initState();
    _chanTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (mounted) setState(() => channels = load());
    });
  }

  @override
  void dispose() {
    _chanTimer?.cancel();
    super.dispose();
  }
  Future<List<Channel>> load() {
    failed = false;
    return loadChannels()
      ..then<void>((_) {}, onError: (_) {
        failed = true;
      });
  }

  void go(int p) => setState(() {
        if (failed) channels = load(); // retry on next tab tap
        page = p;
      });

  Widget body() {
    if (page == 0) return Matches(channels);
    if (page == 5) return Champs(channels);
    if (page == 3) return Search(channels);
    return loader<Channel>(channels, 'لا توجد قنوات الآن', (all) {
      final keep = saved(page == 2 ? 'fav' : 'recent');
      final list = page == 1 ? all : all.where((c) => keep.contains(c.name)).toList();
      return ChannelList(list, key: ValueKey(page), onPick: (c) => play(context, c));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          backgroundColor: bg,
          title: page == 0
              ? Image.asset('assets/wordmark.png', height: 40, semanticLabel: 'ملعب')
              : Text(names[page], style: const TextStyle(fontWeight: FontWeight.w800))),
      drawer: Drawer(
          backgroundColor: panel,
          child: SafeArea(
              child: ListView(padding: const EdgeInsets.all(12), children: [
            const Padding(
                padding: EdgeInsets.all(12),
                child: Image(image: AssetImage('assets/wordmark.png'), height: 72)),
            for (final i in const [0, 5, 1, 2, 4, 3])
              ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  selected: page == i,
                  selectedTileColor: raised,
                  leading: Icon(icons[i]),
                  title: Text(i == 1 ? 'كل القنوات' : names[i]),
                  onTap: () {
                    Navigator.pop(context);
                    go(i);
                  }),
          ]))),
      body: body(),
      bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
              margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              padding: const EdgeInsets.all(6),
              decoration: deco(raised, r: 26),
              child: Row(children: [
                for (final i in const [0, 5, 1, 2, 3])
                  Expanded(
                      child: Tap(
                          onTap: () => go(i),
                          child: Container(
                              height: 56,
                              decoration: BoxDecoration(
                                  color: page == i ? gold : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20)),
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(icons[i], color: page == i ? bg : muted),
                                Text(names[i],
                                    maxLines: 1,
                                    textScaler: TextScaler.noScaling,
                                    style: TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w700, color: page == i ? bg : muted)),
                              ])))),
              ]))));
}

String dayLabel(DateTime t) {
  final n = DateTime.now();
  final d = DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  if (d == 0) return 'اليوم';
  if (d == 1) return 'غداً';
  if (d == -1) return 'أمس';
  const w = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  return '${w[t.weekday - 1]} ${t.day}/${t.month}';
}

String clockOf(DateTime t) => '${t.hour}:${'${t.minute}'.padLeft(2, '0')}';

Future<void> watchGame(BuildContext context, Future<List<Channel>> channels, Game g, {bool change = false}) async {
  try {
    final all = await channels;
    if (!context.mounted) return;
    final key = 'lg_${g.league}';
    Channel? c;
    if (!change) {
      for (final x in all) {
        if (x.name == cfg(key)) {
          c = x;
          break;
        }
      }
    }
    c ??= await pickForGame(all);
    c ??= await Navigator.push<Channel>(
        context,
        MaterialPageRoute(
            builder: (ctx) => Scaffold(
                appBar: AppBar(title: const Text('اختر قناة المباراة')),
                body: ChannelList(all, query: 'bein', onPick: (x) => Navigator.pop(ctx, x)))));
    if (c == null || !context.mounted) return;
    prefs.setString(key, c.name);
    play(context, c);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر تحميل القنوات، حاول لاحقاً')));
    }
  }
}

class Matches extends StatefulWidget {
  final Future<List<Channel>> channels;
  const Matches(this.channels, {super.key});
  @override
  State<Matches> createState() => _MatchesState();
}

class _MatchesState extends State<Matches> {
  int filter = 0;
  late Future<List<Game>> games = loadGames(leagues.keys);
  Timer? timer;
  bool anyLive = false;

  Future<List<Game>> reload({bool force = false}) {
    final f = loadGames(leagues.keys, force: force);
    setState(() {
      games = f;
    });
    return f;
  }

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (anyLive) reload().ignore();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  String score(Game g, String s) => (prefs.getBool('spoiler') ?? false) ? '؟' : g.score(s);

  Widget press(Game g, Widget child) =>
      Tap(onTap: () => watchGame(context, widget.channels, g), onLong: () => watchGame(context, widget.channels, g, change: true), child: child);

  Widget big(Game g, String s) => Expanded(
          child: Column(children: [
        badge(g.logo(s), 68, Icons.shield),
        const SizedBox(height: 8),
        Text(g.team(s),
            maxLines: 2,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ]));

  Widget hero(Game g) {
    final (name, color) = leagues[g.league]!;
    const huge = TextStyle(fontSize: 34, fontWeight: FontWeight.w800);
    return press(
        g,
        Container(
            margin: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color.lerp(panel, color, .3)!, panel]),
                boxShadow: [BoxShadow(color: color.withAlpha(70), blurRadius: 28, offset: const Offset(0, 12))]),
            child: Column(children: [
              Text('$name، ${g.live ? 'مباشر الآن' : dayLabel(g.time)}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Row(children: [
                big(g, 'home'),
                g.upcoming
                    ? Text(clockOf(g.time), style: huge)
                    : Row(children: [
                        Text(score(g, 'home'), style: huge),
                        const Text(' - ', style: huge),
                        Text(score(g, 'away'), style: huge),
                      ]),
                big(g, 'away'),
              ]),
              const SizedBox(height: 14),
              Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: deco(gold, r: 16),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow_rounded, color: bg), Text(' شاهد المباراة',
                      style: TextStyle(color: bg, fontWeight: FontWeight.w800))])),
            ])));
  }

  Widget line(Game g, String s) => Row(children: [
        badge(g.logo(s), 30, Icons.shield),
        const SizedBox(width: 10),
        Expanded(
            child: Text(g.team(s),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
        if (!g.upcoming) Text(score(g, s), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ]);

  Widget tile(Game g) {
    final (name, color) = leagues[g.league]!;
    return press(
        g,
        Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            padding: const EdgeInsets.all(12),
            decoration: deco(panel, edge: g.live ? red : null),
            child: Row(children: [
              Container(width: 4, height: 60, decoration: deco(color, edge: color, r: 4)),
              SizedBox(
                  width: 82,
                  child: Column(children: [
                    Text(g.upcoming ? clockOf(g.time) : g.live ? g.clock : g.detail,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800, color: g.live ? red : gold)),
                    Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: muted)),
                  ])),
              Expanded(child: Column(children: [line(g, 'home'), const SizedBox(height: 8), line(g, 'away')])),
            ])));
  }

  Widget page(List<Game> all) {
    final shown = all.where(filters[filter].$2).toList();
    final live = shown.where((g) => g.live).toList()..sort(compareGames);
    final next = shown.where((g) => g.upcoming).toList()..sort(compareGames);
    final done = shown.where((g) => !g.live && !g.upcoming).toList()..sort((a, b) => compareGames(a, b, newestFirst: true));
    anyLive = live.isNotEmpty;
    final top = live.isNotEmpty ? live.first : next.isNotEmpty ? next.first : null;
    final upcoming = next.where((g) => g != top).toList();
    return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
      if (top != null) hero(top),
      if (live.length > 1) heading('مباشر الآن'),
      for (final g in live.skip(1)) tile(g),
      for (var i = 0; i < upcoming.length; i++) ...[
        if (i == 0 || dayLabel(upcoming[i].time) != dayLabel(upcoming[i - 1].time))
          heading(dayLabel(upcoming[i].time)),
        tile(upcoming[i]),
      ],
      if (done.isNotEmpty) heading('آخر النتائج'),
      for (final g in done) tile(g),
      if (shown.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Text('لا مباريات خلال أسبوعين', textAlign: TextAlign.center)),
    ]);
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        chips([
          for (var i = 0; i < filters.length; i++)
            chip(filters[i].$1, filter == i, gold, () => setState(() => filter = i)),
        ]),
        Expanded(
            child: RefreshIndicator(
                onRefresh: () async {
                  await reload(force: true).catchError((_) => <Game>[]);
                },
                child: loader<Game>(games, 'لا مباريات خلال أسبوعين', page))),
      ]);
}

InputDecoration dec(String hint, IconData icon) => InputDecoration(
    hintText: hint,
    prefixIcon: Icon(icon, color: muted),
    filled: true,
    fillColor: panel,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none));

class ChannelList extends StatefulWidget {
  final List<Channel> all;
  final String query;
  final void Function(Channel) onPick;
  const ChannelList(this.all, {super.key, this.query = '', required this.onPick});
  @override
  State<ChannelList> createState() => _ChannelListState();
}

class _ChannelListState extends State<ChannelList> {
  late String q = widget.query;
  String? group;
  late final sorted = [
    ...widget.all.where((c) => sportRx.hasMatch('${c.group} ${c.name}')),
    ...widget.all.where((c) => !sportRx.hasMatch('${c.group} ${c.name}')),
  ];
  late final groups = <String?>[null, ...{for (final c in sorted) c.group}];

  @override
  Widget build(BuildContext context) {
    final needle = q.toLowerCase();
    final list = sorted
        .where((c) => (group == null || c.group == group) && c.name.toLowerCase().contains(needle))
        .toList();
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: TextFormField(
              initialValue: q,
              decoration: dec('ابحث بين ${widget.all.length} قناة', Icons.search_rounded),
              onChanged: (v) => setState(() => q = v))),
      SizedBox(
          height: 48,
          child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: groups.length,
              itemBuilder: (_, i) => chip(groups[i] ?? 'الكل', group == groups[i], gold,
                  () => setState(() => group = groups[i])))),
      Expanded(
          child: ListView.builder(
              padding: const EdgeInsets.only(top: 8),
              itemExtent: 76,
              itemCount: list.length,
              itemBuilder: (_, i) {
                final c = list[i];
                final fav = saved('fav').contains(c.name);
                return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Tap(
                        onTap: () => widget.onPick(c),
                        child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: deco(panel, r: 20),
                            child: Row(children: [
                              badge(c.logo, 46, Icons.tv_rounded),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                    Text(c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(c.group,
                                        maxLines: 1, style: const TextStyle(fontSize: 13, color: muted)),
                                  ])),
                              IconButton(
                                  tooltip: 'المفضلة',
                                  icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded,
                                      color: fav ? gold : muted),
                                  onPressed: () => setState(() {
                                        final f = saved('fav');
                                        if (fav) {
                                          f.remove(c.name);
                                        } else {
                                          f.add(c.name);
                                        }
                                        prefs.setStringList('fav', f);
                                      })),
                            ]))));
              })),
    ]);
  }
}

String norm(String t) =>
    t.toLowerCase().replaceAll(RegExp('[أإآ]'), 'ا').replaceAll('ة', 'ه').replaceAll('ى', 'ي').trim();

class Search extends StatefulWidget {
  final Future<List<Channel>> channels;
  const Search(this.channels, {super.key});
  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  String q = '';
  List<Channel> all = [];
  List<Game> games = [];

  @override
  void initState() {
    super.initState();
    widget.channels.then((v) {
      if (mounted) setState(() => all = v);
    }, onError: (_) {});
    loadGames(leagues.keys).then((v) {
      if (mounted) setState(() => games = v);
    }, onError: (_) {});
  }

  Widget row(IconData icon, String title, String sub, VoidCallback? f) => ListTile(
      minVerticalPadding: 10,
      leading: Icon(icon, color: gold),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(sub, maxLines: 2, style: const TextStyle(color: muted)),
      onTap: f);

  @override
  Widget build(BuildContext context) {
    final n = norm(q);
    bool hit(String t) => norm(t).contains(n);
    final g = n.isEmpty
        ? <Game>[]
        : games.where((x) => hit('${x.team('home')} ${x.team('away')} ${leagues[x.league]!.$1}')).take(8).toList();
    final c = n.isEmpty ? <Channel>[] : all.where((x) => hit('${x.name} ${x.group}')).take(30).toList();
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: TextField(
              textInputAction: TextInputAction.search,
              decoration: dec('ابحث عن قناة أو فريق أو بطولة', Icons.search_rounded),
              onChanged: (v) => setState(() => q = v))),
      Expanded(
          child: ListView(children: [
        if (n.isEmpty) ...[
          heading('كيف تستخدم ملعب'),
          row(Icons.sports_soccer_rounded, 'شاهد مباراة',
              'اضغط على المباراة واختر قناتها أول مرة. اضغط مطولاً لتغيير القناة.', null),
          row(Icons.star_rounded, 'احفظ قناة', 'اضغط النجمة بجانب القناة لتظهر في المفضلة.', null),
          row(Icons.search_rounded, 'ابحث', 'أسماء الفرق بالإنجليزي، مثل Liverpool.', null),
        ],
        if (g.isNotEmpty) heading('المباريات'),
        for (final x in g)
          row(Icons.sports_soccer_rounded, '${x.team('home')} - ${x.team('away')}',
              '${leagues[x.league]!.$1}، ${x.live ? 'مباشر' : '${dayLabel(x.time)} ${clockOf(x.time)}'}',
              () => watchGame(context, widget.channels, x)),
        if (c.isNotEmpty) heading('القنوات'),
        for (final x in c) row(Icons.live_tv_rounded, x.name, x.group, () => play(context, x)),
        if (n.isNotEmpty && g.isEmpty && c.isEmpty)
          const Padding(padding: EdgeInsets.all(40), child: Text('لا نتائج، جرّب اسماً أقصر', textAlign: TextAlign.center)),
      ])),
    ]);
  }
}

class Player extends StatefulWidget {
  final Channel channel;
  const Player(this.channel, {super.key});
  @override
  State<Player> createState() => _PlayerState();
}

// Same channel under another quality name (HD, FHD, 4K...)
String baseName(String n) => n
    .toLowerCase()
    .replaceAll(RegExp(r'\b(4k|uhd|fhd|hd|sd|hevc|h265|low|2160p|1080p|720p|576p|480p|360p)\b'), '')
    .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF+]+'), '');

class _PlayerState extends State<Player> {
  final player = mk.Player();
  late final controller = VideoController(player);
  late Channel channel = widget.channel;
  Timer? timer;
  Duration last = Duration.zero;
  int stuck = 0, tries = 0;
  bool failed = false;
  BoxFit fit = BoxFit.contain;

  void open() {
    last = Duration.zero;
    stuck = 0;
    player.open(Media(channel.url));
  }

  void retry() {
    setState(() {
      failed = false;
      tries = 0;
    });
    open();
  }

  // Reconnects a live stream that stalled, ended or never started
  void watchdog() {
    final s = player.state;
    if (s.position > last) {
      last = s.position;
      stuck = 0;
      tries = 0;
      if (failed) setState(() => failed = false);
      return;
    }
    if (!s.playing && !s.completed && s.position > Duration.zero) return; // paused
    if (++stuck < 5 || failed) return;
    if (++tries > 4) {
      setState(() => failed = true);
    } else {
      open();
    }
  }

  void sheet(String title, List<(String, bool, VoidCallback)> rows) => showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
            ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
            for (final r in rows)
              ListTile(
                  title: Text(r.$1),
                  trailing: r.$2 ? const Icon(Icons.check, color: green) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    r.$3();
                  }),
          ])));

  // Lists only what the stream and the server really offer
  void qualities() {
    final s = player.state;
    final tracks = s.tracks.video
        .where((t) => t.id != 'auto' && t.id != 'no' && t.image != true)
        .toList();
    final base = baseName(channel.name);
    final others = base.isEmpty
        ? <Channel>[]
        : known.where((c) => c.url != channel.url && baseName(c.name) == base).toList();
    String label(VideoTrack t) => [
          if (t.h != null) '${t.h}p' else t.title ?? 'مسار ${t.id}',
          if (t.bitrate != null) '${(t.bitrate! / 1000000).toStringAsFixed(1)} Mbps',
        ].join('  ');
    sheet(s.width == null ? 'الجودة' : 'يعمل الآن: ${s.width}×${s.height}', [
      if (tracks.length > 1) ...[
        ('تلقائي', s.track.video.id == 'auto', () => player.setVideoTrack(VideoTrack.auto())),
        for (final t in tracks) (label(t), s.track.video.id == t.id, () => player.setVideoTrack(t)),
      ] else
        ('هذا الرابط فيه جودة واحدة', true, () {}),
      for (final c in others)
        (
          'قناة بديلة: ${c.name}',
          false,
          () {
            setState(() {
              channel = c;
              failed = false;
              tries = 0;
            });
            open();
          }
        ),
    ]);
  }

  void audio() {
    final s = player.state;
    sheet('الصوت والتعليق', [
      for (final t in s.tracks.audio.where((t) => t.id != 'auto' && t.id != 'no'))
        (t.title ?? t.language ?? 'صوت ${t.id}', s.track.audio.id == t.id, () => player.setAudioTrack(t)),
    ]);
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    open();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => watchdog());
  }

  @override
  void dispose() {
    timer?.cancel();
    player.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = MaterialVideoControlsThemeData(
      displaySeekBar: false,
      volumeGesture: true,
      brightnessGesture: true,
      topButtonBar: [
        const BackButton(color: Colors.white),
        Expanded(child: Text(channel.name, maxLines: 1, style: const TextStyle(color: Colors.white))),
        MaterialCustomButton(icon: const Icon(Icons.hd), onPressed: qualities),
        MaterialCustomButton(icon: const Icon(Icons.record_voice_over), onPressed: audio),
        MaterialCustomButton(
            icon: const Icon(Icons.aspect_ratio),
            onPressed: () => setState(() => fit = fit == BoxFit.contain ? BoxFit.cover : BoxFit.contain)),
        MaterialCustomButton(icon: const Icon(Icons.sensors), onPressed: retry), // back to live
      ],
      primaryButtonBar: const [Spacer(), MaterialPlayOrPauseButton(iconSize: 56), Spacer()],
      bottomButtonBar: const [],
    );
    return MaterialVideoControlsTheme(
        normal: theme,
        fullscreen: theme,
        child: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(children: [
              Video(controller: controller, fit: fit),
              if (failed)
                Align(
                    alignment: const Alignment(0, 0.7),
                    child: FilledButton(onPressed: retry, child: const Text('تعذر التشغيل، أعد المحاولة'))),
            ])));
  }
}
