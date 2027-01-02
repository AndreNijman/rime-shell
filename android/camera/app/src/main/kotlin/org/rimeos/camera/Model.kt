package org.rimeos.camera

import android.Manifest
import android.app.Application
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.hardware.Sensor as Mover
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.OrientationEventListener
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import java.util.concurrent.Executors
import kotlin.math.abs

class App : Application() {
    val model by lazy { Model(this) }
}

/** All that the app knows, for the screens to show. Changed on the main thread only. */
class Model(private val app: App) {
    private val main = Handler(Looper.getMainLooper())
    private val aside = Executors.newSingleThreadExecutor()
    private val kept = app.getSharedPreferences("camera", Context.MODE_PRIVATE)
    fun allowed(what: String) = app.checkSelfPermission(what) == PackageManager.PERMISSION_GRANTED

    // ── Kept from one day to the next ───────────────────────────────────────
    private fun words(key: String, usual: String) = mutableStateOf(kept.getString(key, usual) ?: usual)
    private fun yes(key: String, usual: Boolean) = mutableStateOf(kept.getBoolean(key, usual))
    private val shape_ = words("shape", "4:3"); private val filmShape_ = words("film_shape", "16:9"); private val raw_ = words("raw", ""); private val look_ = words("look", ""); private val mic_ = words("mic", "")
    private val grid_ = yes("grid", false); private val counts_ = yes("counts", false); private val zebra_ = yes("zebra", false); private val peaking_ = yes("peaking", false); private val steady_ = yes("steady", true); private val matching_ = yes("matching", true); private val calm_ = yes("calm", true)
    private val timer_ = mutableIntStateOf(kept.getInt("timer", 0)); private val lines_ = mutableIntStateOf(kept.getInt("lines", 1080)); private val rate_ = mutableIntStateOf(kept.getInt("rate", 30)); private val seconds_ = mutableIntStateOf(kept.getInt("seconds", 4))
    private val strength_ = mutableFloatStateOf(kept.getFloat("strength", 1f))
    private val liked_ = mutableStateOf(kept.getStringSet("liked", emptySet())!!.toSet())

    var shape by shape_; private set
    var filmShape by filmShape_; private set
    val raw by raw_
    val look by look_
    val mic by mic_
    val grid by grid_
    val counts by counts_
    val zebra by zebra_
    val peaking by peaking_
    val steady by steady_
    val matching by matching_
    val calm by calm_
    val timer by timer_
    val lines by lines_
    val rate by rate_
    val seconds by seconds_
    val strength by strength_
    val liked by liked_
    private val recent_ = mutableStateOf((kept.getString("recent", "") ?: "").split('\n').filter { it != "" })
    val recent by recent_
    private val from_ = words("from", "")
    /** The place in the catalogue it was chosen from: the row of looks shows the others there. */
    val from by from_
    fun chooseFrom(place: String) { from_.value = place; keep("from", place) }
    private fun keep(key: String, v: Any) = kept.edit { when (v) { is String -> putString(key, v); is Boolean -> putBoolean(key, v); is Int -> putInt(key, v); is Float -> putFloat(key, v) } }
    fun chooseShape(v: String) { if (film) { filmShape = v; keep("film_shape", v) } else { shape = v; keep("shape", v) }; changed() }
    fun chooseRaw(v: String) { raw_.value = v; keep("raw", v) }
    fun chooseLook(v: String) { if (v != "") { recent_.value = (listOf(v) + recent_.value.filter { it != v }).take(18); keep("recent", recent_.value.joinToString("\n")) }; look_.value = v; strength_.floatValue = 1f; keep("look", v); keep("strength", 1f); changed() }
    fun chooseStrength(v: Float) { strength_.floatValue = v; keep("strength", v); changed() }
    fun chooseMic(v: String) { mic_.value = v; keep("mic", v) }
    fun chooseGrid(v: Boolean) { grid_.value = v; keep("grid", v) }
    fun chooseCounts(v: Boolean) { counts_.value = v; keep("counts", v); changed() }
    fun chooseZebra(v: Boolean) { zebra_.value = v; keep("zebra", v); changed() }
    fun choosePeaking(v: Boolean) { peaking_.value = v; keep("peaking", v); changed() }
    fun chooseSteady(v: Boolean) { steady_.value = v; keep("steady", v); changed() }
    fun chooseMatching(v: Boolean) { matching_.value = v; keep("matching", v) }
    fun chooseCalm(v: Boolean) { calm_.value = v; keep("calm", v); changed() }
    fun chooseTimer(v: Int) { timer_.intValue = v; keep("timer", v) }
    fun chooseLines(v: Int) { lines_.intValue = v; keep("lines", v); if (v > 1080 && rate_.intValue >= 120) { rate_.intValue = 30; keep("rate", 30) }; changed() }
    fun chooseRate(v: Int) { rate_.intValue = v; keep("rate", v); changed() }
    fun chooseSeconds(v: Int) { seconds_.intValue = v; keep("seconds", v) }
    fun like(id: String) { liked_.value = if (id in liked_.value) liked_.value - id else liked_.value + id; kept.edit { putStringSet("liked", liked_.value) } }

    // ── For now ─────────────────────────────────────────────────────────────
    var mode by mutableStateOf(Mode.Photo); private set
    var front by mutableStateOf(false); private set
    var zoom by mutableFloatStateOf(1f); private set
    var ev by mutableStateOf(0.0); private set
    var shutter by mutableStateOf(0.0); private set
    var iso by mutableStateOf(0.0); private set
    var kelvin by mutableStateOf(0.0); private set
    var distance by mutableStateOf(-1.0); private set
    var locked by mutableStateOf(false); private set
    var spot by mutableStateOf<Pair<Float, Float>?>(null); private set       // on the card, 0 to 1
    var lapse by mutableIntStateOf(1)
    var trails by mutableStateOf(false)
    var torch by mutableStateOf(false); private set
    private val lamp_ = words("flash", "off")
    val lamp by lamp_
    fun chooseLamp(v: String) { lamp_.value = v; keep("flash", v) }
    /** Where a flash helps: not where many long frames are taken on purpose. */
    val flashes: Boolean get() = (mode == Mode.Photo || mode == Mode.Pro) && (flash() || front)
    var glow by mutableStateOf(false); private set
    private var spotAt = 0
    var turn by mutableIntStateOf(0); private set                            // how the phone is held, clockwise
    val film get() = mode == Mode.Video
    val aspect get() = if (film) filmShape else shape

    var now by mutableStateOf(Now()); private set
    var error by mutableStateOf(""); private set
    var notice by mutableStateOf(""); private set
    var noticeAt by mutableIntStateOf(0); private set
    var progress by mutableFloatStateOf(-1f); private set
    var blinks by mutableIntStateOf(0); private set
    var developing by mutableIntStateOf(0); private set
    var filming by mutableStateOf(false); private set
    var filmed by mutableStateOf(0.0); private set
    var loud by mutableStateOf(listOf<Float>()); private set
    var histogram by mutableStateOf(FloatArray(48)); private set
    val tiles = mutableStateMapOf<String, Bitmap>()
    var tilesWanted: List<String> = emptyList()
    var taken by mutableStateOf(listOf<Taken>()); private set
    private val looks_ = mutableStateOf(listOf<Look>())
    /** All that can be chosen. Their kinds follow, worked out beside everything else. */
    var looks: List<Look>
        get() = looks_.value
        private set(v) { looks_.value = v; sorter.execute { if (v === looks_.value) Looks(app).kinds(v) { k -> main.post { if (v === looks) kinds = k } }; android.util.Log.i("RimeCamera", "looks: ${v.size} sorted") } }
    var kinds by mutableStateOf(mapOf<String, Int>()); private set
    private val sorter = Executors.newSingleThreadExecutor { r -> Thread(r, "kinds").apply { priority = Thread.MIN_PRIORITY } }
    var adding by mutableStateOf(false); private set
    var mics by mutableStateOf(listOf<Mic>()); private set
    val lates = mutableStateMapOf<String, Int>()
    /** For another app that asked for a picture: what came of it goes back there. */
    var asked: ((Uri) -> Unit)? = null

    fun say(w: String) { notice = w; noticeAt++ }

    // Found out once for each version of the phone's system, whose graphics driver may have become quicker.
    private val heavy = "heavy.${android.os.Build.DISPLAY}"
    private val fast = Fast(kept)
    private val finder = Finder(object : Finder.Told {
        override fun small(picture: Bitmap) { seen(picture) }
        override fun failed(why: String) { main.post { if (this@Model.now.ready) say(why) else error = why } }
        override fun tooBig(points: Int) { kept.edit { putInt(heavy, points) } }
        override fun sees() { main.post { error = "" } }
    })
    init { finder.tooBig = kept.getInt(heavy, Int.MAX_VALUE) }
    internal val sensor = Sensor(app, finder, fast, object : Sensor.Told {
        override fun notFast() { main.post { say("This phone doesn't give other apps 4K at 60. It films at 30 now."); chooseRate(30) } }
        override fun now(n: Now) { main.post { this@Model.now = n; if (n.ready) error = "" } }
        override fun failed(why: String) { Trouble.note(why); main.post { if (this@Model.now.ready) say(why) else error = why } }
        override fun progress(p: Float) { main.post { if (p == 0f) { blinks++ }; progress = p } }
        override fun glow(on: Boolean) { main.post { glow = on } }
        override fun taken(name: String) { main.post { Maker.hurry(app, onScreen); count(); Maker.start(app) } }
        override fun finished(name: String, jpeg: ByteArray, wish: Wish) { aside.execute { val r = runCatching { Maker.dress(app, name, jpeg, wish) }; main.post { r.onSuccess { done(it) }.onFailure { Trouble.note("no photo", it); say("The photo couldn't be saved.") } } } }
    })
    val lenses get() = sensor.lenses
    fun report() = Trouble.report(app, lenses, "$mode, $now, ${"%.1f".format(java.util.Locale.ROOT, finder.took)} ms a picture, ${"%.1f".format(java.util.Locale.ROOT, finder.rate)} a second, noise out ${finder.calming}${finder.cost}, the last flash ${sensor.flashed.ifEmpty { "none" }}, ${shownError()}" + fast.report().joinToString("") { "\n$it" })
    private fun shownError() = if (error == "") "no error shown" else "shows \"$error\""
    val lens get() = lenses.of(zoom, front)
    val stops = stops(lenses.back.map { it.zoom }).filter { it <= lenses.most }
    val fine: Boolean get() = lens?.films(2160, 30) == true
    val fineFast: Boolean get() = lens?.let { it.mightFast() && fast.way(it.open) != Fast.NONE } == true
    val quick: Boolean get() = lens?.quick != null
    val slow get() = film && rate >= 120 && quick && lapse == 1
    var onScreen = false; private set
    private var hidden = false

    init {
        for ((k, v) in kept.all) if (k.startsWith("late.") && v is Int) lates[k.removePrefix("late.")] = v
        // What came of it, from the process that makes photos.
        ContextCompat.registerReceiver(app, object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) { i.getStringExtra("why")?.let(::say); done(i.getStringExtra("uri")?.let(Uri::parse)) }
        }, IntentFilter(Maker.MADE), ContextCompat.RECEIVER_NOT_EXPORTED)
        app.getSystemService(AudioManager::class.java).registerAudioDeviceCallback(object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(d: Array<out AudioDeviceInfo>) { mics = mics(app) }
            override fun onAudioDevicesRemoved(d: Array<out AudioDeviceInfo>) { mics = mics(app) }
        }, main)
        aside.execute { val l = Looks(app).all(); main.post { looks = l; if (l.none { it.id == look }) chooseLook("") } }
        refresh(); count()
    }
    private fun count() { aside.execute { val n = Jobs.waiting(app).size; main.post { developing = n; Maker.hurry(app, n > 0 && onScreen) } } }
    private fun done(uri: Uri?) { count(); refresh(); if (uri != null) asked?.invoke(uri) }
    fun refresh() { aside.execute { val a = runCatching { Album.all(app) }.getOrDefault(emptyList()); main.post { taken = a } } }

    // ── Held how, and how still ─────────────────────────────────────────────
    private val held = object : OrientationEventListener(app) {
        override fun onOrientationChanged(a: Int) {
            if (a == ORIENTATION_UNKNOWN || filming) return
            val to = (a + 45) / 90 * 90 % 360
            val off = abs((a - turn + 540) % 360 - 180)
            if (off > 55) turn = to
        }
    }
    private val mover = object : SensorEventListener {
        private var calm = 0
        override fun onSensorChanged(e: SensorEvent) { calm = if (e.values.take(3).all { abs(it) < 0.012f }) calm + 1 else 0; sensor.still = calm > 20 }
        override fun onAccuracyChanged(s: Mover?, a: Int) = Unit
    }
    // Opened a second time, its old window may go only after the new one is there: that doesn't count.
    private var window: Any? = null
    private var pane: Any? = null
    fun appear(by: Any) {
        window = by; onScreen = true; held.enable()
        app.getSystemService(SensorManager::class.java).let { m -> m.getDefaultSensor(Mover.TYPE_GYROSCOPE)?.let { m.registerListener(mover, it, SensorManager.SENSOR_DELAY_UI) } }
        refresh(); changed()
        if (developing > 0 || Jobs.waiting(app).isNotEmpty()) Maker.start(app)
        aside.execute { val l = Looks(app); if (l.fetch()) { val a = l.all(); main.post { looks = a; if (a.none { it.id == look }) chooseLook("") } } }
    }
    fun leave(by: Any) { if (window !== by) return; window = null; onScreen = false; Maker.hurry(app, false); stopFilm(); held.disable(); app.getSystemService(SensorManager::class.java).unregisterListener(mover); torch = false; changed() }
    /** Something lies over the camera: it rests. */
    fun cover(v: Boolean) { if (hidden != v) { hidden = v; changed() } }

    fun screen(by: Any, s: android.view.Surface?) { if (s == null && pane !== by) return; pane = if (s == null) null else by; finder.screen(s) }
    val card get() = finder.shown.card
    fun card(r: android.graphics.RectF, corner: Float) { finder.shown = finder.shown.copy(card = r, corner = corner); finder.again() }

    private fun changed() {
        finder.shown = finder.shown.copy(tall = ratio(aspect), look = look, strength = strength, zebra = zebra, peaking = peaking, calm = if (calm) 1f else 0f)
        finder.again()
        // From a place on the card to one on all that the camera sees.
        val whole = if (film) 16 / 9f else 4 / 3f; val t = ratio(aspect)
        val at = spot?.let { (x, y) -> if (t > whole) (0.5f + (x - 0.5f) * whole / t) to y else x to (0.5f + (y - 0.5f) * t / whole) }
        sensor.ask(Want(onScreen && !hidden && allowed(Manifest.permission.CAMERA), mode, front, zoom, ev, shutter, iso, kelvin, distance, locked, at, spotAt, lines, if (lapse > 1) 30 else rate, steady && lapse == 1, torch))
    }

    fun go(m: Mode) {
        if (filming || m == mode) return
        // What was set for one picture ends there, by hand or by a touch.
        shutter = 0.0; iso = 0.0; kelvin = 0.0; distance = -1.0; spot = null; locked = false; ev = 0.0; spotAt++; torch = false
        mode = m; changed()
    }
    fun flip() { if (filming) return; if (!front && zoom < 1) zoom = 1f; front = !front; if (front) zoom = 1f; spot = null; locked = false; ev = 0.0; torch = false; changed() }
    fun zoomTo(z: Float) {
        val least = if (front) 1f else lenses.back.firstOrNull()?.zoom ?: 1f
        // While a film is made it keeps its camera.
        val own = lens?.physical == null && lenses.back.any { it.open != lens?.open }
        val low = if (filming && own && zoom >= 0.999f) 1f else least; val high = if (filming && own && zoom < 0.999f) 0.99f else if (front) 4f else lenses.most
        zoom = z.coerceIn(low, maxOf(low, high)); changed()
    }
    fun lookAt(x: Float, y: Float, hold: Boolean) {
        spot = x to y; ev = 0.0; locked = false; spotAt++; changed()
        if (hold) { val at = spotAt; main.postDelayed({ if (spotAt == at) { locked = true; changed() } }, 900) }
    }
    fun lookAround() { spot = null; locked = false; ev = 0.0; spotAt++; changed() }
    fun lighter(v: Double) { ev = v.coerceIn(-4.0, 4.0); changed() }
    fun hand(key: String, v: Double) { when (key) { "shutter" -> shutter = v; "iso" -> iso = v; "ev" -> ev = v; "kelvin" -> kelvin = v; "distance" -> distance = v }; changed() }
    fun light(v: Boolean) { torch = v; changed() }
    fun flash() = lens?.whole?.get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE) == true

    fun shoot() {
        if (!now.ready || progress >= 0) return
        if (film) { startFilm(); return }
        sensor.shoot(Wish(mode, shape, zoom, turn, look, strength, raw, ev, seconds, trails, shutter > 0 || iso > 0), if (flashes) lamp else "off")
    }

    // ── Films ───────────────────────────────────────────────────────────────
    private var making: Film? = null
    private val tick = object : Runnable { override fun run() { making?.let { filmed = it.seconds; main.postDelayed(this, 200) } } }
    // The way of filming that works here, for each size, until this app or the phone's system changes.
    // In 4K at 60 ten bits cost the graphics more than there is between two pictures: 39 of 60 on a Pixel 10a, and 59 with eight.
    private fun firstWay() = if (lines > 1080 && fine && !slow && rate == 60 && lapse == 1) 1 else 0
    private fun wayKey() = "film_way.$lines.$rate.${app.packageManager.getPackageInfo(app.packageName, 0).longVersionCode}.${android.os.Build.DISPLAY}"
    private var unwanted = false                                     // stopped before it had begun
    private var next = -1                                            // the way to go on with, where one gave no pictures
    fun startFilm(way: Int = kept.getInt(wayKey(), firstWay())) {
        if (making != null || filming) return
        unwanted = false; next = -1
        val slower = if (slow) (lens!!.quick!!.upper / 30) else 1
        val long = ratio(filmShape); val fineNow = lines > 1080 && fine && !slow
        // The long side of the picture lies along the encoder's.
        val w = if (fineNow) 3840 else 1920; val h = (w / long / 8).toInt() * 8
        val m = if (mic == "off") null else mics.firstOrNull { it.key == mic }
        val sound = mic != "off" && allowed(Manifest.permission.RECORD_AUDIO)
        // Made lying on its side; the player turns it back, and by how the phone is held.
        val hint = if (front) (90 - turn + 360) % 360 else (90 + turn) % 360
        filming = true; filmed = 0.0; val key = wayKey()
        val through = (slow || Film.through) && !front; val l = look; val much = strength; val film169 = kotlin.math.abs(long - 16 / 9f) < 0.01f
        aside.execute {
            val r = runCatching {
                Film(app, finder, Filming(w, h, if (slow || lapse > 1) 30 else if (fineNow && !fineFast) 30 else rate, hint, front, lapse, slower, sound, m, m?.let { lates[it.key]?.toLong() }, matching, 0, if (calm) 1f else 0f, way, if (through) sensor::straight else null), object : Film.Told {
                    override fun loud(v: List<Float>) { main.post { this@Model.loud = v } }
                    override fun late(mic: Mic, ms: Int) { main.post { if (lates[mic.key] != ms) { lates[mic.key] = ms; keep("late.${mic.key}", ms) } } }
                    override fun ended(uri: Uri?, why: String?, bare: Boolean) { main.post {
                        filming = false; loud = emptyList(); val on = next; next = -1
                        if (uri == null && on >= 0 && onScreen && film) { startFilm(on); return@post }
                        why?.let(::say); done(uri)
                        if (uri != null && bare && (l != "" || !film169)) again(uri, l, much, 1 / long, hint)
                    } }
                    override fun runs(way: Int) { main.post { if (way != kept.getInt(key, 0)) kept.edit { putInt(key, way) } } }
                    override fun slowed(way: Int) { main.post { kept.edit { putInt(key, way + 1) }; say("Some pictures were lost in 10 bit. The next film of this size is made in 8 bit.") } }
                    override fun stuck(way: Int) { main.post {
                        if (making == null) return@post
                        if (way + 1 < Film.WAYS.size) { next = way + 1; say("No pictures came. Filming starts again in a simpler way.") }
                        stopFilm()
                    } }
                })
            }
            main.post { r.onSuccess { f -> making = f; tick.run(); if (!onScreen || unwanted) stopFilm() }.onFailure { Trouble.note("no film", it); filming = false; say("The film didn't start: " + (it.message ?: "the phone refused") + ".") } }
        }
    }
    /** The look and the shape of a film that came straight from the camera. */
    private fun again(uri: Uri, look: String, strength: Float, tall: Float, hint: Int) {
        say(if (look != "") "Your look is being put on. The film is there already." else "Its shape is being cut. The film is there already.")
        kotlin.concurrent.thread(name = "again") {
            val made = Again(app, look, strength, tall, hint).make(uri)
            main.post { if (made == null) say("The look couldn't be put on. The film is there without it."); refresh() }
        }
    }
    fun stopFilm() {
        val f = making ?: run { unwanted = filming; next = -1; return }
        making = null; main.removeCallbacks(tick)
        sensor.notes { us, iso, gains, noise -> finder.noise { seen -> f.notes = Film.notes(us, iso, gains, noise, seen, if (calm) finder.calming else 0f); f.stop() } }
    }

    // ── What the small pictures are for ─────────────────────────────────────
    private var lastSmall: Bitmap? = null
    private val dressing = java.util.concurrent.atomic.AtomicBoolean()
    private fun seen(p: Bitmap) {
        val n = Finder.SMALL; val px = IntArray(n * n); p.getPixels(px, 0, n, 0, 0, n, n)
        var white = 0; for (v in px) if ((v shr 16 and 255) > 250 || (v shr 8 and 255) > 250) white++
        sensor.clipped = white / px.size.toFloat()
        val wanted = tilesWanted; val chart = counts; val l = look; val s = strength
        val copy = p.copy(Bitmap.Config.ARGB_8888, true); lastSmall = copy
        // One at a time: on a slow phone they would pile up, with everything else behind them.
        if (wanted.isEmpty() && !chart || !dressing.compareAndSet(false, true)) return
        aside.execute {
            try { runCatching {
                if (chart) {
                    val b = copy.copy(Bitmap.Config.ARGB_8888, true); Native.dress(b, l, s); val q = IntArray(n * n); b.getPixels(q, 0, n, 0, 0, n, n)
                    val bins = FloatArray(48); for (v in q) bins[(((v shr 16 and 255) * 0.3f + (v shr 8 and 255) * 0.6f + (v and 255) * 0.1f) / 255.01f * 48).toInt()]++
                    val most = bins.max().coerceAtLeast(1f); for (i in bins.indices) bins[i] /= most
                    main.post { histogram = bins }
                }
                val made = wanted.associateWith { id -> copy.copy(Bitmap.Config.ARGB_8888, true).also { runCatching { Native.dress(it, id, 1f) } } }
                main.post { tiles.putAll(made); if (tiles.size > 60) tiles.keys.retainAll(tilesWanted.toSet()) }
            } } finally { dressing.set(false) }
        }
    }

    // ── Looks ───────────────────────────────────────────────────────────────
    /** One picture of what the camera saw as the catalogue was opened: every look in it is shown on that, so the live picture goes on untouched. */
    @Volatile private var sight: Bitmap? = null
    private val samples = android.util.LruCache<String, Bitmap>(240)
    private val browsing = kotlinx.coroutines.Dispatchers.Default.limitedParallelism(2)
    fun browse() { sight = lastSmall?.copy(Bitmap.Config.ARGB_8888, false); samples.evictAll() }
    fun sampled(id: String): Bitmap? = samples.get(id)
    suspend fun sample(id: String): Bitmap? = samples.get(id) ?: kotlinx.coroutines.withContext(browsing) {
        val s = sight ?: return@withContext null
        runCatching { s.copy(Bitmap.Config.ARGB_8888, true).also { Native.dress(it, id, 1f); samples.put(id, it) } }.getOrNull()
    }
    fun addLooks(from: Uri) {
        if (adding) return
        adding = true; say("Reading it…")
        // A large collection takes a while, and the camera goes on meanwhile.
        kotlin.concurrent.thread(name = "looks") {
            val began = android.os.SystemClock.elapsedRealtime()
            val store = Looks(app); val r = runCatching { store.add(from) }; val a = store.all()
            android.util.Log.i("RimeCamera", "looks: ${r.getOrNull()?.added ?: "none"} added in ${android.os.SystemClock.elapsedRealtime() - began} ms")
            main.post { adding = false; looks = a; r.onSuccess { say(it.words()); if (it.first != "") chooseLook(it.first) }.onFailure { say("Nothing was added: ${it.message}.") } }
        }
    }
    fun removeLook(id: String) { aside.execute { val s = Looks(app); s.remove(id); val a = s.all(); main.post { looks = a; if (look == id) chooseLook("") } } }
    fun removePack(pack: String) { aside.execute { val s = Looks(app); s.removePack(pack); val a = s.all(); main.post { looks = a; if (a.none { it.id == look }) chooseLook("") } } }
    fun drop(t: Taken) { aside.execute { val ok = Album.drop(app, t); main.post { say(if (ok) "Deleted" else "It couldn't be deleted."); refresh() } } }
}
