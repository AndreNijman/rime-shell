package org.rimeos.camera

import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.abs

/** Rime's phone look, in the dark the camera always has. */
object Paint {
    val page = Color(0xff151515); val card = Color(0xff222222); val raised = Color(0xff343434); val outline = Color(0xff4a4a4a)
    val ink = Color.White; val second = Color(0xffa3a3a3); val lit = Color.White; val litInk = Color(0xff151515); val block = Color(0xffffb48f); val blockInk = Color(0xff1c1310)
    val font = FontFamily(Font(R.font.figtree_regular), Font(R.font.figtree_medium, FontWeight.Medium), Font(R.font.figtree_semibold, FontWeight.SemiBold))
}
val EDGE = 12.dp; val INSET = 22.dp; val PAD = 20.dp; val GAP = 10.dp
val SOFT = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
fun <T> soft(ms: Int = 320) = tween<T>(ms, easing = SOFT)

fun View.tick() { performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
fun View.click() { performHapticFeedback(HapticFeedbackConstants.CONFIRM) }

@Composable
fun Line(
    text: String, modifier: Modifier = Modifier, size: TextUnit = 17.sp, color: Color = Paint.ink, weight: FontWeight = FontWeight.Medium, lines: Int = Int.MAX_VALUE, align: TextAlign = TextAlign.Start, figures: Boolean = false,
) = BasicText(text, modifier, TextStyle(color, size, weight, fontFamily = Paint.font, textAlign = align, lineHeight = size * 1.35f, fontFeatureSettings = if (figures) "tnum" else null), maxLines = lines, overflow = TextOverflow.Ellipsis)

/** Something to press that gives a little under the finger, without a ripple. */
fun Modifier.press(name: String, role: Role = Role.Button, on: Boolean = true, chosen: Boolean? = null, give: Float = 0.96f, act: () -> Unit) = composed {
    val from = remember { MutableInteractionSource() }; val down by from.collectIsPressedAsState()
    val s by animateFloatAsState(if (down) give else 1f, soft(if (down) 120 else 320), label = "press")
    this.scale(s).clickable(from, null, on, name, role, act).semantics { contentDescription = name; if (chosen != null) selected = chosen }
}

// ── Symbols: Rime's own line drawings (src/apps/kit/symbols.js), 24 units square ──
private val LINES = mapOf(
    "back" to listOf("M14.5 5.5 8 12l6.5 6.5"), "next" to listOf("M9.5 6l6 6-6 6"), "plus" to listOf("M12 5.5v13M5.5 12h13"), "check" to listOf("M5.5 12.5l4.3 4.3 8.7-9.6"),
    "flip" to listOf("M19.6 10.2A8 8 0 0 0 5.6 7.4L4 9.2M4.4 13.8a8 8 0 0 0 14 2.8l1.6-1.8", "M4 5v4.2h4.2M20 19v-4.2h-4.2"),
    "timer" to listOf("M12 6.5a7 7 0 1 0 0.01 0z", "M12 10v3.5l2.3 1.6M10 3.5h4M12 3.5v3"),
    "sliders" to listOf("M4 8h8.5M17.5 8H20M4 16h2.5M11.5 16H20", "M15 5.6a2.4 2.4 0 1 0 0.01 0z", "M9 13.6a2.4 2.4 0 1 0 0.01 0z"),
    "find" to listOf("M10.8 4.6a6.2 6.2 0 1 0 0.01 0z", "M15.4 15.4 20 20"),
    "looks" to listOf("M12 4a4.8 4.8 0 1 0 0.01 0z", "M8.4 10.2a4.8 4.8 0 1 0 0.01 0z", "M15.6 10.2a4.8 4.8 0 1 0 0.01 0z"),
    "heart" to listOf("M12 19.5S4 14.9 4 9.3A4.3 4.3 0 0 1 12 7a4.3 4.3 0 0 1 8 2.3c0 5.6-8 10.2-8 10.2Z"), "hearted" to listOf("*M12 19.5S4 14.9 4 9.3A4.3 4.3 0 0 1 12 7a4.3 4.3 0 0 1 8 2.3c0 5.6-8 10.2-8 10.2Z"),
    "lock" to listOf("M7.9 11h8.2a2.4 2.4 0 0 1 2.4 2.4v4a2.4 2.4 0 0 1-2.4 2.4H7.9a2.4 2.4 0 0 1-2.4-2.4v-4A2.4 2.4 0 0 1 7.9 11Z", "M8.5 11V8.2a3.5 3.5 0 0 1 7 0V11"),
    "mic" to listOf("M12 3.5a3 3 0 0 1 3 3V11a3 3 0 0 1-6 0V6.5a3 3 0 0 1 3-3Z", "M5.8 11.5a6.2 6.2 0 0 0 12.4 0M12 17.7v2.8"),
    "play" to listOf("*M8.2 5.6v12.8a.6.6 0 0 0 .9.5l10-6.4a.6.6 0 0 0 0-1l-10-6.4a.6.6 0 0 0-.9.5Z"),
    "bin" to listOf("M4.8 7h14.4M9.5 7V5.2a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1V7M6.6 7l.8 11.4a1.6 1.6 0 0 0 1.6 1.4h6a1.6 1.6 0 0 0 1.6-1.4L17.4 7M10.3 10.8v5M13.7 10.8v5"),
    "sun" to listOf("M12 8a4 4 0 1 0 0.01 0z", "M12 3.5v1.6M12 18.9v1.6M3.5 12h1.6M18.9 12h1.6M6 6l1.1 1.1M16.9 16.9 18 18M18 6l-1.1 1.1M7.1 16.9 6 18"),
    "share" to listOf("M12 14.5V4M8 7.8 12 4l4 3.8", "M6.5 11.5H6a1.5 1.5 0 0 0-1.5 1.5v5.5A1.5 1.5 0 0 0 6 20h12a1.5 1.5 0 0 0 1.5-1.5V13a1.5 1.5 0 0 0-1.5-1.5h-.5"),
    "torch" to listOf("M13.2 3.5 6.5 13.2h5l-.9 7.3 6.9-10h-5.1z"),
)
private val drawn = LINES.mapValues { (_, l) -> l.map { it.startsWith("*") to PathParser().parsePathString(it.removePrefix("*")).toPath() } }

@Composable
fun Symbol(glyph: String, size: Dp = 24.dp, color: Color = Paint.ink, modifier: Modifier = Modifier) = Canvas(modifier.size(size)) {
    scale(this.size.width / 24f, Offset.Zero) { for ((full, p) in drawn[glyph].orEmpty()) { if (full) drawPath(p, color, style = Fill); drawPath(p, color, style = Stroke(1.9f, cap = StrokeCap.Round, join = StrokeJoin.Round)) } }
}

@Composable
fun standing(turn: Int): Float {
    // The short way round.
    var at by remember { mutableFloatStateOf(-turn.toFloat()) }
    LaunchedEffect(turn) { var to = -turn.toFloat(); while (to - at > 180) to -= 360; while (to - at < -180) to += 360; at = to }
    return animateFloatAsState(at, soft(), label = "turn").value
}

@Composable
fun Round(glyph: String, name: String, modifier: Modifier = Modifier, size: Dp = 52.dp, fill: Color = Color.Transparent, ink: Color = Paint.ink, turn: Int = 0, symbol: Dp = 24.dp, on: Boolean = true, act: () -> Unit) =
    Box(modifier.size(size).press(name, on = on, act = act).clip(CircleShape).background(fill), Alignment.Center) { Symbol(glyph, symbol, ink, Modifier.rotate(standing(turn))) }

@Composable
fun Pill(label: String, modifier: Modifier = Modifier, name: String = label, lit: Boolean = false, on: Boolean = true, act: () -> Unit) =
    Box(modifier.height(40.dp).press(name, on = on, act = act).clip(CircleShape).background(if (lit) Paint.lit else Paint.raised).padding(horizontal = 18.dp), Alignment.Center) { Line(label, size = 15.sp, weight = FontWeight.SemiBold, color = if (!on) Paint.second else if (lit) Paint.litInk else Paint.ink, lines = 1) }

/** Words to choose from, in a row, a thin slanted line between each two. */
@Composable
fun <T> Words(options: List<Choice<T>>, value: T, modifier: Modifier = Modifier, size: TextUnit = 17.sp, apart: Dp = GAP, chosen: (T) -> Unit) {
    val view = LocalView.current
    Row(modifier.height(48.dp).semantics { selectableGroup() }, verticalAlignment = Alignment.CenterVertically) {
        options.forEachIndexed { i, o ->
            if (i > 0) Box(Modifier.size(1.dp, 18.dp).rotate(18f).background(Paint.outline))
            val on = o.value == value
            val ink by animateColorAsState(if (on) Paint.ink else Paint.second, soft(), label = "word")
            Box(Modifier.fillMaxHeight().press(o.name, Role.RadioButton, chosen = on, give = 1f) { view.tick(); chosen(o.value) }.padding(horizontal = apart), Alignment.Center) { Line(o.name, size = size, color = ink, weight = if (on) FontWeight.SemiBold else FontWeight.Medium, lines = 1) }
        }
    }
}

/** A scale that is drawn past its mark by a finger and comes to rest on a step. */
@Composable
fun Ruler(steps: List<Step>, value: Double, name: String, modifier: Modifier = Modifier, lit: Boolean = true, moved: (Double) -> Unit) {
    val view = LocalView.current
    BoxWithConstraints(modifier.height(52.dp).semantics { contentDescription = name; stateDescription = nearest(steps, value).name }, Alignment.Center) {
        val one = 11.dp; val side = (maxWidth - one) / 2
        key(steps) {
            val list = rememberLazyListState(index(steps, value))
            val held = list.isScrollInProgress; val say by rememberUpdatedState(moved)
            LaunchedEffect(value, held) { if (!held) { val to = index(steps, value); if (list.firstVisibleItemIndex != to || list.firstVisibleItemScrollOffset != 0) list.scrollToItem(to) } }
            LaunchedEffect(list) {
                var before = -1
                snapshotFlow { Triple(list.isScrollInProgress, list.firstVisibleItemIndex, list.firstVisibleItemScrollOffset) }.collect { (going, i, off) ->
                    if (!going) { before = -1; return@collect }
                    val at = (i + if (off > 0 && off * 2 > (list.layoutInfo.visibleItemsInfo.firstOrNull()?.size ?: 1)) 1 else 0).coerceIn(steps.indices)
                    if (before in steps.indices && at != before) { view.tick(); say(steps[at].value) }
                    before = at
                }
            }
            LazyRow(Modifier.fillMaxSize(), list, PaddingValues(horizontal = side), flingBehavior = rememberSnapFlingBehavior(list), verticalAlignment = Alignment.CenterVertically) {
                itemsIndexed(steps) { _, s -> Box(Modifier.width(one).fillMaxHeight(), Alignment.Center) { Box(Modifier.size(1.5.dp, if (s.whole) 20.dp else 10.dp).background(if (s.whole) Paint.second else Paint.outline, CircleShape)) } }
            }
        }
        Box(Modifier.size(3.dp, 34.dp).background(if (lit) Paint.ink else Paint.second, CircleShape))
    }
}

@Composable
fun Group(modifier: Modifier = Modifier, of: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().clip(RoundedCornerShape(30.dp)).background(Paint.card), content = of)
@Composable
fun Section(text: String) = Line(text, Modifier.padding(start = 6.dp, top = 24.dp, bottom = GAP), 20.sp, weight = FontWeight.SemiBold)

@Composable
fun Row2(label: String, detail: String = "", end: String = "", glyph: String = "next", act: () -> Unit) =
    Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).press(label, give = 1f, act = act).padding(horizontal = PAD, vertical = EDGE), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) { Line(label); if (detail != "") Line(detail, size = 15.sp, color = Paint.second) }
        if (end != "") Line(end, Modifier.padding(start = GAP), color = Paint.second, lines = 1)
        if (glyph != "") Symbol(glyph, 20.dp, Paint.second, Modifier.padding(start = 6.dp))
    }

@Composable
fun SwitchRow(label: String, on: Boolean, detail: String = "", act: (Boolean) -> Unit) {
    val view = LocalView.current; val at by animateFloatAsState(if (on) 1f else 0f, soft(), label = "switch")
    Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).press(label, Role.Switch, give = 1f) { view.tick(); act(!on) }.semantics { toggleableState = androidx.compose.ui.state.ToggleableState(on) }.padding(horizontal = PAD, vertical = EDGE), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).padding(end = EDGE)) { Line(label); if (detail != "") Line(detail, size = 15.sp, color = Paint.second) }
        Box(Modifier.size(50.dp, 30.dp).background(androidx.compose.ui.graphics.lerp(Paint.raised, Paint.lit, at), CircleShape)) {
            Box(Modifier.offset(x = 4.dp + 20.dp * at, y = 4.dp).size(22.dp).background(androidx.compose.ui.graphics.lerp(Paint.second, Paint.litInk, at), CircleShape))
        }
    }
}

@Composable
fun <T> Pick(label: String, options: List<Choice<T>>, value: T, chosen: (T) -> Unit) = Column(Modifier.fillMaxWidth().padding(top = EDGE, bottom = 4.dp)) {
    Line(label, Modifier.padding(horizontal = PAD))
    Words(options, value, Modifier.padding(horizontal = PAD - GAP), 15.sp, chosen = chosen)
    options.firstOrNull { it.value == value }?.about?.takeIf { it != "" }?.let { Line(it, Modifier.padding(start = PAD, end = PAD, bottom = GAP), 15.sp, Paint.second) }
}
