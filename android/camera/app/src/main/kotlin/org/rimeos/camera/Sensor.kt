package org.rimeos.camera

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.ImageFormat
import android.graphics.Rect
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraConstrainedHighSpeedCaptureSession
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata.*
import android.hardware.camera2.CaptureFailure
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.MeteringRectangle
import android.hardware.camera2.params.OutputConfiguration
import android.hardware.camera2.params.SessionConfiguration
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.util.Range
import android.util.Size
import android.view.Surface
import java.util.concurrent.Executor
import kotlin.math.abs
import kotlin.math.max

/** What the camera is asked for. Replaced as a whole. */
data class Want(
    val active: Boolean = false, val mode: Mode = Mode.Photo, val front: Boolean = false, val zoom: Float = 1f,
    val ev: Double = 0.0, val shutter: Double = 0.0, val iso: Double = 0.0, val kelvin: Double = 0.0, val distance: Double = -1.0,
    val locked: Boolean = false, val spot: Pair<Float, Float>? = null, val spotAt: Int = 0,
    val lines: Int = 1080, val rate: Int = 30, val steady: Boolean = true, val torch: Boolean = false,
)

/** What it does now. */
data class Now(
    val ready: Boolean = false, val us: Double = 0.0, val iso: Double = 0.0, val kelvin: Double = 0.0, val distance: Double = 0.0, val focused: Boolean = false, val raw: Boolean = false,
    val settled: Boolean = false,
)

/** The camera itself, on a thread of its own. */
class Sensor(private val c: Context, private val finder: Finder, private val fast: Fast, private val told: Told) {
    interface Told {
        fun now(n: Now)
        fun failed(why: String)
        /** 4K at 60 was tried in every way, and the pictures don't come. */
        fun notFast()
        /** The screen lights the face in front of it, or no longer does. */
        fun glow(on: Boolean)
        /** 0 to 1 while a photo is taken, -1 after it. */
        fun progress(p: Float)
        /** A burst is on the disk. */
        fun taken(name: String)
        /** A photo from a camera that gives no raw: the whole picture as JPEG. */
        fun finished(name: String, jpeg: ByteArray, wish: Wish)
    }

    private val manager = c.getSystemService(CameraManager::class.java)
    val lenses = Lenses(manager)
    private val thread = HandlerThread("sensor").apply { start() }
    private val handler = Handler(thread.looper)
    private val saver = HandlerThread("saver").apply { start() }
    private val saving = Handler(saver.looper)
    private val executor = Executor { handler.post(it) }

    private data class Setup(val open: String, val size: Size, val kind: String, val still: String?, val rate: Int, val way: Int = Fast.UNKNOWN)
    private var want = Want()
    private var setup: Setup? = null
    private var lens: Lens? = null
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var target: Surface? = null
    private var stills: ImageReader? = null
    private var opening = false
    private var last: TotalCaptureResult? = null
    private var now = Now()
    private var tries = 0
    private var taking = false
    private val noRaw = mutableSetOf<String>()      // lenses whose raw this phone doesn't give beside the live picture
    @Volatile var clipped = 0f                       // how much of the live picture is white
    @Volatile var still = false                      // the phone stands on something

    fun ask(w: Want) { handler.post { val before = want; want = w; if (!w.active) close() else if (!taking) settle(before) } }

    private fun settle(before: Want) {
        val l = lenses.of(want.zoom, want.front) ?: return told.failed("There is no camera in this device.")
        val film = want.mode == Mode.Video
        val slow = film && want.rate >= 120 && l.quick != null
        val s = when {
            slow -> Setup(l.open, Lens.QUICK, "slow", null, l.quick!!.upper)
            film -> filmSize(l).let { Setup(l.open, it, "film", null, want.rate, if (it.height > 1080 && want.rate == 60) wayOf(l) else Fast.UNKNOWN) }
            else -> Setup(l.open, l.finder(), "photo", stillOf(l), 30)
        }
        lens = l
        if (s != setup) { counting = null; if (s.way != Fast.UNKNOWN && fast.way(l.open) == Fast.UNKNOWN && (want.steady || l.open !in plain)) count(l, s); open(s); return }
        val x = session ?: return
        if (want.spotAt != before.spotAt) look(x)
        repeat(x)
    }
    // ── 4K at 60, see Fast.kt ───────────────────────────────────────────────
    private class Count(val s: Setup) { var seen = 0; var from = 0L; var ended = false }
    private var counting: Count? = null
    private val trying = mutableMapOf<String, Int>()      // by camera: the way that comes next
    private val unsure = mutableSetOf<String>()             // one of its ways came to no figure
    private val plain = mutableSetOf<String>()      // cameras that do it with the steadying off; what they do with it isn't known
    private var asked = false
    private val last60 = Fast.WAYS.size - 1
    private fun wayOf(l: Lens): Int {
        val known = fast.way(l.open)
        val w = if (!want.steady) last60 else if (known != Fast.UNKNOWN) known else trying[l.open] ?: 0
        // One that this phone doesn't name at all is passed over.
        return (w..last60).firstOrNull { l.whole[CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES]?.contains(Fast.WAYS[it].first) == true } ?: last60
    }
    private fun count(l: Lens, s: Setup) {
        if (!asked) { asked = true; fast.ask(manager, l) }
        val it = Count(s); counting = it
        now = Now(); told.now(now)      // nothing is filmed meanwhile
        // One that hangs is no good either.
        handler.postDelayed({ if (counting === it && !it.ended) unsure += s.open; counted(it, "only ${it.seen} pictures in 6 seconds", false) }, 6000)
    }
    private fun counted(k: Count, what: String, good: Boolean) {
        k.ended = true; counting = null
        fast.tell(k.s.open, "${Fast.WAYS[k.s.way].second}: $what")
        if (good) { if (want.steady) fast.keep(k.s.open, k.s.way) else plain += k.s.open; return }
        if (k.s.way < last60) { trying[k.s.open] = k.s.way + 1; settle(want); return }
        trying -= k.s.open
        // For good only if each way was really counted. A camera slow to start gets another go the next time the app does.
        fast.keep(k.s.open, Fast.NONE, want.steady && k.s.open !in unsure)
        told.notFast()
    }
    /** Whether this picture was only for counting. The first ones come as they like. */
    private fun counts(r: TotalCaptureResult): Boolean {
        val k = counting ?: return false
        if (k.s != setup) return false
        val t = r[CaptureResult.SENSOR_TIMESTAMP] ?: return true
        k.seen++
        if (k.seen == 20) k.from = t
        if (k.seen < 80) return true
        counted(k, "%.1f a second".format(java.util.Locale.ROOT, 60e9 / (t - k.from)), Fast.enough(60, t - k.from))
        return !now.ready && counting != null
    }

    private fun stillOf(l: Lens) = if (l.raw != null && l.manual && key(l) !in noRaw) "raw:${l.physical}" else "jpeg"
    private fun key(l: Lens) = "${l.open}/${l.physical}"
    private fun filmSize(l: Lens): Size {
        val lines = if (want.lines > 1080 && l.films(want.lines, 30) && (want.rate != 60 || l.mightFast() && fast.way(l.open) != Fast.NONE)) want.lines else 1080
        val s = Size(lines * 16 / 9, lines)
        return if (s in l.sizes()) s else l.sizes().filter { abs(it.width / it.height.toFloat() - 16 / 9f) < 0.02f && it.height <= 1080 }.maxByOrNull { it.height } ?: l.finder()
    }

    private fun close() {
        setup = null; last = null; taking = false; counting = null; unlit()
        extra = null; extraSays("the camera was closed")
        runCatching { session?.close() }; session = null
        runCatching { device?.close() }; device = null
        stills?.close(); stills = null
        target?.release(); target = null
        if (now.ready) { now = Now(); told.now(now) }
    }

    @SuppressLint("MissingPermission")
    private fun open(s: Setup) {
        setup = s
        if (opening) return
        val d = device
        if (d != null && d.id == s.open) { session?.let { runCatching { it.stopRepeating() } }; session = null; start(d, s); return }
        runCatching { session?.close() }; session = null
        runCatching { d?.close() }; device = null
        if (now.ready) { now = Now(); told.now(now) }
        opening = true
        try {
            manager.openCamera(s.open, executor, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    opening = false
                    val to = setup
                    if (to == null || !want.active) { camera.close(); return }
                    if (to.open != camera.id) { camera.close(); open(to); return }
                    device = camera; tries = 0
                    start(camera, to)
                }
                override fun onDisconnected(camera: CameraDevice) { camera.close(); lost(camera, "Another app is using the camera.") }
                override fun onError(camera: CameraDevice, error: Int) { Trouble.note("the camera stopped, error $error"); camera.close(); lost(camera, if (error == ERROR_CAMERA_IN_USE) "Another app is using the camera." else "The camera stopped.") }
            })
        } catch (e: Exception) { Trouble.note("the camera can't be opened", e); opening = false; lost(null, "The camera can't be opened.") }
    }
    private fun lost(camera: CameraDevice?, why: String) {
        opening = false
        if (camera != null && device != null && device !== camera) return
        device = null; close(); told.failed(why)
        // It may be free again in a moment.
        if (want.active && tries++ < 20) handler.postDelayed({ if (want.active && device == null && !opening) settle(want) }, 1000)
    }

    private var extra: Surface? = null               // an encoder that gets the camera's pictures itself
    private var extraTold: ((String?) -> Unit)? = null
    private fun extraSays(why: String?) { extraTold?.also { extraTold = null }?.invoke(why) }
    /** A film straight into an encoder, or no more of it. */
    fun straight(to: Surface?, told: (String?) -> Unit) { handler.post {
        val d = device; val s = setup
        if (to == null && extra == null) { told(null); return@post }
        extra = to
        if (d == null || s == null || s.kind == "photo") { told(if (to == null) null else "the camera isn't ready"); if (to != null) extra = null; return@post }
        extraTold = told
        session?.let { runCatching { it.stopRepeating() } }; session = null
        start(d, s)
    } }

    private fun start(d: CameraDevice, s: Setup) {
        finder.surface(s.size, s.kind == "slow") { surface -> handler.post {
            if (setup != s || device !== d) { surface.release(); return@post }
            target?.release(); target = surface
            stills?.close(); stills = null
            val outs = mutableListOf(OutputConfiguration(surface))
            val l = lens!!
            if (s.still != null) {
                val raw = s.still.startsWith("raw")
                val size = if (raw) l.raw!! else l.whole[CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP]!!.getOutputSizes(ImageFormat.JPEG).maxBy { it.width.toLong() * it.height }
                val r = ImageReader.newInstance(size.width, size.height, if (raw) ImageFormat.RAW_SENSOR else ImageFormat.JPEG, if (raw) 6 else 2)
                stills = r
                outs += OutputConfiguration(r.surface).apply { if (raw && l.physical != null && l.zoom != 1f) setPhysicalCameraId(l.physical) }
            }
            val to = if (s.kind != "photo") extra else null
            to?.let { outs += OutputConfiguration(it) }
            val config = SessionConfiguration(if (s.kind == "slow") SessionConfiguration.SESSION_HIGH_SPEED else SessionConfiguration.SESSION_REGULAR, outs, executor, object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(x: CameraCaptureSession) {
                    if (setup != s || device !== d) { runCatching { x.close() }; return }
                    session = x
                    repeat(x); extraSays(null)
                }
                override fun onConfigureFailed(x: CameraCaptureSession) { Trouble.note("the camera won't do $s"); refused(l, s) }
            })
            if (s.kind != "slow") config.sessionParameters = request(d, s).build()
            try { d.createCaptureSession(config) } catch (e: Exception) { Trouble.note("the camera refuses $s", e); refused(l, s) }
        } }
    }
    private fun refused(l: Lens, s: Setup) {
        if (setup != s) return
        if (extra != null) { extra = null; extraSays("the camera refuses it"); device?.let { start(it, s) }; return }
        counting?.let { if (it.s == s) { counted(it, "refused", false); return } }
        if (s.still?.startsWith("raw") == true) { noRaw += key(l); setup = null; settle(want) } else told.failed("This camera can't be used that way.")
    }

    // ── What it is asked for, picture by picture ────────────────────────────
    private fun request(d: CameraDevice, s: Setup): CaptureRequest.Builder {
        val b = d.createCaptureRequest(if (s.kind == "photo") CameraDevice.TEMPLATE_PREVIEW else CameraDevice.TEMPLATE_RECORD)
        common(b, s)
        return b
    }
    private fun has(key: CameraCharacteristics.Key<IntArray>, v: Int) = lens?.whole?.get(key)?.contains(v) == true

    private fun common(b: CaptureRequest.Builder, s: Setup) {
        val l = lens!!; val w = want
        b[CaptureRequest.CONTROL_MODE] = CONTROL_MODE_AUTO
        l.whole[CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE]?.let { r -> b[CaptureRequest.CONTROL_ZOOM_RATIO] = (if (l.physical != null) w.zoom else w.zoom / l.zoom).coerceIn(r.lower, r.upper) }
        // Focus
        val film = s.kind != "photo"
        if (w.distance >= 0 && l.focuses && l.manual) { b[CaptureRequest.CONTROL_AF_MODE] = CONTROL_AF_MODE_OFF; b[CaptureRequest.LENS_FOCUS_DISTANCE] = (w.distance * w.distance * l.near).toFloat() }
        else if (w.spot != null && has(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES, CONTROL_AF_MODE_AUTO)) b[CaptureRequest.CONTROL_AF_MODE] = CONTROL_AF_MODE_AUTO
        else (if (film) CONTROL_AF_MODE_CONTINUOUS_VIDEO else CONTROL_AF_MODE_CONTINUOUS_PICTURE).let { if (has(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES, it)) b[CaptureRequest.CONTROL_AF_MODE] = it }
        w.spot?.let { at ->
            val box = arrayOf(MeteringRectangle(place(l, at), 1000))
            if ((l.whole[CameraCharacteristics.CONTROL_MAX_REGIONS_AF] ?: 0) > 0) b[CaptureRequest.CONTROL_AF_REGIONS] = box
            if ((l.whole[CameraCharacteristics.CONTROL_MAX_REGIONS_AE] ?: 0) > 0) b[CaptureRequest.CONTROL_AE_REGIONS] = box
        }
        // Light
        val rates = l.rates()
        val rate = when {
            s.kind == "slow" -> Range(s.rate, s.rate)
            film -> rates.firstOrNull { it.lower == s.rate && it.upper == s.rate } ?: rates.filter { it.upper == s.rate }.maxByOrNull { it.lower }
            else -> rates.filter { it.upper == 30 }.minByOrNull { it.lower }
        }
        rate?.let { b[CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE] = it }
        b[CaptureRequest.CONTROL_AE_ANTIBANDING_MODE] = CONTROL_AE_ANTIBANDING_MODE_AUTO
        if ((w.shutter > 0 || w.iso > 0) && l.manual && s.kind != "slow") {
            // What isn't set by hand follows what the light needs.
            val light = (now.us * now.iso).takeIf { it > 0 } ?: 1e6
            val longest = if (film) 1e6 / s.rate else l.times.upper / 1000.0
            val us = (if (w.shutter > 0) w.shutter else light / w.iso).coerceIn(l.times.lower / 1000.0, longest)
            val iso = (if (w.iso > 0) w.iso else autoLight.takeIf { it > 0 }?.div(us) ?: (light / us)).coerceIn(l.baseIso.toDouble(), (l.whole[CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE]?.upper ?: l.mostIso).toDouble())
            b[CaptureRequest.CONTROL_AE_MODE] = CONTROL_AE_MODE_OFF
            b[CaptureRequest.SENSOR_EXPOSURE_TIME] = (us * 1000).toLong(); b[CaptureRequest.SENSOR_SENSITIVITY] = iso.toInt()
            b[CaptureRequest.SENSOR_FRAME_DURATION] = max((us * 1000).toLong(), 1_000_000_000L / if (film) s.rate else 30)
        } else {
            b[CaptureRequest.CONTROL_AE_MODE] = if (lit && lamp(l)) CONTROL_AE_MODE_ON_ALWAYS_FLASH else CONTROL_AE_MODE_ON
            b[CaptureRequest.CONTROL_AE_LOCK] = w.locked && !lit
            val step = l.whole[CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP]?.toDouble() ?: 0.0
            val range = l.whole[CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE] ?: Range(0, 0)
            if (step > 0) b[CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION] = Math.round(w.ev / step).toInt().coerceIn(range.lower, range.upper)
        }
        // Colour
        val gains = if (w.kelvin > 0) l.whites?.at(w.kelvin) else null
        val matrix = last?.get(CaptureResult.COLOR_CORRECTION_TRANSFORM)
        if (gains != null && l.colours && matrix != null) {
            b[CaptureRequest.CONTROL_AWB_MODE] = CONTROL_AWB_MODE_OFF
            b[CaptureRequest.COLOR_CORRECTION_MODE] = COLOR_CORRECTION_MODE_TRANSFORM_MATRIX
            b[CaptureRequest.COLOR_CORRECTION_GAINS] = gains(gains.first, gains.second); b[CaptureRequest.COLOR_CORRECTION_TRANSFORM] = matrix
        } else { b[CaptureRequest.CONTROL_AWB_MODE] = CONTROL_AWB_MODE_AUTO; b[CaptureRequest.CONTROL_AWB_LOCK] = w.locked && !lit }
        // Steadiness
        if (film && s.kind != "slow") {
            val soft = CONTROL_VIDEO_STABILIZATION_MODE_PREVIEW_STABILIZATION
            val mode = if (s.way != Fast.UNKNOWN) Fast.WAYS[s.way].first else if (!w.steady) CONTROL_VIDEO_STABILIZATION_MODE_OFF else if (has(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES, soft)) soft else CONTROL_VIDEO_STABILIZATION_MODE_ON
            if (has(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES, mode)) b[CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE] = mode
        }
        if (has(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION, LENS_OPTICAL_STABILIZATION_MODE_ON)) b[CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE] = LENS_OPTICAL_STABILIZATION_MODE_ON
        if (w.torch && lamp(l)) b[CaptureRequest.FLASH_MODE] = FLASH_MODE_TORCH
    }

    /** A place on the upright picture (0 to 1 over all the camera sees) on the sensor. */
    private fun place(l: Lens, at: Pair<Float, Float>): Rect {
        val a = l.whole[CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE]!!
        val (px, py) = at.let { (x, y) -> (if (l.front) 1 - x else x) to y }
        val turn = l.whole[CameraCharacteristics.SENSOR_ORIENTATION] ?: 90
        val (x, y) = when (turn) { 90 -> py to 1 - px; 180 -> 1 - px to 1 - py; 270 -> 1 - py to px; else -> px to py }
        val r = a.width() / 12
        val cx = (x * a.width()).toInt().coerceIn(r, a.width() - r); val cy = (y * a.height()).toInt().coerceIn(r, a.height() - r)
        return Rect(cx - r, cy - r, cx + r, cy + r)
    }

    private fun repeat(x: CameraCaptureSession) {
        val d = device ?: return; val s = setup ?: return; val t = target ?: return
        try {
            val b = request(d, s).apply { addTarget(t); if (s.kind != "photo") extra?.let { addTarget(it) } }
            if (x is CameraConstrainedHighSpeedCaptureSession) x.setRepeatingBurst(x.createHighSpeedRequestList(b.build()), watch, handler) else x.setRepeatingRequest(b.build(), watch, handler)
        } catch (e: Exception) { Trouble.note("the camera doesn't go on", e) }
    }
    private fun look(x: CameraCaptureSession) {
        val d = device ?: return; val s = setup ?: return; val t = target ?: return
        if (x is CameraConstrainedHighSpeedCaptureSession) return
        runCatching {
            for (trigger in if (want.spot == null) listOf(CONTROL_AF_TRIGGER_CANCEL) else listOf(CONTROL_AF_TRIGGER_CANCEL, CONTROL_AF_TRIGGER_START))
                x.capture(request(d, s).apply { addTarget(t); set(CaptureRequest.CONTROL_AF_TRIGGER, trigger) }.build(), watch, handler)
        }
    }

    private var autoLight = 0.0
    private var toldAt = 0L
    private fun own(r: TotalCaptureResult): CaptureResult = lens?.physical?.let { r.physicalCameraTotalResults[it] } ?: r
    private val watch = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(x: CameraCaptureSession, q: CaptureRequest, r: TotalCaptureResult) {
            if (x !== session) return
            last = r
            if (counts(r)) return
            val l = lens ?: return
            val us = (r[CaptureResult.SENSOR_EXPOSURE_TIME] ?: 0) / 1000.0
            val iso = (r[CaptureResult.SENSOR_SENSITIVITY] ?: 0) * ((r[CaptureResult.CONTROL_POST_RAW_SENSITIVITY_BOOST] ?: 100) / 100.0)
            val auto = r[CaptureResult.CONTROL_AE_MODE] != CONTROL_AE_MODE_OFF
            if (auto) autoLight = us * iso
            val t = android.os.SystemClock.elapsedRealtime()
            if (then != null && measured(q, r, t - litFrom)) { handler.removeCallbacks(settled); settled.run(); return }
            if (now.ready && t - toldAt < 200) return
            toldAt = t
            val g = r[CaptureResult.COLOR_CORRECTION_GAINS]
            val ae = r[CaptureResult.CONTROL_AE_STATE]
            now = Now(
                true, us, iso, if (g != null && l.whites != null) l.whites.of(g.red / g.greenEven, g.blue / g.greenEven) else 0.0,
                if (l.near > 0) kotlin.math.sqrt(((r[CaptureResult.LENS_FOCUS_DISTANCE] ?: 0f) / l.near).toDouble()) else 0.0,
                r[CaptureResult.CONTROL_AF_STATE].let { it == CONTROL_AF_STATE_FOCUSED_LOCKED || it == CONTROL_AF_STATE_PASSIVE_FOCUSED },
                setup?.still?.startsWith("raw") == true, ae == CONTROL_AE_STATE_CONVERGED || ae == CONTROL_AE_STATE_LOCKED || ae == null,
            )
            told.now(now)
        }
    }

    // ── A photo ─────────────────────────────────────────────────────────────
    /**
     * The flash: "off", "auto" or "on". Behind, the phone's own: a short one to measure by, then one with the photo, which is a
     * single frame because the lamp is only that bright for a moment. Where there is no lamp the screen lights the face, for as long
     * as a few frames take.
     */
    private var lit = false
    private var litFrom = 0L
    private var then: Wish? = null
    private var asks = 0               // pictures since the camera was told to measure, or 0
    private var measures = false       // it is measuring, with the short flash
    private var holds = false          // the focus is held for the photo
    /** How the last flash went, for the details. */
    @Volatile var flashed = ""; private set
    fun shoot(wish: Wish, flash: String) {
        handler.post {
            val l = lens ?: return@post
            if (taking || lit) return@post
            val dark = now.us * now.iso > DARK && autoLight > 0
            val x = session
            if (x == null || !(flash == "on" || flash == "auto" && dark)) return@post now(wish)
            lit = true; litFrom = android.os.SystemClock.elapsedRealtime(); asks = 0; measures = false; flashed = ""
            // With a time set by hand there is nothing to measure.
            if (lamp(l) && wish.own && l.manual) { now(wish); if (!taking) unlit(); return@post }
            then = wish
            if (!lamp(l)) told.glow(true)
            repeat(x)
            if (lamp(l)) measure(x)
            handler.postDelayed(settled, if (lamp(l)) 2500 else 800)
        }
    }
    private fun measure(x: CameraCaptureSession) {
        val d = device ?: return; val s = setup ?: return; val t = target ?: return
        runCatching {
            x.capture(request(d, s).apply {
                addTarget(t); set(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER, CONTROL_AE_PRECAPTURE_TRIGGER_START)
                if (get(CaptureRequest.CONTROL_AF_MODE) == CONTROL_AF_MODE_CONTINUOUS_PICTURE) { holds = true; set(CaptureRequest.CONTROL_AF_TRIGGER, CONTROL_AF_TRIGGER_START) }
            }.build(), watch, handler)
        }.onFailure { Trouble.note("the flash can't measure", it) }
    }
    /** Whether light and focus are ready for the photo. */
    private fun measured(q: CaptureRequest, r: TotalCaptureResult, ms: Long): Boolean {
        val ae = r[CaptureResult.CONTROL_AE_STATE]; val af = r[CaptureResult.CONTROL_AF_STATE]
        val good = ae == null || ae == CONTROL_AE_STATE_CONVERGED || ae == CONTROL_AE_STATE_FLASH_REQUIRED || ae == CONTROL_AE_STATE_LOCKED
        if (lens?.let { lamp(it) } != true) return ms > 250 && good && af != CONTROL_AF_STATE_PASSIVE_SCAN && af != CONTROL_AF_STATE_ACTIVE_SCAN
        // What was on its way before the camera was told says nothing yet.
        if (asks == 0 && q[CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER] != CONTROL_AE_PRECAPTURE_TRIGGER_START) return false
        asks++
        if (ae == CONTROL_AE_STATE_PRECAPTURE) { measures = true; return false }
        if (holds && af != CONTROL_AF_STATE_FOCUSED_LOCKED && af != CONTROL_AF_STATE_NOT_FOCUSED_LOCKED) return false
        return good && (measures || asks > 8)
    }
    private val settled = Runnable { then?.let { then = null; now(it); if (!taking) unlit() } }
    /** For tests: a phone in an emulator has a lamp in front as well, which hides that the screen has to do there. */
    @Volatile internal var lampless = false
    private fun lamp(l: Lens) = !lampless && l.whole[CameraCharacteristics.FLASH_INFO_AVAILABLE] == true
    private fun unlit() {
        handler.removeCallbacks(settled); handler.removeCallbacks(dim); then = null
        if (!lit) return
        lit = false; told.glow(false)
        flashed = "%s, %d ms after the press".format(if (lens?.let { lamp(it) } == true) (if (measures) "the lamp, measured" else "the lamp, not measured") else "the screen", android.os.SystemClock.elapsedRealtime() - litFrom)
        if (!holds) return
        holds = false
        val x = session ?: return; val d = device ?: return; val s = setup ?: return; val t = target ?: return
        runCatching { x.capture(request(d, s).apply { addTarget(t); set(CaptureRequest.CONTROL_AF_TRIGGER, CONTROL_AF_TRIGGER_CANCEL) }.build(), watch, handler) }
    }
    private val dim = Runnable { unlit() }
    /** What the camera says of its flash, for the details. */
    private fun popped(r: TotalCaptureResult) {
        val how = when (r[CaptureResult.FLASH_STATE]) { FLASH_STATE_FIRED -> "fired"; FLASH_STATE_PARTIAL -> "fired in part"; FLASH_STATE_READY -> "did not fire"; else -> "says nothing (${r[CaptureResult.FLASH_STATE]})" }
        handler.post { handler.postDelayed({ flashed += ", it $how, %.1f ms at ISO %d".format(java.util.Locale.ROOT, (r[CaptureResult.SENSOR_EXPOSURE_TIME] ?: 0) / 1e6, r[CaptureResult.SENSOR_SENSITIVITY] ?: 0); Log.i("RimeCamera", "flash: $flashed") }, 300) }
    }
    /** The screen goes back as soon as the last frame has its light, not when all of them are saved. */
    private fun dimAfter(us: Double) { if (lit) handler.postDelayed(dim, (us / 1000).toLong() + 50) }
    private fun now(wish: Wish) { runCatching { take(wish) }.onFailure { Trouble.note("no photo", it); taking = false; unlit(); told.progress(-1f); told.failed("The photo didn't work.") } }

    private fun take(wish: Wish) {
        val d = device ?: return; val x = session ?: return; val s = setup ?: return; val l = lens ?: return; val reader = stills ?: return; val t = target ?: return
        if (taking) return
        taking = true
        told.progress(0f)
        val name = freshName(c)
        if (s.still == "jpeg") return whole(d, x, s, reader, t, name, wish)
        val known = last
        val raise = (known?.get(CaptureResult.CONTROL_POST_RAW_SENSITIVITY_BOOST) ?: 100) / 100.0
        val us = (known?.get(CaptureResult.SENSOR_EXPOSURE_TIME) ?: 10_000_000L) / 1000.0
        val iso = ((known?.get(CaptureResult.SENSOR_SENSITIVITY) ?: l.baseIso) * raise).toInt()
        val pop = lit && lamp(l)
        val p = plan(wish, us, iso, l.baseIso, l.mostIso, l.times.upper / 1000.0, clipped, still).let { if (pop) Plan(us, iso, 1, 0, "photo") else if (lit) it.brief() else it }
        val burst = Burst(c, name, l, wish, p)
        val total = p.frames + if (p.extraUs > 0) 2 else 0
        var images = 0; var results = 0; var lost = 0; var done = false
        fun end() {
            if (done || images + lost < total || results < total) return
            done = true; taking = false; unlit()
            reader.setOnImageAvailableListener(null, null)
            told.progress(-1f)
            saving.post { if (burst.finish()) told.taken(name) else told.failed("The camera gave no pictures.") }
            if (want.active) settle(want)
        }
        reader.setOnImageAvailableListener({ r ->
            val image = runCatching { r.acquireNextImage() }.getOrNull() ?: return@setOnImageAvailableListener
            val wrong = image.use { runCatching { burst.add(it) }.exceptionOrNull() }
            handler.post { images++; told.progress(images / total.toFloat()); if (wrong != null) { Trouble.note("a frame was lost", wrong); told.failed("There isn't enough room for the photo.") }; end() }
        }, saving)
        var started = 0
        val heard = object : CameraCaptureSession.CaptureCallback() {
            override fun onCaptureStarted(x: CameraCaptureSession, q: CaptureRequest, at: Long, n: Long) { if (++started == total) dimAfter(p.us) }
            override fun onCaptureCompleted(x: CameraCaptureSession, q: CaptureRequest, r: TotalCaptureResult) { if (pop) popped(r); burst.say(own(r)); results++; end() }
            override fun onCaptureFailed(x: CameraCaptureSession, q: CaptureRequest, f: CaptureFailure) { lost++; results++; end() }
        }
        val frames = List(total) { i ->
            val extra = i >= p.frames
            d.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE).apply {
                common(this, s)
                addTarget(reader.surface)
                if (p.us < 60_000) addTarget(t)
                if (pop) {
                    // The camera knows from the short flash how much light its own will give.
                    if (wish.own && l.manual) set(CaptureRequest.FLASH_MODE, FLASH_MODE_SINGLE)
                    set(CaptureRequest.STATISTICS_LENS_SHADING_MAP_MODE, STATISTICS_LENS_SHADING_MAP_MODE_ON); set(CaptureRequest.CONTROL_ENABLE_ZSL, false)
                    return@apply
                }
                // All of them alike, and the lens where it is.
                set(CaptureRequest.CONTROL_AE_MODE, CONTROL_AE_MODE_OFF)
                set(CaptureRequest.SENSOR_EXPOSURE_TIME, ((if (extra) p.extraUs else p.us) * 1000).toLong().coerceIn(l.times.lower, l.times.upper))
                set(CaptureRequest.SENSOR_SENSITIVITY, if (extra) p.extraIso else p.iso)
                set(CaptureRequest.SENSOR_FRAME_DURATION, 0L)
                set(CaptureRequest.CONTROL_AWB_LOCK, true)
                if (want.distance < 0 && has(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES, CONTROL_AF_MODE_AUTO)) set(CaptureRequest.CONTROL_AF_MODE, CONTROL_AF_MODE_AUTO)
                set(CaptureRequest.STATISTICS_LENS_SHADING_MAP_MODE, STATISTICS_LENS_SHADING_MAP_MODE_ON)
                set(CaptureRequest.CONTROL_ENABLE_ZSL, false)
            }.build()
        }
        if (p.everyMs <= 0 || p.everyMs * 1000 <= p.us * 1.3) x.captureBurst(frames, heard, handler)
        else frames.forEachIndexed { i, f -> handler.postDelayed({ runCatching { x.capture(f, heard, handler) }.onFailure { lost++; results++; end() } }, i * p.everyMs) }
        // Something may never come: what there is then is made into the photo.
        handler.postDelayed({ if (!done) { Trouble.note("$images of $total frames came"); lost = total; results = total; end() } }, (total * max(p.us / 1000, p.everyMs.toDouble()) + 6000).toLong())
    }

    private fun whole(d: CameraDevice, x: CameraCaptureSession, s: Setup, reader: ImageReader, t: Surface, name: String, wish: Wish) {
        var done = false
        fun end() { if (!done) { done = true; taking = false; unlit(); told.progress(-1f); if (want.active) session?.let { repeat(it) } } }
        reader.setOnImageAvailableListener({ r ->
            r.acquireNextImage()?.use { i -> val b = i.planes[0].buffer; told.finished(name, ByteArray(b.remaining()).also { b.get(it) }, wish) }
            handler.post { end() }
        }, saving)
        val b = d.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE).apply {
            common(this, s); addTarget(reader.surface); addTarget(t)
            if (lit && lamp(lens!!) && wish.own && lens!!.manual) set(CaptureRequest.FLASH_MODE, FLASH_MODE_SINGLE)
            set(CaptureRequest.JPEG_QUALITY, 98.toByte())
            set(CaptureRequest.JPEG_ORIENTATION, lens!!.let { l -> if (l.front) (l.turn - wish.turn + 360) % 360 else (l.turn + wish.turn) % 360 })
            if (has(CameraCharacteristics.NOISE_REDUCTION_AVAILABLE_NOISE_REDUCTION_MODES, NOISE_REDUCTION_MODE_HIGH_QUALITY)) set(CaptureRequest.NOISE_REDUCTION_MODE, NOISE_REDUCTION_MODE_HIGH_QUALITY)
            if (has(CameraCharacteristics.EDGE_AVAILABLE_EDGE_MODES, EDGE_MODE_HIGH_QUALITY)) set(CaptureRequest.EDGE_MODE, EDGE_MODE_HIGH_QUALITY)
        }
        x.capture(b.build(), object : CameraCaptureSession.CaptureCallback() {
            val pop = lit && lamp(lens!!)
            override fun onCaptureStarted(x: CameraCaptureSession, q: CaptureRequest, at: Long, n: Long) { dimAfter(now.us) }
            override fun onCaptureCompleted(x: CameraCaptureSession, q: CaptureRequest, r: TotalCaptureResult) { if (pop) popped(r) }
            override fun onCaptureFailed(x: CameraCaptureSession, q: CaptureRequest, f: CaptureFailure) { told.failed("The photo didn't work."); end() }
        }, handler)
        handler.postDelayed({ if (!done) { told.failed("The photo didn't work."); end() } }, 10_000)
    }

    /** For a film's own notes: how much noise there is in what the sensor gives. */
    fun notes(got: (us: Double, iso: Double, gains: List<Float>, noise: List<List<Double>>) -> Unit) = handler.post {
        val r = last; val g = r?.get(CaptureResult.COLOR_CORRECTION_GAINS)
        got(now.us, now.iso, if (g == null) emptyList() else listOf(g.red, (g.greenEven + g.greenOdd) / 2, g.blue), r?.get(CaptureResult.SENSOR_NOISE_PROFILE)?.map { listOf(it.first, it.second) }.orEmpty())
    }

    fun end() { handler.post { want = want.copy(active = false); close(); thread.quitSafely(); saver.quitSafely() } }

    private companion object { const val DARK = 3e7 }      // µs times ISO: a 60th at 1800
}
