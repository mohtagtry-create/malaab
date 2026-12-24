package com.malaab.lite

import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

val leagues = linkedMapOf("uefa.champions" to "دوري الأبطال", "eng.1" to "الإنجليزي", "esp.1" to "الإسباني",
    "ita.1" to "الإيطالي", "ger.1" to "الألماني", "fra.1" to "الفرنسي", "ksa.1" to "روشن", "uefa.europa" to "الأوروبي",
    "eng.fa" to "كأس إنجلترا", "esp.copa_del_rey" to "كأس الملك", "ksa.kings.cup" to "كأس خادم الحرمين",
    "egy.1" to "الدوري المصري", "caf.champions" to "أبطال أفريقيا", "caf.confed" to "الكونفدرالية الأفريقية",
    "afc.champions" to "أبطال آسيا للنخبة", "afc.cup" to "أبطال آسيا 2", "fifa.world" to "كأس العالم",
    "uefa.euro" to "أمم أوروبا", "conmebol.america" to "كوبا أمريكا", "caf.nations" to "أمم أفريقيا",
    "afc.asian.cup" to "كأس آسيا", "fifa.worldq.uefa" to "تصفيات أوروبا", "fifa.worldq.afc" to "تصفيات آسيا",
    "fifa.worldq.caf" to "تصفيات أفريقيا", "fifa.worldq.conmebol" to "تصفيات أمريكا الجنوبية",
    "uefa.nations" to "دوري الأمم", "fifa.friendly" to "ودية دولية")
val top = listOf("uefa.champions", "eng.1", "esp.1", "ita.1", "fifa.world")
val arabComps = setOf("ksa.1", "ksa.kings.cup", "egy.1", "caf.champions", "caf.confed", "afc.champions", "afc.cup")
private val nations = setOf("fifa.world", "uefa.euro", "conmebol.america", "caf.nations", "afc.asian.cup")
fun international(s: String) = s in nations || s.startsWith("fifa.worldq") || s == "uefa.nations" || s == "fifa.friendly"
private val arabTeams = "Saudi Arabia,Egypt,Morocco,Algeria,Tunisia,Iraq,Qatar,United Arab Emirates,Jordan,Oman,Bahrain,Kuwait,Lebanon,Syria,Palestine,Yemen,Libya,Sudan,Mauritania,Somalia,Djibouti,Comoros".split(",")
private val bigClubs = "Real Madrid,Barcelona,Atlético Madrid,Manchester City,Manchester United,Liverpool,Arsenal,Chelsea,Tottenham Hotspur,Bayern Munich,Borussia Dortmund,Juventus,Internazionale,AC Milan,Napoli,Paris Saint-Germain,Al Hilal,Al Nassr,Al Ittihad,Al Ahly,Zamalek".split(",")

class Game(val f: List<String>) {
    val league get() = f[0]
    val time get() = f[1].toLong()
    val home get() = f[2]
    val away get() = f[3]
    val homeScore get() = f[4]
    val awayScore get() = f[5]
    val state get() = f[6]
    val clock get() = f[7]
    val homeLogo get() = f[8]
    val awayLogo get() = f[9]
    val stage get() = f[10]
}
fun isArab(g: Game) = g.league in arabComps || (international(g.league) && (g.home in arabTeams || g.away in arabTeams))
fun importance(g: Game): Int {
    val cups = nations + listOf("uefa.champions", "uefa.europa", "eng.fa", "esp.copa_del_rey", "ksa.kings.cup", "caf.champions", "afc.champions")
    val knockout = listOf("round-of", "quarterfinal", "semifinal", "knockout").any { it in g.stage }
    return when {
        g.stage == "final" && g.league in cups -> 3
        g.league in nations || (g.league == "uefa.champions" && knockout) -> 2
        g.home in bigClubs && g.away in bigClubs -> 1
        else -> 0
    }
}

class Channel(val name: String, val url: String, val group: String, val logo: String)
var known = listOf<Channel>()

fun open(url: String) = (URL(url).openConnection() as HttpURLConnection).apply {
    connectTimeout = 10_000
    readTimeout = 20_000
}
private fun text(url: String) = open(url).inputStream.bufferedReader().use { it.readText() }
private fun JSONArray.objects() = (0 until length()).map { getJSONObject(it) }
private const val ESPN = "https://site.api.espn.com/apis"

fun fetchGames(slug: String): List<Game> {
    val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
    val day = SimpleDateFormat("yyyyMMdd", Locale.US)
    val now = System.currentTimeMillis()
    val range = day.format(now - 86_400_000L) + "-" + day.format(now + 7 * 86_400_000L)
    val url = "$ESPN/site/v2/sports/soccer/$slug/scoreboard?dates=$range&limit=200"
    return JSONObject(text(url)).getJSONArray("events").objects().map { e ->
            val sides = e.getJSONArray("competitions").getJSONObject(0).getJSONArray("competitors").objects()
            val h = sides.first { it.getString("homeAway") == "home" }
            val a = sides.first { it.getString("homeAway") == "away" }
            val ht = h.getJSONObject("team")
            val at = a.getJSONObject("team")
            val status = e.getJSONObject("status")
            Game(listOf(slug, iso.parse(e.getString("date").take(16))!!.time.toString(),
                ht.getString("displayName"), at.getString("displayName"), h.optString("score", "0"), a.optString("score", "0"),
                status.getJSONObject("type").getString("state"), status.optString("displayClock"),
                ht.optString("logo"), at.optString("logo"), e.optJSONObject("season")?.optString("slug") ?: ""))
    }
}

class Standing(val title: String, val logo: String?, val points: String, val meta: String)
fun fetchTable(slug: String): List<Standing> {
    val groups = JSONObject(text("$ESPN/v2/sports/soccer/$slug/standings")).getJSONArray("children").objects()
    return groups.flatMap { g ->
        listOf(Standing(g.optString("name"), null, "", "")) +
            g.getJSONObject("standings").getJSONArray("entries").objects().map { r ->
                val stats = r.getJSONArray("stats").objects()
                fun stat(n: String) = stats.firstOrNull { it.optString("name") == n }?.optString("displayValue") ?: "-"
                val team = r.getJSONObject("team")
                Standing("${stat("rank")}. ${team.getString("displayName")}",
                    team.optJSONArray("logos")?.optJSONObject(0)?.optString("href"), stat("points"), "لعب ${stat("gamesPlayed")}")
            }
    }
}

private fun xtream(): List<Channel> {
    val host = BuildConfig.HOST.trim().trimEnd('/')
    fun enc(s: String) = URLEncoder.encode(s, "UTF-8").replace("+", "%20")
    val user = enc(BuildConfig.XUSER)
    val pass = enc(BuildConfig.PASS)
    fun api(action: String) = JSONArray(text("$host/player_api.php?username=$user&password=$pass&action=$action")).objects()
    val cats = api("get_live_categories").associate { it.optString("category_id") to it.optString("category_name") }
    return api("get_live_streams").map {
        Channel(it.optString("name"), "$host/live/$user/$pass/${it.optString("stream_id")}.m3u8",
            cats[it.optString("category_id")] ?: "أخرى", it.optString("stream_icon"))
    }
}

private fun m3u(url: String): List<Channel> {
    val out = ArrayList<Channel>()
    var info: String? = null
    fun attr(k: String) = Regex("$k=\"([^\"]*)\"").find(info!!)?.groupValues?.get(1) ?: ""
    open(url.trim()).inputStream.bufferedReader().useLines { lines ->
        for (raw in lines) {
            val line = raw.trim()
            if (line.startsWith("#EXTINF")) info = line
            else if (info != null && line.isNotEmpty() && !line.startsWith("#")) {
                out.add(Channel(info!!.substringAfterLast(',').trim(), line, attr("group-title").ifEmpty { "أخرى" }, attr("tvg-logo")))
                info = null
            }
        }
    }
    return out
}

// One source only: M3U if Xtream fails, public list only when no server is configured
fun fetchChannels(): List<Channel> {
    fun attempt(source: () -> List<Channel>) = try { source() } catch (_: Exception) { emptyList() }
    var out = if (BuildConfig.HOST.isNotEmpty()) attempt { xtream() } else emptyList()
    if (out.isEmpty() && BuildConfig.M3U.isNotEmpty()) out = attempt { m3u(BuildConfig.M3U) }
    if (BuildConfig.HOST.isEmpty() && BuildConfig.M3U.isEmpty())
        out = attempt { m3u("https://iptv-org.github.io/iptv/categories/sports.m3u") }
    return out.distinctBy { it.url }
}

fun score(c: Channel): Int {
    val n = c.name.lowercase()
    return when {
        "bein" in n || "بين" in n -> 100
        n.any { it in '\u0600'..'\u06FF' } -> 80
        listOf("ssc", "on time", "on sport").any { it in n } -> 70
        "sport" in n || "football" in n -> 40
        else -> 10
    }
}
