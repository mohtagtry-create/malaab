package com.malaab.lite

import android.animation.*
import android.app.Activity
import android.content.Intent
import android.graphics.*
import android.graphics.drawable.*
import android.os.*
import android.text.*
import android.util.LruCache
import android.view.*
import android.view.animation.OvershootInterpolator
import android.widget.*
import androidx.swiperefreshlayout.widget.SwipeRefreshLayout
import org.json.JSONArray
import java.io.File
import java.net.HttpURLConnection
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.concurrent.thread

private const val BG = 0xFF0A1022.toInt()
private const val PANEL = 0xFF151E3A.toInt()
private const val GOLD = 0xFFFFC53D.toInt()
private const val MUTED = 0xFFA9B3D6.toInt()

class Item(val a: String, val meta: String = "", val logoA: String? = null, val sa: String = "",
           val b: String? = null, val logoB: String? = null, val sb: String = "", val kind: Int = 0,
           val hold: (() -> Unit)? = null, val click: (() -> Unit)? = null)
private class Line(val box: View, val logo: ImageView, val name: TextView, val score: TextView)
private class Holder(val card: View, val meta: TextView, val a: Line, val b: Line)

class MainActivity : Activity() {
    private val io = Executors.newFixedThreadPool(4)
    private val images = Executors.newFixedThreadPool(3)
    private val cache = LruCache<String, Bitmap>(200)
    private val ui = Handler(Looper.getMainLooper())
    private val prefs by lazy { getSharedPreferences("m", MODE_PRIVATE) }
    private val games = HashMap<String, List<Game>>()
    private val tables = HashMap<String, List<Item>>()
    private var items = listOf<Item>()
    private var page = 0
    private var chip = 0
    private var group: String? = null
    private var comp: String? = null
    private var picking: String? = null
    private var chipKey = ""
    private var busy = false
    private var loading = false
    private var lastGames = 0L
    private var lastChannels = 0L
    private var sortedFrom: List<Channel>? = null
    private var sorted = listOf<Channel>()
    private lateinit var search: EditText
    private lateinit var chips: LinearLayout
    private lateinit var chipScroll: View
    private lateinit var list: ListView
    private lateinit var nav: LinearLayout
    private val redraw = Runnable { render() }

    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
    private fun shape(color: Int, r: Int = 20) = GradientDrawable().apply { setColor(color); cornerRadius = dp(r).toFloat() }
    private fun label(size: Float, color: Int = Color.WHITE) = TextView(this).apply {
        textSize = size
        setTextColor(color)
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }
    private fun scale(to: Float) = ObjectAnimator.ofPropertyValuesHolder(null as Any?,
        PropertyValuesHolder.ofFloat(View.SCALE_X, to), PropertyValuesHolder.ofFloat(View.SCALE_Y, to))
    private fun springy(v: View) {
        v.stateListAnimator = StateListAnimator().apply {
            addState(intArrayOf(android.R.attr.state_pressed), scale(0.95f).setDuration(90))
            addState(intArrayOf(), scale(1f).setDuration(350).apply { interpolator = OvershootInterpolator(3f) })
        }
    }
    private fun pill(text: String, on: Boolean, click: () -> Unit) = label(13f, if (on) BG else MUTED).apply {
        this.text = text
        gravity = Gravity.CENTER
        background = shape(if (on) GOLD else PANEL)
        setPadding(dp(14), dp(10), dp(14), dp(10))
        isClickable = true
        springy(this)
        setOnClickListener { click() }
    }

    private fun image(view: ImageView, url: String?) {
        view.visibility = if (url.isNullOrEmpty()) View.GONE else View.VISIBLE
        view.tag = url
        view.setImageDrawable(null)
        if (url.isNullOrEmpty()) return
        cache.get(url)?.let { view.setImageBitmap(it); return }
        images.execute {
            try {
                val bytes = open(url).inputStream.use { it.readBytes() }
                val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
                o.inJustDecodeBounds = false
                o.inSampleSize = maxOf(1, o.outWidth / 96)
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o) ?: return@execute
                cache.put(url, bitmap)
                ui.post { if (view.tag == url) view.setImageBitmap(bitmap) }
            } catch (_: Exception) {}
        }
    }

    private fun create(): View {
        val card = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val meta = label(12f, MUTED)
        card.addView(meta)
        fun line(): Line {
            val box = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(4), 0, dp(4)) }
            val logo = ImageView(this)
            val name = label(16f).apply { setPadding(dp(10), 0, dp(10), 0) }
            val score = label(18f, GOLD)
            box.addView(logo, dp(28), dp(28))
            box.addView(name, LinearLayout.LayoutParams(0, -2, 1f))
            box.addView(score)
            card.addView(box)
            return Line(box, logo, name, score)
        }
        return FrameLayout(this).apply {
            setPadding(dp(12), dp(4), dp(12), dp(4))
            addView(card)
            tag = Holder(card, meta, line(), line())
            springy(this)
        }
    }

    private val adapter = object : BaseAdapter() {
        override fun getCount() = items.size
        override fun getItem(i: Int) = items[i]
        override fun getItemId(i: Int) = i.toLong()
        override fun getView(i: Int, old: View?, parent: ViewGroup): View {
            val v = old ?: create()
            val h = v.tag as Holder
            val it = items[i]
            h.meta.text = it.meta
            h.meta.visibility = if (it.meta.isEmpty()) View.GONE else View.VISIBLE
            fun fill(l: Line, name: String?, logo: String?, score: String) {
                l.box.visibility = if (name == null) View.GONE else View.VISIBLE
                l.name.text = name
                l.name.textSize = if (it.kind == 0) 16f else 19f
                l.score.text = score
                image(l.logo, logo)
            }
            fill(h.a, it.a, it.logoA, it.sa)
            fill(h.b, it.b, it.logoB, it.sb)
            h.card.background = when (it.kind) {
                1 -> null
                2 -> GradientDrawable(GradientDrawable.Orientation.TL_BR, intArrayOf(0xFF34467F.toInt(), PANEL)).apply { cornerRadius = dp(26).toFloat() }
                else -> shape(PANEL)
            }
            val pad = dp(if (it.kind == 2) 18 else 12)
            h.card.setPadding(pad, pad, pad, pad)
            return v
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        try { android.net.http.HttpResponseCache.install(File(cacheDir, "http"), 20L shl 20) } catch (_: Exception) {}
        leagues.keys.forEach { s ->
            prefs.getString("g2_$s", null)?.let { saved ->
                val a = JSONArray(saved)
                games[s] = (0 until a.length()).map { i -> a.getJSONArray(i).let { g -> Game((0 until g.length()).map { g.getString(it) }) } }
            }
        }
        thread { readChannels() }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setBackgroundColor(BG)
        }
        search = EditText(this).apply {
            hint = "ابحث عن قناة أو فريق أو بطولة"
            setSingleLine()
            setTextColor(Color.WHITE)
            setHintTextColor(MUTED)
            addTextChangedListener(object : TextWatcher {
                override fun afterTextChanged(s: Editable?) = render()
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            })
        }
        chips = LinearLayout(this).apply { setPadding(dp(8), dp(8), dp(8), dp(4)) }
        chipScroll = HorizontalScrollView(this).apply { addView(chips); isHorizontalScrollBarEnabled = false }
        list = ListView(this).apply {
            divider = null
            selector = ColorDrawable(Color.TRANSPARENT)
            setOnItemClickListener { _, _, i, _ -> items[i].click?.invoke() }
            setOnItemLongClickListener { _, _, i, _ -> items[i].hold?.invoke(); true }
        }
        list.adapter = adapter
        val swipe = SwipeRefreshLayout(this)
        swipe.addView(list)
        swipe.setOnRefreshListener {
            refreshGames(true)
            loadChannels()
            tables.clear()
            render()
            ui.postDelayed({ swipe.isRefreshing = false }, 1500)
        }
        nav = LinearLayout(this).apply { setPadding(dp(6), dp(6), dp(6), dp(6)) }
        root.addView(search)
        root.addView(chipScroll)
        root.addView(swipe, LinearLayout.LayoutParams(-1, 0, 1f))
        root.addView(nav)
        setContentView(root)
        go(0)
    }

    private val tick = object : Runnable {
        override fun run() {
            val now = System.currentTimeMillis()
            val file = File(filesDir, "channels")
            if (now - lastChannels >= 600_000 && (!file.exists() || now - file.lastModified() >= 21_600_000)) loadChannels()
            if (now - lastGames >= 600_000) refreshGames()
            else games.filterValues { l -> l.any { it.state == "in" || (it.state == "pre" && it.time <= now) } }.keys.forEach(::fetch)
            ui.postDelayed(this, 60_000)
        }
    }
    override fun onResume() { super.onResume(); ui.post(tick) }
    override fun onPause() { super.onPause(); ui.removeCallbacks(tick) }
    override fun onDestroy() { super.onDestroy(); io.shutdownNow(); images.shutdownNow() }

    // Leagues with no matches this week are checked every 6 hours only
    private fun refreshGames(force: Boolean = false) {
        lastGames = System.currentTimeMillis()
        leagues.keys.forEach {
            val ttl = if (games[it]?.isEmpty() == true) 21_600_000L else 600_000L
            if (force || lastGames - prefs.getLong("t_$it", 0) >= ttl) fetch(it)
        }
    }
    private fun fetch(slug: String) {
        io.execute {
            try {
                val result = fetchGames(slug)
                prefs.edit().putString("g2_$slug", JSONArray(result.map { JSONArray(it.f) }).toString()).putLong("t_$slug", System.currentTimeMillis()).apply()
                ui.post {
                    games[slug] = result
                    if (page == 0 || comp != null) { ui.removeCallbacks(redraw); ui.postDelayed(redraw, 200) }
                }
            } catch (_: Exception) {}
        }
    }

    private fun readChannels() {
        try {
            val a = JSONArray(File(filesDir, "channels").readText())
            val cached = (0 until a.length()).map { val c = a.getJSONArray(it); Channel(c.getString(0), c.getString(1), c.getString(2), c.getString(3)) }
            ui.post { if (known.isEmpty()) { known = cached; if (page >= 2) render() } }
        } catch (_: Exception) {}
    }
    private fun loadChannels() {
        if (loading) return
        loading = true
        lastChannels = System.currentTimeMillis()
        thread {
            val result = fetchChannels()
            if (result.isNotEmpty()) try {
                File(filesDir, "channels").writeText(JSONArray(result.map { JSONArray(listOf(it.name, it.url, it.group, it.logo)) }).toString())
            } catch (_: Exception) {}
            ui.post {
                loading = false
                if (result.isNotEmpty()) known = result
                if (page >= 2) render()
            }
        }
    }

    private fun go(p: Int) {
        page = p
        chip = 0
        group = null
        comp = null
        picking = null
        search.setText("")
        show()
    }
    private fun show() {
        render()
        list.setSelection(0)
        list.alpha = 0f
        list.translationY = dp(30).toFloat()
        list.animate().alpha(1f).translationY(0f).setDuration(350).setInterpolator(OvershootInterpolator()).start()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (comp != null) { comp = null; chip = 0; show() }
        else if (page != 0) go(0)
        else super.onBackPressed()
    }

    private fun setChips(names: List<String>, selected: Int, pick: (Int) -> Unit) {
        chipScroll.visibility = if (names.isEmpty()) View.GONE else View.VISIBLE
        val key = "$page$comp$selected$names"
        if (key == chipKey) return
        chipKey = key
        chips.removeAllViews()
        names.forEachIndexed { i, n ->
            chips.addView(pill(n, i == selected) { pick(i) }, LinearLayout.LayoutParams(-2, -2).apply { setMargins(dp(4), 0, dp(4), 0) })
        }
    }

    private fun render() {
        search.visibility = if (page == 0 || comp != null) View.GONE else View.VISIBLE
        nav.removeAllViews()
        listOf("المباريات", "البطولات", "القنوات", "المفضلة", "بحث").forEachIndexed { i, n ->
            nav.addView(pill(n, i == page) { go(i) }, LinearLayout.LayoutParams(0, -2, 1f))
        }
        val q = search.text.toString().trim()
        val slug = comp
        items = if (slug != null) {
            setChips(listOf("المباريات", "الترتيب"), chip) { chip = it; show() }
            if (chip == 0) matches(games[slug].orEmpty()) else table(slug)
        } else when (page) {
            0 -> filtered()
            1 -> { setChips(emptyList(), 0) {}; competitions(q) }
            2 -> channelPage(q)
            3 -> {
                setChips(emptyList(), 0) {}
                val fav = prefs.getStringSet("fav", emptySet())!!
                known.filter { it.name in fav && it.name.contains(q, true) }.map(::channelItem)
            }
            else -> {
                setChips(emptyList(), 0) {}
                if (q.isEmpty()) listOf(Item("اكتب اسم قناة أو فريق (بالإنجليزي) أو بطولة", kind = 1))
                else games.values.flatten().filter { "${it.home} ${it.away} ${leagues[it.league]}".contains(q, true) }.take(8).map { gameItem(it) } +
                    known.filter { "${it.name} ${it.group}".contains(q, true) }.take(30).map(::channelItem)
            }
        }
        if (items.isEmpty()) items = listOf(Item(if (loading) "جارٍ التحميل…" else "لا يوجد شيء للعرض", kind = 1))
        adapter.notifyDataSetChanged()
    }

    private fun filtered(): List<Item> {
        val filters = mutableListOf<Pair<String, (Game) -> Boolean>>("الكل" to { true }, "العربية" to ::isArab, "الدولية" to { international(it.league) })
        leagues.keys.take(10).forEach { s -> filters.add(leagues[s]!! to { g: Game -> g.league == s }) }
        setChips(filters.map { it.first }, chip) { chip = it; show() }
        return matches(games.values.flatten().filter(filters[chip].second))
    }

    private fun day(t: Long): String {
        val f = SimpleDateFormat("yyyyMMdd", Locale.US)
        val now = System.currentTimeMillis()
        return when (f.format(t)) {
            f.format(now) -> "اليوم"
            f.format(now + 86_400_000L) -> "غداً"
            f.format(now - 86_400_000L) -> "أمس"
            else -> SimpleDateFormat("EEEE d/M", Locale("ar")).format(t)
        }
    }

    private fun gameItem(g: Game, kind: Int = 0): Item {
        val status = when (g.state) {
            "in" -> "🔴 مباشر ${g.clock}"
            "post" -> "انتهت، ${day(g.time)}"
            else -> "${day(g.time)} ${SimpleDateFormat("H:mm", Locale.US).format(g.time)}"
        }
        val played = g.state != "pre"
        return Item(g.home, "${leagues[g.league]}  $status", g.homeLogo, if (played) g.homeScore else "",
            g.away, g.awayLogo, if (played) g.awayScore else "", kind, hold = { pickFor(g) }) { watch(g) }
    }

    private fun matches(all: List<Game>): List<Item> {
        val now = System.currentTimeMillis()
        val f = SimpleDateFormat("yyyyMMdd", Locale.US)
        fun order(dir: Int) = compareBy<Game> { dir * f.format(it.time).toInt() }.thenByDescending { importance(it) }.thenBy { it.time }
        val shown = all.filter { it.time in (now - 2 * 86_400_000L)..(now + 8 * 86_400_000L) }
        val live = shown.filter { it.state == "in" }.sortedWith(order(1))
        val next = shown.filter { it.state == "pre" }.sortedWith(order(1))
        val done = shown.filter { it.state == "post" }.sortedWith(order(-1))
        val first = live.firstOrNull() ?: next.firstOrNull()
        val out = ArrayList<Item>()
        first?.let { out.add(gameItem(it, 2)) }
        live.filter { it !== first }.forEach { out.add(gameItem(it)) }
        var last = ""
        next.filter { it !== first }.forEach {
            if (day(it.time) != last) { last = day(it.time); out.add(Item(last, kind = 1)) }
            out.add(gameItem(it))
        }
        if (done.isNotEmpty()) out.add(Item("آخر النتائج", kind = 1))
        done.forEach { out.add(gameItem(it)) }
        return out
    }

    private fun competitions(q: String): List<Item> {
        val sections = listOf<Pair<String, (String) -> Boolean>>("الأهم" to { it in top }, "العربية" to { it in arabComps },
            "المنتخبات" to ::international, "أوروبا" to { it !in top && it !in arabComps && !international(it) })
        return sections.flatMap { (title, match) ->
            val found = leagues.keys.filter { match(it) && leagues[it]!!.contains(q) }
            if (found.isEmpty()) emptyList() else listOf(Item(title, kind = 1)) + found.map { s ->
                Item("🏆  ${leagues[s]}") { comp = s; chip = 0; show() }
            }
        }
    }

    private fun table(slug: String): List<Item> {
        tables[slug]?.let { return it }
        tables[slug] = listOf(Item("جارٍ التحميل…", kind = 1))
        thread {
            val rows = try {
                fetchTable(slug).map { Item(it.title, it.meta, it.logo, it.points, kind = if (it.logo == null && it.points.isEmpty()) 1 else 0) } +
                    Item("المصدر: ESPN", kind = 1)
            } catch (_: Exception) { listOf(Item("الترتيب غير متاح", kind = 1)) }
            ui.post { tables[slug] = rows; if (comp == slug) render() }
        }
        return tables[slug]!!
    }

    private fun channelPage(q: String): List<Item> {
        val sport = Regex("sport|bein|رياض", RegexOption.IGNORE_CASE)
        val groups = known.map { it.group }.distinct()
        val names = listOf("الكل", "الأخيرة") + groups
        val selected = group?.let { names.indexOf(it) }?.coerceAtLeast(0) ?: 0
        setChips(names, selected) { group = if (it == 0) null else names[it]; show() }
        val recent = prefs.getString("recent", "")!!.split("\n")
        val base = when (group) {
            null -> {
                if (sortedFrom !== known) {
                    sortedFrom = known
                    sorted = known.sortedByDescending { sport.containsMatchIn("${it.group} ${it.name}") }
                }
                sorted
            }
            "الأخيرة" -> recent.mapNotNull { n -> known.firstOrNull { it.name == n } }
            else -> known.filter { it.group == group }
        }
        return base.filter { it.name.contains(q, true) }.map(::channelItem)
    }

    private fun channelItem(c: Channel): Item {
        val fav = prefs.getStringSet("fav", emptySet())!!
        return Item(c.name, c.group, c.logo, if (c.name in fav) "★" else "☆", hold = {
            prefs.edit().putStringSet("fav", if (c.name in fav) fav - c.name else fav + c.name).apply()
            render()
        }) {
            picking?.let { prefs.edit().putString("m_$it", c.name).apply() }
            picking = null
            play(c)
        }
    }

    private fun toast(t: String) = Toast.makeText(this, t, Toast.LENGTH_SHORT).show()
    private fun key(g: Game) = "${g.home}|${g.away}|${g.time}"
    private fun pickFor(g: Game) {
        go(2)
        picking = key(g)
        search.setText("bein")
        toast("اختر القناة الناقلة")
    }
    private fun watch(g: Game) {
        if (busy) return
        val all = known
        if (all.isEmpty()) return toast("القنوات لم تُحمّل بعد")
        all.firstOrNull { it.name == prefs.getString("m_${key(g)}", null) }?.let { return play(it) }
        busy = true
        toast("أجلب القناة الناقلة…")
        thread {
            val (published, found) = findBroadcast(g, all)
            ui.post {
                busy = false
                if (isDestroyed) return@post
                if (found.isNotEmpty()) play(found.first())
                else {
                    pickFor(g)
                    toast(if (published == null) "لم أجد القناة الناقلة لهذه المباراة" else "الناقلة: $published، وغير موجودة عندك")
                }
            }
        }
    }
    private fun play(c: Channel) {
        val recent = listOf(c.name) + prefs.getString("recent", "")!!.split("\n").filter { it != c.name }
        prefs.edit().putString("recent", recent.take(30).joinToString("\n")).apply()
        startActivity(Intent(this, PlayerActivity::class.java).putExtra("url", c.url).putExtra("name", c.name))
    }
}
