package org.rimeos.camera

import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

// What the app works out by itself, the same as camera.js does for Rime's own Camera app.

/** What a tap on the flash goes through. */
val FLASHES = listOf(Choice("off", "Off"), Choice("auto", "Auto"), Choice("on", "On"))

enum class Mode(val title: String) { Long("Long"), Night("Night"), Photo("Photo"), Video("Video"), Pro("Pro") }

data class Step(val value: Double, val name: String, val whole: Boolean)
data class Choice<T>(val value: T, val name: String, val about: String = "")

val TIMERS = listOf(0, 3, 10)
// Long side to short side. "Full" is a phone's whole screen, "Wide" what cinemas show.
val PHOTO_SHAPES = listOf(Choice("4:3", "4:3"), Choice("3:2", "3:2"), Choice("16:9", "16:9"), Choice("20:9", "Full"), Choice("5:4", "4:5"), Choice("1:1", "1:1"))
val FILM_SHAPES = listOf(Choice("16:9", "16:9"), Choice("20:9", "Full"), Choice("2.39:1", "Wide"), Choice("5:4", "4:5"), Choice("1:1", "1:1"))
val LAPSES = listOf(1, 10, 30, 120)
val SECONDS = listOf(1, 2, 4, 8, 15, 30, 60)
val RAWS = listOf(
    Choice("", "No"), Choice("merged", "Merged", "A DNG of all the frames together, the cleanest. About 30 MB"),
    Choice("sensor", "One frame", "A DNG of one frame just as the sensor gave it. About 20 MB"),
)

fun ratio(shape: String): Float {
    val p = shape.split(":").map { it.toFloatOrNull() ?: 0f }
    return if (p.size == 2 && p[0] > 0 && p[1] > 0) min(max(p[0], p[1]) / min(p[0], p[1]), 2.4f) else 4 / 3f
}

// Thirds of a stop, by the names photographers know them.
val SHUTTERS = listOf(8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320, 250, 200, 160, 125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4)
    .map { Step(1e6 / it, "1/$it", it in listOf(8000, 4000, 2000, 1000, 500, 250, 125, 60, 30, 15, 8, 4)) }
val ISOS = listOf(50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400)
    .map { Step(it.toDouble(), "$it", it in listOf(50, 100, 200, 400, 800, 1600, 3200, 6400)) }
val KELVINS = (2000..10000 step 100).map { Step(it.toDouble(), "$it K", it % 1000 == 0) }
val DISTANCES = (0..100 step 2).map { Step(it / 100.0, if (it == 0) "Far" else if (it == 100) "Near" else "$it", it % 20 == 0) }
val EVS = (-12..12).map { Step(it / 3.0, ev(it / 3.0), it % 3 == 0) }
val STRENGTHS = (0..100 step 5).map { Step(it / 100.0, "$it%", it % 25 == 0) }

fun ev(v: Double): String { val r = (v * 10).roundToInt() / 10.0; return if (r == 0.0) "0" else (if (r > 0) "+" else "−") + "%.1f".format(java.util.Locale.ROOT, abs(r)).removeSuffix(".0") }
fun shutter(us: Double) = if (us <= 0) "" else if (us >= 300000) "%.1f s".format(java.util.Locale.ROOT, us / 1e6) else nearest(SHUTTERS, us).name
fun kelvin(k: Double) = if (k <= 0) "" else "${(k / 50).roundToInt() * 50} K"

/** The step nearest to a value; light goes by how many times more it is. */
fun index(steps: List<Step>, value: Double): Int {
    val times = steps.first().value > 0 && steps.last().value > 0
    return steps.indices.minBy { if (times) abs(ln(steps[it].value / max(value, 1e-9))) else abs(steps[it].value - value) }
}
fun nearest(steps: List<Step>, value: Double) = steps[index(steps, value)]
fun <T> next(list: List<T>, now: T) = list[(list.indexOf(now) + 1) % list.size]
fun beside(mode: Mode, by: Int) = Mode.entries[(mode.ordinal + by).coerceIn(0, Mode.entries.size - 1)]

fun time(seconds: Double): String {
    val s = seconds.toInt(); fun two(n: Int) = n.toString().padStart(2, '0')
    return if (s >= 3600) "${s / 3600}:${two(s / 60 % 60)}:${two(s % 60)}" else "${s / 60}:${two(s % 60)}"
}
fun zoom(z: Float): String { val s = "%.1f".format(java.util.Locale.ROOT, z); return if (z < 0.995f) s.removePrefix("0") else s.removeSuffix(".0") }

/** The zooms that have a button: each camera at the back, and what the main one gives without making pixels up. */
fun stops(zooms: List<Float>): List<Float> = (zooms + listOf(2f, 5f).filter { z -> zooms.isNotEmpty() && zooms.none { abs(it - z) < 0.3f } }).distinct().sorted()
fun stop(list: List<Float>, z: Float) = max(0, list.indexOfLast { z >= it - 0.01f })

/** "20270102_030405_2.jpg", said by a person. */
fun whenTaken(at: LocalDateTime, today: LocalDate = LocalDate.now()): String {
    val day = when (ChronoUnit.DAYS.between(at.toLocalDate(), today)) {
        0L -> "Today"
        1L -> "Yesterday"
        else -> "${at.dayOfMonth} ${at.month.name.lowercase().replaceFirstChar(Char::uppercase)}" + if (at.year == today.year) "" else " ${at.year}"
    }
    return "$day, ${at.hour}:${at.minute.toString().padStart(2, '0')}"
}

// ── Looks' names ────────────────────────────────────────────────────────────
private val FOR_LOG = Regex("(^|[^a-z])((s|v|c|d|f|n|j|canon|blackmagic)[- _]?)?log(c|[0-9]*)([^a-z]|$)", RegexOption.IGNORE_CASE)
/** "LOG_to_709", "S-Log3": made for flat pictures, not for finished ones. */
fun forLog(words: String) = FOR_LOG.containsMatchIn(words)

private fun simple(s: String) = s.trim().replace(Regex("\\s+"), " ")
fun cleaned(s: String): String = simple(s.map { c -> if (c == '_' || c == '/' || c == '\uFFFD' || c.isISOControl()) ' ' else c }.joinToString("")).trimStart('.').take(60).trim()

/** "Gray (3)" is "Gray 3", and "Night - LOG 07" is "Night 07" now that it is made to fit. */
fun titled(name: String, log: Boolean): String {
    val s = name.replace(Regex("\\s*\\((\\d+)\\)$"), " $1")
    if (!log) return s
    val without = simple(s.replace(Regex("(^|[^\\p{L}\\d])log(?=$|[^\\p{L}\\d])", RegexOption.IGNORE_CASE), "$1").replace(Regex("\\s+-\\s*(?=\\d|$)|^\\s*-\\s*"), " "))
    return if (without.isNotEmpty() && !without[0].isDigit()) without else s
}

/** "LUT - Teal", "LUT - Rose": what every name in a pack begins with says nothing. */
fun shortened(names: List<String>): List<String> {
    if (names.size < 3) return names
    val n = Regex("^.*[^0-9 ]( - | |-)(?=[^ -])").find(names.reduce { a, b -> a.commonPrefixWith(b) } + "x")?.value?.length ?: return names
    val cut = names.map { it.drop(n) }
    // Nothing but numbers would be left: they need their word.
    return if (cut.all { it.firstOrNull()?.isDigit() == true }) { val word = names[0].take(n).substringBefore(" - ").trim(); cut.map { "$word $it" } } else cut
}
