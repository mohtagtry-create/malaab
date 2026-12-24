package com.malaab.lite

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

// Broadcaster per match, from the Yallakora match centre (times are Cairo time)
private val aliases = """
Real Madrid=ريال مدريد;Barcelona=برشلونة;Atlético Madrid=أتلتيكو مدريد;Athletic Club=أتلتيك بلباو;Getafe=خيتافي
Celta Vigo=سيلتا فيجو;Real Betis=ريال بيتيس;Real Sociedad=ريال سوسيداد;Levante=ليفانتي;Valencia=فالنسيا
Espanyol=إسبانيول;Osasuna=أوساسونا;Villarreal=فياريال;Sevilla=إشبيلية;Manchester City=مانشستر سيتي
Manchester United=مانشستر يونايتد;Liverpool=ليفربول;Arsenal=أرسنال,آرسنال;Chelsea=تشيلسي;Tottenham Hotspur=توتنهام
Newcastle United=نيوكاسل;Aston Villa=أستون فيلا;Brighton & Hove Albion=برايتون;AFC Bournemouth=بورنموث
Hull City=هال سيتي;Brentford=برينتفورد;Crystal Palace=كريستال بالاس;Sunderland=سندرلاند;Leeds United=ليدز
Everton=إيفرتون;Fulham=فولهام;Nottingham Forest=نوتينجهام;Ipswich Town=إبسويتش;Coventry City=كوفنتري
Internazionale=إنتر ميلان;AC Milan=ميلان;Juventus=يوفنتوس;Napoli=نابولي;AS Roma=روما;Fiorentina=فيورنتينا
Atalanta=أتالانتا;Genoa=جنوى;Venezia=فينيزيا;Lecce=ليتشي;Udinese=أودينيزي;Frosinone=فروزينوني
Bayern Munich=بايرن;Borussia Dortmund=دورتموند;Bayer Leverkusen=ليفركوزن;TSG Hoffenheim=هوفنهايم;SC Freiburg=فرايبورج
Paris Saint-Germain=باريس سان جيرمان;Marseille=مارسيليا;AS Monaco=موناكو;Lille=ليل;Toulouse=تولوز;Troyes=تروا
Stade Rennais=رين;Strasbourg=ستراسبورج;Le Havre AC=لوهافر;Angers=أنجيه;Lorient=لوريان;AJ Auxerre=أوكسير;Le Mans=لو مان
Al Hilal=الهلال;Al Nassr=النصر;Al Ittihad=الاتحاد;Al Ahli=الأهلي;Al Ahly=الأهلي;Zamalek=الزمالك;Pyramids FC=بيراميدز
Al Hilal Omdurman=الهلال السوداني;Al Merreikh=المريخ;Sudan=السودان;Egypt=مصر;Saudi Arabia=السعودية;Morocco=المغرب
Algeria=الجزائر;Tunisia=تونس;Iraq=العراق;Qatar=قطر;Jordan=الأردن;Libya=ليبيا;United Arab Emirates=الإمارات
""".split(';', '\n').filter { '=' in it }.associate { it.substringBefore('=') to it.substringAfter('=').split(',') }

private fun norm(s: String) = s.lowercase().replace(Regex("[أإآ]"), "ا").replace('ة', 'ه').replace('ى', 'ي')
private val channelRx = Regex("(بي ان سبورت|bein|ثمانيه|اون سبورت|on ?sport|on time|ابو ?ظبي الرياضيه|الكاس|alkass|ssc)[^ا-ي0-9]{0,8}(اكسترا|xtra|max|ماكس|plus|بلس)?\\s*\\d?")
private val quality = Regex("\\b(4k|uhd|fhd|hd|sd|hevc|h265|\\d{3,4}p)\\b")
private val foreign = Regex("\\b(fr|tr|us|usa|uk|en|es|de|it|pt|french|turk\\w*|english)\\b")

// "beIN SPORTS 1 FHD" and "بى ان سبورت 1HD" give the same key
private fun key(channel: String): String? {
    val n = norm(channel).replace(quality, " ")
    val family = when {
        "bein" in n || "بي ان" in n || "بين سبورت" in n -> "bein"
        "ثمانيه" in n || "thmanyah" in n -> "8"
        "اون سبورت" in n || "on sport" in n || "onsport" in n || "on time" in n -> "on"
        "ظبي" in n || "abu dhabi" in n -> "ad"
        "الكاس" in n || "kass" in n -> "kass"
        "ssc" in n -> "ssc"
        else -> return null
    }
    val kind = when {
        "اكسترا" in n || "xtra" in n -> "x"
        "max" in n || "ماكس" in n -> "m"
        "plus" in n || "بلس" in n -> "p"
        else -> ""
    }
    return family + kind + (Regex("\\d+").find(n)?.value ?: "")
}

private val pages = java.util.concurrent.ConcurrentHashMap<String, Pair<Long, List<String>>>()

private fun matchBlocks(date: String): List<String> {
    pages[date]?.let { if (System.currentTimeMillis() - it.first < 1_800_000) return it.second }
    val c = open("https://www.yallakora.com/matches-center?date=$date")
    c.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android)")
    val html = c.inputStream.bufferedReader().use { it.readText() }
    val link = Regex("<a\\b[^>]*href=\"[^\"]*/match/[^\"]*\"[^>]*>(.*?)</a>", RegexOption.DOT_MATCHES_ALL)
    val blocks = link.findAll(html).map { it.groupValues[1].replace(Regex("<[^>]+>|\\s+"), " ") }.toList()
    if (blocks.isNotEmpty()) pages[date] = System.currentTimeMillis() to blocks
    return blocks
}

// Published channel name (or null) and the person's channels that match it
fun findBroadcast(g: Game, all: List<Channel>): Pair<String?, List<Channel>> {
    val none = null to emptyList<Channel>()
    return try {
        val cairo = TimeZone.getTimeZone("Africa/Cairo")
        val date = SimpleDateFormat("MM'%2F'dd'%2F'yyyy", Locale.US).apply { timeZone = cairo }.format(g.time)
        val time = Calendar.getInstance(cairo).apply { timeInMillis = g.time }
        val kickoff = time.get(Calendar.HOUR_OF_DAY) * 60 + time.get(Calendar.MINUTE)
        val teams = listOf(g.home, g.away).map { team -> (aliases[team].orEmpty() + team).map { " ${norm(it)}" } }
        // Same kickoff time plus at least one team name
        val best = matchBlocks(date).map { norm(it).replace(Regex("\\s+"), " ") }
            .filter { block ->
                Regex("(\\d{1,2}):(\\d{2})").findAll(block).any {
                    kotlin.math.abs(it.groupValues[1].toInt() * 60 + it.groupValues[2].toInt() - kickoff) <= 5
                }
            }
            .map { block -> block to teams.count { names -> names.any { it in " $block " } } }
            .filter { it.second > 0 }.maxByOrNull { it.second }?.first ?: return none
        val published = channelRx.find(best)?.value?.trim() ?: return none
        val wanted = key(published) ?: return none
        published to all.filter { key(it.name) == wanted && !foreign.containsMatchIn(it.name.lowercase()) }
            .sortedByDescending { c ->
                val n = c.name.lowercase()
                (if (Regex("\\bar\\b|arab|[ء-ي]").containsMatchIn(n)) 2 else 0) + (if ("hd" in n) 1 else 0)
            }
    } catch (_: Exception) { none }
}
