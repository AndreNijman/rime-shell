package org.rimeos.camera

import android.content.Context
import android.hardware.camera2.CameraCharacteristics.*
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureResult
import android.media.Image
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.max
import kotlin.math.min

/** What one press of the shutter should become. */
data class Wish(
    val mode: Mode, val shape: String, val zoom: Float, val turn: Int, val look: String, val strength: Float, val raw: String, val ev: Double,
    val seconds: Int, val trails: Boolean, val own: Boolean,
)

/** So many frames of so long, at so much gain. */
data class Plan(val us: Double, val iso: Int, val frames: Int, val everyMs: Long, val kind: String, val extraUs: Double = 0.0, val extraIso: Int = 0) {
    /** While the screen is the flash: a fifth of a second of it, or the one frame that was asked to take longer. */
    fun brief() = copy(frames = min(frames, (200_000 / max(us, 33_000.0)).toInt().coerceAtLeast(1)), extraUs = 0.0, extraIso = 0)
}

/** Short times first, for hands shake and lights burn out; `clipped` is how much of the live picture is white already. */
fun plan(w: Wish, us: Double, iso: Int, baseIso: Int, mostIso: Int, longestUs: Double, clipped: Float, still: Boolean): Plan {
    val light = us * iso / baseIso
    fun gained(t: Double, l: Double) = (l / t * baseIso).toInt().coerceIn(baseIso, max(baseIso, mostIso))
    return when (w.mode) {
        Mode.Night -> {
            val longest = min(longestUs, if (still) 250_000.0 else 100_000.0)
            val t = if (w.own) us else (light / 1.5).coerceIn(min(us, longest), longest)
            Plan(t, if (w.own) iso else gained(t, light), if (still) 14 else 12, 0, "photo")
        }
        Mode.Long -> {
            val t = light.coerceIn(100.0, min(longestUs, 250_000.0))
            val n = (w.seconds * 1e6 / max(t, 33_000.0)).toInt().coerceIn(4, 40)
            Plan(t, gained(t, light), n, w.seconds * 1000L / n, if (w.trails) "trails" else "silk")
        }
        else -> if (w.own) Plan(us, iso, if (iso < baseIso * 4) 6 else 10, 0, "photo") else {
            // Bright parts are saved by less light, and the merge brings the dark ones back without noise.
            val less = light * if (clipped > 0.05f) 0.3 else if (clipped > 0.004f) 0.5 else 0.75
            val t = if (us > 8000) max(8000.0, us * less / light) else us * less / light
            val gain = less / t
            val n = if (gain < 1.6) 6 else if (gain < 4) 8 else if (gain < 8) 10 else 13
            val dark = clipped > 0.004f && gain < 4 && light * 1.5 / t < mostIso / baseIso
            Plan(t, gained(t, less), n, 0, "photo", if (dark) min(max(t, 33_000.0), light * 2) else 0.0, if (dark) gained(min(max(t, 33_000.0), light * 2), light * 2) else 0)
        }
    }
}

/** What of the sensor is wanted, as it lies: x, y, width, height from 0 to 1. */
fun crop(w: Int, h: Int, turn: Int, shape: String, zoom: Float): DoubleArray {
    val have = w.toDouble() / h; val long = ratio(shape).toDouble(); val want = if (turn == 90 || turn == 270) long else 1 / long
    var cw = 1.0; var ch = 1.0
    if (want > have) ch = have / want else cw = want / have
    val k = 1.0 / max(1f, zoom); cw *= k; ch *= k
    return doubleArrayOf((1 - cw) / 2, (1 - ch) / 2, cw, ch)
}

fun freshName(c: Context): String {
    val now = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd_HHmmss"))
    var n = 1; var name = now
    while (File(Jobs.folder(c), name).exists() || !used.add(name)) { n++; name = "${now}_$n" }
    return name
}
private val used = java.util.Collections.synchronizedSet(mutableSetOf<String>())

/** The bursts that wait for the maker: one folder each, whole once it has its description. */
object Jobs {
    fun folder(c: Context) = File(c.noBackupFilesDir, "bursts").apply { mkdirs() }
    fun waiting(c: Context) = folder(c).listFiles { f -> File(f, "burst.json").exists() && File(f, "job.json").exists() }.orEmpty().sortedBy { it.name }
}

/** Frames as they come from the sensor, straight to the disk, and then what they are. */
class Burst(private val c: Context, val name: String, private val lens: Lens, private val wish: Wish, private val plan: Plan) {
    private val dir = File(Jobs.folder(c), name).apply { mkdirs() }
    private val frames = mutableMapOf<Long, String>()
    private val said = mutableMapOf<Long, CaptureResult>()
    private var w = 0; private var h = 0; private var stride = 0
    var count = 0; private set

    /** Called for every picture, on the thread that saves them. */
    fun add(image: Image) {
        val p = image.planes[0]
        val name = "%02d.raw".format(count++)
        w = image.width; h = image.height; stride = p.rowStride
        val data = p.buffer; val whole = stride.toLong() * h
        FileOutputStream(File(dir, name)).channel.use { f ->
            while (data.hasRemaining()) f.write(data)
            // The last row may end where its pixels do.
            if (f.position() < whole) { f.write(java.nio.ByteBuffer.allocate(1), whole - 1) }
        }
        synchronized(said) { frames[image.timestamp] = name }
    }
    fun say(r: CaptureResult) { r[CaptureResult.SENSOR_TIMESTAMP]?.let { synchronized(said) { said[it] = r } } }

    fun drop() { dir.deleteRecursively() }

    /** True if there is something to make a photo of. */
    fun finish(): Boolean {
        val all = synchronized(said) { frames.entries.sortedBy { it.key }.mapNotNull { (t, f) -> said[t]?.let { f to it } } }
        if (all.isEmpty()) { drop(); return false }
        val r = all[0].second; val a = lens.about
        val cfa = when (a[SENSOR_INFO_COLOR_FILTER_ARRANGEMENT]) { 1 -> "GRBG"; 2 -> "GBRG"; 3 -> "BGGR"; else -> "RGGB" }
        val black = r[CaptureResult.SENSOR_DYNAMIC_BLACK_LEVEL]?.toList() ?: a[SENSOR_BLACK_LEVEL_PATTERN]?.let { b -> (0..3).map { b.getOffsetForIndex(it % 2, it / 2).toFloat() } } ?: List(4) { 0f }
        val gains = r[CaptureResult.COLOR_CORRECTION_GAINS]
        val ccm = r[CaptureResult.COLOR_CORRECTION_TRANSFORM]?.floats() ?: floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f)
        val turn = if (lens.front) (lens.turn - wish.turn + 360) % 360 else (lens.turn + wish.turn) % 360
        val lensZoom = wish.zoom / lens.zoom
        val about = JSONObject()
            .put("version", 1).put("width", w).put("height", h).put("stride", stride).put("format", "raw16").put("cfa", cfa)
            .put("white", r[CaptureResult.SENSOR_DYNAMIC_WHITE_LEVEL] ?: a[SENSOR_INFO_WHITE_LEVEL] ?: 1023).put("black", list(black))
            .put("wb", if (gains == null) list(listOf(1.9f, 1f, 1.7f)) else { val g = (gains.greenEven + gains.greenOdd) / 2; list(listOf(gains.red / g, 1f, gains.blue / g)) })
            .put("ccm", list(ccm.toList())).put("rotate", turn).put("mirror", false)
            .put("crop", list(crop(w, h, turn, wish.shape, lensZoom).toList())).put("mode", plan.kind).put("ev", wish.ev).put("look", wish.look).put("strength", wish.strength.toDouble())
            .put("lens", JSONObject().put("make", Build.MANUFACTURER).put("model", Build.MODEL).put("focal", lens.focal.toDouble()).put("focal35", lens.focal35.toDouble()).put("fnumber", lens.fnumber.toDouble()).put("base_iso", lens.baseIso))
            .put("taken_ms", System.currentTimeMillis()).put("zone_minutes", ZoneId.systemDefault().rules.getOffset(java.time.Instant.now()).totalSeconds / 60)
        r[CaptureResult.SENSOR_NOISE_PROFILE]?.let { n -> if (n.isNotEmpty()) about.put("noise", list(listOf(n.map { it.first }.average(), n.map { it.second }.average()))) }
        val map = r[CaptureResult.STATISTICS_LENS_SHADING_CORRECTION_MAP]
        if (map != null && a[SENSOR_INFO_LENS_SHADING_APPLIED] != true && map.columnCount >= 2 && map.rowCount >= 2)
            about.put("shading", JSONObject().put("width", map.columnCount).put("height", map.rowCount).put("gains", list(FloatArray(map.gainFactorCount).also { map.copyGainFactors(it, 0) }.toList())))
        about.put("frames", JSONArray().apply {
            for ((f, s) in all) put(JSONObject().put("file", f).put("exposure_us", (s[CaptureResult.SENSOR_EXPOSURE_TIME] ?: (plan.us * 1000).toLong()) / 1000.0).put("gain", (s[CaptureResult.SENSOR_SENSITIVITY] ?: plan.iso) / lens.baseIso.toDouble()))
        })
        // Cropped far into a small sensor there is more to be had than the sensor's own grid: the hand's shake fills it in.
        val kept = w.toLong() * h / max(1f, lensZoom * lensZoom)
        val scale = if (plan.kind == "photo" && plan.iso < lens.baseIso * 6 && all.size >= 5) (if (kept < 7_000_000) 1.5 else 1.0) else 1.0
        File(dir, "job.json").writeText(JSONObject().put("name", name).put("raw", wish.raw).put("scale", scale).toString())
        // The description last: a burst with one is whole.
        val t = File(dir, "burst.part"); t.writeText(about.toString()); t.renameTo(File(dir, "burst.json"))
        return true
    }
    private fun list(v: List<Number>) = JSONArray().apply { v.forEach { put(it.toDouble()) } }
}
