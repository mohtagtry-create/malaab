// كل قواعد البطولات والأهمية هنا
import 'package:flutter/material.dart';
import 'sources.dart';

const _b = Color(0xFF5B8CFF), _g = Color(0xFF2FD36B), _o = Color(0xFFFF9F1C), _p = Color(0xFFA970FF);
const leagues = <String, (String, Color)>{
  'uefa.champions': ('دوري الأبطال', _b), 'eng.1': ('الإنجليزي', _p), 'esp.1': ('الإسباني', _o),
  'ita.1': ('الإيطالي', _b), 'ger.1': ('الألماني', _o), 'fra.1': ('الفرنسي', _g), 'ksa.1': ('روشن', _g),
  'uefa.europa': ('الأوروبي', _o), 'eng.fa': ('كأس إنجلترا', _p), 'esp.copa_del_rey': ('كأس الملك', _o),
  'ksa.kings.cup': ('كأس خادم الحرمين', _g), 'egy.1': ('الدوري المصري', _g),
  'caf.champions': ('أبطال أفريقيا', _g), 'caf.confed': ('الكونفدرالية الأفريقية', _g),
  'afc.champions': ('أبطال آسيا للنخبة', _g), 'afc.cup': ('أبطال آسيا 2', _g),
  'fifa.world': ('كأس العالم', _b), 'uefa.euro': ('أمم أوروبا', _b), 'conmebol.america': ('كوبا أمريكا', _b),
  'caf.nations': ('أمم أفريقيا', _b), 'afc.asian.cup': ('كأس آسيا', _b),
  'fifa.worldq.uefa': ('تصفيات أوروبا', _b), 'fifa.worldq.afc': ('تصفيات آسيا', _b),
  'fifa.worldq.caf': ('تصفيات أفريقيا', _b), 'fifa.worldq.conmebol': ('تصفيات أمريكا الجنوبية', _b),
  'uefa.nations': ('دوري الأمم', _b), 'fifa.friendly': ('ودية دولية', _b),
};

const top = ['uefa.champions', 'eng.1', 'esp.1', 'ita.1', 'fifa.world'];
const arabComps = {'ksa.1', 'ksa.kings.cup', 'egy.1', 'caf.champions', 'caf.confed', 'afc.champions', 'afc.cup'};
const majorNations = {'fifa.world', 'uefa.euro', 'conmebol.america', 'caf.nations', 'afc.asian.cup'};
bool isInternational(String s) => majorNations.contains(s) || s.startsWith('fifa.worldq') || s == 'uefa.nations' || s == 'fifa.friendly';
const arabTeams = {'Saudi Arabia', 'Egypt', 'Morocco', 'Algeria', 'Tunisia', 'Iraq', 'Qatar', 'United Arab Emirates', 'Jordan', 'Oman', 'Bahrain', 'Kuwait', 'Lebanon', 'Syria', 'Palestine', 'Yemen', 'Libya', 'Sudan', 'Mauritania', 'Somalia', 'Djibouti', 'Comoros'};
bool isArab(Game g) => arabComps.contains(g.league) || (isInternational(g.league) && (arabTeams.contains(g.team('home')) || arabTeams.contains(g.team('away'))));

const bigClubs = {'Real Madrid', 'Barcelona', 'Atlético Madrid', 'Manchester City', 'Manchester United', 'Liverpool', 'Arsenal', 'Chelsea', 'Tottenham Hotspur', 'Bayern Munich', 'Borussia Dortmund', 'Juventus', 'Internazionale', 'AC Milan', 'Napoli', 'Paris Saint-Germain', 'Al Hilal', 'Al Nassr', 'Al Ittihad', 'Al Ahly', 'Zamalek'};
const majorCups = {'uefa.champions', 'uefa.europa', 'eng.fa', 'esp.copa_del_rey', 'ksa.kings.cup', 'caf.champions', 'afc.champions', ...majorNations};

// 3 نهائي، 2 دولي كبير أو إقصائي أبطال، 1 قمة، 0 الباقي
int importance(Game g) {
  final s = g.stage;
  if (s == 'final' && majorCups.contains(g.league)) return 3;
  final knockout = s.contains('round-of') || s.contains('quarterfinal') || s.contains('semifinal') || s.contains('knockout');
  if (majorNations.contains(g.league) || (g.league == 'uefa.champions' && knockout)) return 2;
  return bigClubs.contains(g.team('home')) && bigClubs.contains(g.team('away')) ? 1 : 0;
}

int compareGames(Game a, Game b, {bool newestFirst = false}) {
  var r = DateUtils.dateOnly(a.time).compareTo(DateUtils.dateOnly(b.time));
  if (r != 0) return newestFirst ? -r : r;
  r = importance(b) - importance(a);
  return r != 0 ? r : a.time.compareTo(b.time);
}

final filters = <(String, bool Function(Game))>[
  ('الكل', (g) => true),
  for (final s in ['uefa.champions']) (leagues[s]!.$1, (g) => g.league == s),
  ('العربية', isArab),
  for (final s in ['eng.1', 'esp.1']) (leagues[s]!.$1, (g) => g.league == s),
  ('الدولية', (g) => isInternational(g.league)),
  for (final s in ['ita.1', 'ger.1', 'fra.1', 'ksa.1', 'uefa.europa', 'eng.fa', 'esp.copa_del_rey']) (leagues[s]!.$1, (g) => g.league == s),
];
