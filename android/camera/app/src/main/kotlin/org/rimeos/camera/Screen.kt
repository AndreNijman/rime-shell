package org.rimeos.camera

import android.graphics.RectF
import android.view.SurfaceHolder
import android.view.SurfaceView
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.hypot

/** What lies open beside the camera itself. */
class Open { var sheet by mutableStateOf(""); var viewer by mutableStateOf(false); var tray by mutableStateOf("usual"); var count by mutableIntStateOf(0)
    /** The catalogue of looks, where in it, and what is searched for. */
    var all by mutableStateOf(false); var place by mutableStateOf(""); var typed by mutableStateOf("")
}

/**
 * The live picture on a card and under it, where a thumb is, the looks or the settings of the way of taking pictures that is
 * chosen, those ways, and the shutter.
 */
@Composable
fun Screen(m: Model, open: Open, ask: (String) -> Unit) {
    val view = LocalView.current
    val press = { pressed(m, open, view) }
    LaunchedEffect(open.count) { if (open.count > 0) { delay(1000); if (open.count > 0) { open.count--; if (open.count == 0) { view.click(); m.shoot() } else view.tick() } } }
    LaunchedEffect(open.viewer) { m.cover(open.viewer) }
    Box(Modifier.fillMaxSize().background(Paint.page)) {
        BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.systemBars.union(WindowInsets.displayCutout)).widthIn(max = 480.dp).align(Alignment.Center)) {
            val tall = ratio(m.aspect)
            // Such a picture takes the room of the looks too, and they come over it when they are asked for.
            val big = tall > 1.51f
            val what = if (m.filming || open.count > 0) "" else when (open.tray) {
                "shape", "strength", "looks" -> open.tray
                else -> if (m.mode == Mode.Pro) "pro" else if (m.mode == Mode.Long) "long" else if (big) "" else "looks"
            }
            if (open.all) { Browser(m, open, maxWidth, maxHeight); return@BoxWithConstraints }
            val trayHigh = if (what == "looks") 162.dp else 118.dp
            val over = big && what != "shape"
            val foot = 108.dp; val modes = 48.dp; val top = 56.dp
            val room = maxHeight - top - foot - modes - GAP - if (over) 0.dp else trayHigh
            val wide = min(maxWidth - EDGE * 2, room / tall)
            val w by animateDpAsState(wide, soft(), label = "w"); val h by animateDpAsState(wide * tall, soft(), label = "h")
            val x = (maxWidth - w) / 2; val y = top + maxOf(0.dp, room - h) / 2

            Glass(m, x, y, w, h)
            Picture(m, open, Modifier.offset(x, y).size(w, h), big, what)
            Top(m, open)
            if (what != "") Box(
                Modifier.align(Alignment.BottomCenter).padding(bottom = foot + modes + if (over) GAP else 0.dp).fillMaxWidth().height(trayHigh).background(if (over) Paint.page else Color.Transparent).pointerInput(Unit) { awaitEachGesture { awaitFirstDown() } }, Alignment.Center,
            ) { Tray(m, open, what, big) }
            val quiet by animateFloatAsState(if (m.filming || open.count > 0) 0f else 1f, tween(160), label = "modes")
            if (quiet > 0) Box(Modifier.align(Alignment.BottomCenter).padding(bottom = foot).fillMaxWidth().alpha(quiet), Alignment.Center) { Words(Mode.entries.map { Choice(it, it.title) }, m.mode) { turnTo(m, open, it); if (it == Mode.Video) ask("sound") } }
            Foot(m, open, Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(foot), press)
        }
        Viewer(m, open)
        Sheet(m, open)
        Notice(m)
        // The flash of the camera in front. Warm rather than blue, as skin is.
        if (m.glow) {
            val window = androidx.activity.compose.LocalActivity.current?.window
            DisposableEffect(window) {
                fun bright(v: Float) { window?.let { w -> w.attributes = w.attributes.also { it.screenBrightness = v } } }
                bright(1f); onDispose { bright(android.view.WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE) }
            }
            Box(Modifier.fillMaxSize().background(Color(0xfffff4e6)))
        }
    }
}

fun turnTo(m: Model, open: Open, to: Mode) { if (!m.filming && open.count == 0) { open.tray = "usual"; m.go(to) } }

fun pressed(m: Model, open: Open, view: android.view.View) {
    if (m.filming) { view.click(); m.stopFilm(); return }
    if (open.count > 0) { open.count = 0; return }
    if (!m.now.ready || open.viewer || m.progress >= 0) return
    open.sheet = ""; if (open.tray == "shape") open.tray = "usual"
    if (m.timer > 0) { open.count = m.timer; return }
    view.click(); m.shoot()
}

/** The screen's own surface behind everything: the card in it is drawn with the picture, corners and all. */
@Composable
internal fun Glass(m: Model, x: Dp, y: Dp, w: Dp, h: Dp) {
    with(LocalDensity.current) { val r = RectF(x.toPx(), y.toPx(), (x + w).toPx(), (y + h).toPx()); val c = 34.dp.toPx(); SideEffect { m.card(r, c) } }
    AndroidView({ c ->
        SurfaceView(c).apply {
            holder.setFormat(android.graphics.PixelFormat.RGBX_8888)
            holder.addCallback(object : SurfaceHolder.Callback {
                override fun surfaceCreated(s: SurfaceHolder) = Unit
                override fun surfaceChanged(s: SurfaceHolder, f: Int, w: Int, h: Int) { m.screen(s, s.surface) }
                override fun surfaceDestroyed(s: SurfaceHolder) { m.screen(s, null) }
            })
        }
    }, Modifier.fillMaxSize())
}

@Composable
private fun BoxScope.Top(m: Model, open: Open) = Box(Modifier.align(Alignment.TopCenter).fillMaxWidth().height(56.dp).padding(horizontal = 6.dp)) {
    val view = LocalView.current
    if (!m.filming) {
        Row(Modifier.align(Alignment.CenterStart), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.height(48.dp).press("Timer, " + if (m.timer > 0) "${m.timer} seconds" else "off") { view.tick(); m.chooseTimer(next(TIMERS, m.timer)) }.padding(horizontal = EDGE), verticalAlignment = Alignment.CenterVertically) {
                Symbol("timer", modifier = Modifier.rotate(standing(m.turn)))
                if (m.timer > 0) Line("${m.timer} s", Modifier.padding(start = 6.dp), 15.sp, weight = FontWeight.SemiBold)
            }
            if (m.flashes) {
                val is_ = FLASHES.first { it.value == m.lamp }; val on = m.lamp != "off"
                Row(Modifier.height(44.dp).press("Flash, ${is_.name.lowercase()}") { view.tick(); m.chooseLamp(next(FLASHES.map { it.value }, m.lamp)) }.clip(CircleShape).background(if (m.lamp == "on") Paint.lit else Color.Transparent).padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    val ink = if (m.lamp == "on") Paint.litInk else if (on) Paint.ink else Paint.second
                    Symbol("torch", color = ink, modifier = Modifier.rotate(standing(m.turn)))
                    if (on) Line(is_.name, Modifier.padding(start = 4.dp), 15.sp, ink, weight = FontWeight.SemiBold, lines = 1)
                }
            }
            if (m.film && m.flash()) Round("torch", if (m.torch) "Light off" else "Light on", size = 44.dp, fill = if (m.torch) Paint.lit else Color.Transparent, ink = if (m.torch) Paint.litInk else Paint.ink, turn = m.turn) { view.tick(); m.light(!m.torch) }
        }
        val out = listOf(if (m.film && m.lapse > 1) "Time lapse ${m.lapse}×" else if (m.slow) "Slow motion, no sound" else "", if (!m.film && m.raw != "" && m.now.raw) "RAW" else "").filter { it != "" }.joinToString("  ")
        if (out != "") Line(out, Modifier.align(Alignment.Center), 15.sp, Paint.second, lines = 1)
        Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically) {
            val name = (if (m.film) FILM_SHAPES else PHOTO_SHAPES).firstOrNull { it.value == m.aspect }?.name ?: m.aspect; val on = open.tray == "shape"
            Box(Modifier.height(44.dp).widthIn(min = 44.dp).press("Shape, $name") { view.tick(); open.tray = if (on) "usual" else "shape" }.clip(CircleShape).background(if (on) Paint.lit else Color.Transparent).padding(horizontal = 10.dp), Alignment.Center) { Line(name, size = 15.sp, weight = FontWeight.SemiBold, color = if (on) Paint.litInk else Paint.ink, lines = 1) }
            Round("sliders", "Settings", turn = m.turn) { open.sheet = "all" }
        }
    } else Box(Modifier.align(Alignment.Center).height(40.dp).clip(CircleShape).background(Paint.block).padding(horizontal = 18.dp), Alignment.Center) { Line(time(m.filmed), weight = FontWeight.SemiBold, color = Paint.blockInk, figures = true, lines = 1) }
}

/** What lies on the picture, and the fingers on it. */
@Composable
private fun Picture(m: Model, open: Open, modifier: Modifier, big: Boolean, what: String) {
    val view = LocalView.current; val density = LocalDensity.current
    val dark = remember { Animatable(0f) }
    LaunchedEffect(m.blinks) { if (m.blinks > 0) { dark.snapTo(1f); dark.animateTo(0f, tween(260)) } }
    var quiet by remember { mutableStateOf(false) }; var touched by remember { mutableIntStateOf(0) }
    LaunchedEffect(m.spot, touched) { quiet = false; if (m.spot != null) { delay(4000); quiet = true } }
    BoxWithConstraints(modifier.clip(RoundedCornerShape(34.dp)).semantics { contentDescription = "What the camera sees" }.pointerInput(Unit) {
        awaitEachGesture {
            val first = awaitFirstDown(requireUnconsumed = true)
            val slop = 8.dp.toPx(); val from = first.position; var way = ""; val z0 = m.zoom; var z = 1f; val ev0 = m.ev; var held = false; var at = from; val began = first.uptimeMillis
            while (true) {
                val e = (if (way == "" && !held) { val left = 450 - (android.os.SystemClock.uptimeMillis() - began); if (left > 0) withTimeoutOrNull(left) { awaitPointerEvent() } else null } else awaitPointerEvent())
                if (e == null) { held = true; if (m.now.ready) { view.click(); m.lookAt(from.x / size.width, from.y / size.height, true) }; continue }
                if (e.changes.count { it.pressed } >= 2) { way = "zoom"; z *= e.calculateZoom(); m.zoomTo(z0 * z); e.changes.forEach { it.consume() } }
                val p = e.changes.first(); at = p.position
                val dx = at.x - from.x; val dy = at.y - from.y
                if (way == "" && !held && hypot(dx, dy) > slop) way = if (abs(dx) > abs(dy)) "x" else if (m.spot != null) "y" else "-"
                if (way == "y") { m.lighter(ev0 - dy / 40.dp.toPx()); touched++ }
                if (way != "" && way != "-") e.changes.forEach { if (it.positionChanged()) it.consume() }
                if (e.changes.none { it.pressed }) break
            }
            if (!m.now.ready) return@awaitEachGesture
            if (way == "" && !held) { if (m.locked) m.lookAround() else m.lookAt(from.x / size.width, from.y / size.height, false) }
            else if (way == "x" && abs(at.x - from.x) > 50.dp.toPx()) { val to = beside(m.mode, if (at.x < from.x) 1 else -1); if (to != m.mode) { view.tick(); turnTo(m, open, to) } }
        }
    }) {
        val wide = maxWidth
        if (!m.now.ready) Box(Modifier.fillMaxSize().background(Paint.raised), Alignment.Center) {
            if (m.error != "") Column(Modifier.padding(PAD), horizontalAlignment = Alignment.CenterHorizontally) {
                Line(m.error, size = 20.sp, align = TextAlign.Center, weight = FontWeight.SemiBold)
                val exact = Trouble.last
                if (exact != "" && exact != m.error) Line(exact, Modifier.padding(top = GAP), 13.sp, Paint.second, align = TextAlign.Center, lines = 9)
                var copied by remember(m.error) { mutableStateOf(false) }
                val context = androidx.compose.ui.platform.LocalContext.current
                Pill(if (copied) "Copied" else "Copy the details", Modifier.padding(top = PAD), lit = !copied) { Trouble.copy(context, m.report()); copied = true }
            }
        }
        if (m.grid && m.now.ready) Canvas(Modifier.fillMaxSize()) {
            val c = Color.White.copy(alpha = 0.45f)
            for (i in 1..2) { drawLine(c, Offset(size.width * i / 3, 0f), Offset(size.width * i / 3, size.height), 1.dp.toPx()); drawLine(c, Offset(0f, size.height * i / 3), Offset(size.width, size.height * i / 3), 1.dp.toPx()) }
        }
        if (dark.value > 0) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = dark.value)))
        m.spot?.takeIf { m.now.ready }?.let { (px, py) ->
            val land = remember(m.spot) { Animatable(1.25f) }; LaunchedEffect(m.spot) { land.animateTo(1f, soft()) }
            val seen by animateFloatAsState(if (quiet && !m.locked) 0.45f else 1f, tween(200), label = "spot")
            val cx = maxWidth * px; val cy = maxHeight * py
            Box(Modifier.offset(cx - 38.dp, cy - 38.dp).size(76.dp).scale(land.value).alpha(seen).border(2.dp, Color.White, CircleShape))
            if (!m.locked && !quiet) Box(Modifier.offset(if (cx + 82.dp > wide) cx - 74.dp else cx + 46.dp, cy - 60.dp).size(28.dp, 120.dp)) {
                Box(Modifier.align(Alignment.Center).size(2.dp, 120.dp).background(Color.White.copy(alpha = 0.6f), CircleShape))
                Box(Modifier.offset(y = 92.dp * (0.5f - m.ev.toFloat() / 8)).size(28.dp).background(Paint.page, CircleShape), Alignment.Center) { Symbol("sun", 18.dp) }
            }
        }
        Row(Modifier.align(Alignment.TopCenter).padding(top = EDGE), Arrangement.spacedBy(6.dp)) {
            if (m.locked) Row(Modifier.height(40.dp).press("Light and focus are held") { m.lookAround() }.clip(CircleShape).background(Paint.raised).padding(horizontal = 14.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Symbol("lock", 18.dp); Line("Held", size = 15.sp, weight = FontWeight.SemiBold) }
            if (m.filming && m.loud.isNotEmpty()) Row(Modifier.height(40.dp).clip(CircleShape).background(Paint.card).padding(horizontal = 14.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Symbol("mic", 18.dp)
                Column(verticalArrangement = Arrangement.spacedBy(3.dp)) { m.loud.forEach { l -> val at = (1 + 20 * kotlin.math.log10(maxOf(l, 1e-4f)) / 60).coerceIn(0.02f, 1f); Box(Modifier.size(70.dp, 3.dp).background(Paint.outline, CircleShape)) { Box(Modifier.fillMaxHeight().width(70.dp * at).background(if (l > 0.97f) Paint.block else Paint.ink, CircleShape)) } } }
            }
        }
        if (m.counts && m.now.ready) Canvas(Modifier.padding(EDGE).size(108.dp, 56.dp).clip(RoundedCornerShape(16.dp)).background(Paint.page).padding(GAP)) {
            val n = m.histogram.size; val one = size.width / n
            m.histogram.forEachIndexed { i, v -> val t = maxOf(1f, size.height * kotlin.math.sqrt(v)); drawRect(if (i >= n - 1 && v > 0.05f) Paint.block else Paint.ink, Offset(i * one, size.height - t), Size(one + 0.5f, t)) }
        }
        val covered = big && what != ""
        val stops = if (m.front) emptyList() else m.stops
        if (stops.size > 1 && m.now.ready && !covered) Zooms(m, stops, Modifier.align(Alignment.BottomCenter).padding(bottom = EDGE))
        if (what != "looks" && what != "shape" && what != "strength" && !m.filming && m.now.ready && (big || m.mode == Mode.Long || m.mode == Mode.Pro))
            Round("looks", "Looks", Modifier.align(Alignment.BottomEnd).padding(EDGE).padding(bottom = if (wide < 340.dp) 54.dp else 0.dp), 48.dp, if (m.look != "") Paint.lit else Paint.page, if (m.look != "") Paint.litInk else Paint.ink, m.turn) { open.tray = "looks" }
        if (open.count > 0) Line("${open.count}", Modifier.align(Alignment.Center).rotate(standing(m.turn)).semantics { liveRegion = LiveRegionMode.Assertive }, 140.sp, weight = FontWeight.SemiBold)
    }
}

@Composable
private fun Zooms(m: Model, stops: List<Float>, modifier: Modifier) {
    val view = LocalView.current; val at = stop(stops, m.zoom); val x by animateDpAsState(48.dp * at, soft(), label = "zoom")
    Box(modifier.height(48.dp).clip(CircleShape).background(Paint.page).padding(4.dp)) {
        Box(Modifier.offset(x + 4.dp).size(40.dp).background(Paint.lit, CircleShape))
        Row { stops.forEachIndexed { i, z -> Box(Modifier.size(48.dp, 40.dp).press("Zoom " + zoom(z), androidx.compose.ui.semantics.Role.RadioButton, chosen = i == at) { view.tick(); m.zoomTo(z) }, Alignment.Center) { Line(if (i == at) zoom(m.zoom) + "×" else zoom(z), Modifier.rotate(standing(m.turn)), 13.sp, if (i == at) Paint.litInk else Paint.ink, FontWeight.SemiBold, 1) } } }
    }
}

@Composable
private fun Tray(m: Model, open: Open, what: String, big: Boolean) {
    val view = LocalView.current
    when (what) {
        "looks" -> LooksRow(m, open)
        "shape" -> Column(horizontalAlignment = Alignment.CenterHorizontally) { Line(if (m.film) "Shape of films" else "Shape of photos", size = 15.sp, color = Paint.second); Words(if (m.film) FILM_SHAPES else PHOTO_SHAPES, m.aspect) { m.chooseShape(it) } }
        "pro" -> Manual(m)
        "long" -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Words(listOf(Choice(false, "Smooth water"), Choice(true, "Light trails")), m.trails) { m.trails = it }
            Words(SECONDS.map { Choice(it, if (it == m.seconds) "$it s" else "$it") }, m.seconds) { m.chooseSeconds(it) }
        }
        "strength" -> {
            val look = m.looks.firstOrNull { it.id == m.look } ?: return
            Column(Modifier.padding(horizontal = EDGE)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Pill("Done") { open.tray = if (big || m.mode == Mode.Long || m.mode == Mode.Pro) "looks" else "usual" }
                    Line("${look.name}, ${(m.strength * 100).toInt()}%", Modifier.weight(1f).padding(start = GAP), lines = 1)
                    val on = look.id in m.liked
                    Round(if (on) "hearted" else "heart", if (on) "Don't keep it under Liked" else "Keep it under Liked", size = 44.dp) { view.tick(); m.like(look.id) }
                    if (look.own) Round("bin", "Take this look away", size = 44.dp) { m.removeLook(look.id); open.tray = "usual" }
                }
                Ruler(STRENGTHS, m.strength.toDouble(), "How strong the look is", Modifier.fillMaxWidth()) { m.chooseStrength(it.toFloat()) }
            }
        }
    }
}

/** Every look on what the camera sees now. A tap on the one that is on opens how strong it is. */
@Composable
private fun LooksRow(m: Model, open: Open) {
    val view = LocalView.current
    // The place it was last chosen from in the catalogue, or the pack of the one that is on.
    val places = remember(m.looks, m.liked, m.recent, m.kinds) { places(m.looks, m.liked, m.recent, m.kinds) }
    val place = places.firstOrNull { it.key == m.from && it.key != "recent" && (m.look == "" || it.looks.any { l -> l.id == m.look }) } ?: places.firstOrNull { it.key == "pack " + (m.looks.firstOrNull { l -> l.id == m.look }?.pack ?: "") } ?: return
    val now = place.key; val row = remember(m.looks, place) { m.looks.take(1) + place.looks }
    val list = rememberLazyListState()
    LaunchedEffect(now, m.looks, m.look) { val i = row.indexOfFirst { it.id == m.look }; list.scrollToItem(maxOf(0, i - 1)) }
    LaunchedEffect(row) { snapshotFlow { list.layoutInfo.visibleItemsInfo.mapNotNull { row.getOrNull(it.index)?.id } }.collect { m.tilesWanted = it } }
    DisposableEffect(Unit) { onDispose { m.tilesWanted = emptyList() } }
    Column {
        Row(Modifier.fillMaxWidth().padding(start = INSET, end = EDGE, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Line((if (place.group == "" || place.group == "Kinds" || place.group == "Packs") "" else place.group + " ") + place.name, Modifier.weight(1f), 15.sp, Paint.second, FontWeight.SemiBold, 1)
            Pill("All looks") { view.tick(); m.browse(); open.place = ""; open.typed = ""; open.tray = "usual"; open.all = true }
        }
        LazyRow(Modifier.fillMaxWidth().height(96.dp), list, PaddingValues(horizontal = EDGE), horizontalArrangement = Arrangement.spacedBy(GAP)) {
            items(row, { it.id }) { l ->
                val on = l.id == m.look
                Column(Modifier.width(66.dp).press("Look ${l.name}", androidx.compose.ui.semantics.Role.RadioButton, chosen = on) { if (on && l.id != "") open.tray = "strength" else { view.tick(); m.chooseLook(l.id) } }, horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.size(66.dp).clip(RoundedCornerShape(16.dp)).background(Paint.raised).then(if (on) Modifier.border(2.5.dp, Paint.ink, RoundedCornerShape(16.dp)) else Modifier), Alignment.Center) {
                        m.tiles[l.id]?.let { b -> Image(remember(b) { b.asImageBitmap() }, null, Modifier.fillMaxSize().rotate(standing(m.turn)), contentScale = ContentScale.Crop) }
                        if (on) Box(Modifier.fillMaxSize().border(2.5.dp, Paint.ink, RoundedCornerShape(16.dp)))
                        if (on && l.id != "") Box(Modifier.size(32.dp).background(Paint.page, CircleShape), Alignment.Center) { Symbol("sliders", 18.dp) }
                    }
                    Line(l.name + if (on && l.id != "" && m.strength < 0.995f) " ${(m.strength * 100).toInt()}" else "", Modifier.padding(top = 6.dp), 12.sp, if (on) Paint.ink else Paint.second, FontWeight.SemiBold, 1)
                }
            }
            item("more") {
                Column(Modifier.width(66.dp).press("Add a look") { open.sheet = "looks" }, horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.size(66.dp).border(1.dp, Paint.outline, CircleShape), Alignment.Center) { Symbol("plus") }
                    Line("Add", Modifier.padding(top = 6.dp), 12.sp, Paint.second, FontWeight.SemiBold, 1)
                }
            }
        }
    }
}

private class Hand(val name: String, val key: String, val auto: Double, val steps: List<Step>, val say: (Double) -> String)
private val HANDS = listOf(
    Hand("Shutter", "shutter", 0.0, SHUTTERS, ::shutter), Hand("ISO", "iso", 0.0, ISOS) { it.toInt().toString() }, Hand("Light", "ev", 0.0, EVS, ::ev),
    Hand("Colour", "kelvin", 0.0, KELVINS, ::kelvin), Hand("Focus", "distance", -1.0, DISTANCES) { nearest(DISTANCES, it).name },
)

/** Everything by hand: what nobody has set follows the camera, in grey. */
@Composable
private fun Manual(m: Model) {
    val view = LocalView.current
    fun set(h: Hand) = when (h.key) { "shutter" -> m.shutter; "iso" -> m.iso; "ev" -> m.ev; "kelvin" -> m.kelvin; else -> m.distance }
    fun mine(h: Hand) = abs(set(h) - h.auto) > 0.001
    fun value(h: Hand) = if (mine(h) || h.key == "ev") set(h) else when (h.key) { "shutter" -> m.now.us; "iso" -> m.now.iso; "kelvin" -> m.now.kelvin; else -> m.now.distance }
    fun able(h: Hand) = when (h.key) { "distance" -> m.lens?.focuses == true && m.lens?.manual == true; "kelvin" -> m.lens?.whites != null && m.lens?.colours == true; "ev" -> true; else -> m.lens?.manual == true }
    var at by remember { mutableIntStateOf(if (able(HANDS[0])) 0 else 2) }; val one = HANDS[at]
    val lens = m.lens; LaunchedEffect(lens) { if (!able(HANDS[at])) at = 2 }
    Column {
        BoxWithConstraints(Modifier.padding(horizontal = EDGE).fillMaxWidth().height(56.dp)) {
            val cell = maxWidth / HANDS.size; val x by animateDpAsState(cell * at, soft(), label = "hand")
            Box(Modifier.offset(x).size(cell, 56.dp).background(Paint.lit, RoundedCornerShape(16.dp)))
            Row { HANDS.forEachIndexed { i, h ->
                val on = i == at; val can = able(h)
                Column(Modifier.size(cell, 56.dp).alpha(if (can) 1f else 0.4f).press(h.name, androidx.compose.ui.semantics.Role.RadioButton, can, on) { view.tick(); at = i }, Arrangement.Center, Alignment.CenterHorizontally) {
                    Line(h.name, size = 12.sp, weight = FontWeight.SemiBold, color = if (on) Paint.litInk else Paint.second, lines = 1)
                    Line(if (can) h.say(value(h)).ifEmpty { "…" } else if (h.key == "distance") "Fixed" else "Auto", size = 15.sp, weight = FontWeight.SemiBold, color = if (on) Paint.litInk else if (mine(h)) Paint.ink else Paint.second, lines = 1)
                }
            } }
        }
        Row(Modifier.padding(top = 6.dp, end = EDGE), verticalAlignment = Alignment.CenterVertically) {
            Ruler(one.steps, value(one), one.name, Modifier.weight(1f), mine(one)) { m.hand(one.key, it) }
            Pill(if (one.key == "ev") "Zero" else "Auto", Modifier.padding(start = GAP), one.name + " by itself", on = mine(one)) { m.hand(one.key, one.auto) }
        }
    }
}

@Composable
private fun Foot(m: Model, open: Open, modifier: Modifier, press: () -> Unit) = Box(modifier) {
    val view = LocalView.current
    val film = m.film; val going = m.filming || open.count > 0
    Box(Modifier.align(Alignment.Center).size(80.dp).alpha(if (m.now.ready || m.filming) 1f else 0.4f).press(if (film) (if (going) "Stop filming" else "Start filming") else if (going) "Stop the timer" else "Take a photo", give = 0.94f, act = press), Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val t = 3.dp.toPx(); drawCircle(if (m.progress >= 0) Paint.raised else Paint.ink, (size.width - t) / 2, style = Stroke(t))
            if (m.progress >= 0) drawArc(Paint.ink, -90f, 360 * maxOf(0.001f, m.progress), false, Offset(t / 2, t / 2), Size(size.width - t, size.height - t), style = Stroke(t, cap = StrokeCap.Round))
        }
        val square = film && m.filming; val s by animateDpAsState(if (square) 30.dp else 64.dp, soft(), label = "s"); val r by animateDpAsState(if (square) 9.dp else 32.dp, soft(), label = "r")
        Box(Modifier.size(s).background(if (film) Paint.block else Paint.ink, RoundedCornerShape(r)), Alignment.Center) { if (!film && open.count > 0) Line("Stop", size = 15.sp, weight = FontWeight.SemiBold, color = Paint.litInk) }
    }
    if (!m.filming) {
        val last = m.taken.firstOrNull()
        if (last != null || m.developing > 0) Box(Modifier.align(Alignment.CenterStart).padding(start = 26.dp).size(60.dp).press("The last picture" + if (m.developing > 0) ", one is being made" else "") { if (last != null) { open.count = 0; open.viewer = true } }, Alignment.Center) {
            Box(Modifier.fillMaxSize().clip(CircleShape).background(Paint.raised)) { if (last != null) Thumb(last, Modifier.fillMaxSize().rotate(standing(m.turn))) }
            if (m.developing > 0) { val turn = androidx.compose.animation.core.rememberInfiniteTransition("making").animateFloatOf(); Canvas(Modifier.requiredSize(68.dp).rotate(turn)) { drawArc(Paint.ink, 0f, 250f, false, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round)) } }
        }
        if (m.lenses.front != null) Round("flip", if (m.front) "Use the back camera" else "Use the front camera", Modifier.align(Alignment.CenterEnd).padding(end = 26.dp), 60.dp, Paint.raised, turn = m.turn) { view.tick(); m.flip() }
    }
}
@Composable
private fun androidx.compose.animation.core.InfiniteTransition.animateFloatOf(): Float { val a by animateFloat(0f, 360f, androidx.compose.animation.core.infiniteRepeatable(tween(1100, easing = androidx.compose.animation.core.LinearEasing)), "turn"); return a }

@Composable
private fun BoxScope.Notice(m: Model) {
    var on by remember { mutableStateOf(false) }
    LaunchedEffect(m.noticeAt) { if (m.notice != "") { on = true; delay(2200L + m.notice.length * 45); on = false } }
    AnimatedVisibility(on, Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = EDGE, vertical = 6.dp).widthIn(max = 456.dp).fillMaxWidth(), fadeIn(tween(160)), fadeOut(tween(200))) {
        Box(Modifier.clip(RoundedCornerShape(24.dp)).background(Paint.raised).press(m.notice, give = 1f) { on = false }.padding(PAD).semantics { liveRegion = LiveRegionMode.Polite }) { Line(m.notice) }
    }
}
