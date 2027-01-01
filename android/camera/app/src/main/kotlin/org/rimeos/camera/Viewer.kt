package org.rimeos.camera

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.util.Size
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.abs
import kotlin.math.max

@Composable
fun Thumb(t: Taken, modifier: Modifier) {
    val c = LocalContext.current
    val b by produceState<Bitmap?>(null, t.uri) { value = withContext(Dispatchers.IO) { runCatching { c.contentResolver.loadThumbnail(t.uri, Size(320, 320), null) }.getOrNull() } ?: value }
    b?.let { Image(remember(it) { it.asImageBitmap() }, null, modifier, contentScale = ContentScale.Crop) }
}

private fun read(c: Context, t: Taken, most: Int): Bitmap? = runCatching {
    if (t.film) c.contentResolver.loadThumbnail(t.uri, Size(most, most), null)
    else ImageDecoder.decodeBitmap(ImageDecoder.createSource(c.contentResolver, t.uri)) { d, i, _ -> val k = max(i.size.width, i.size.height) / most.toFloat(); if (k > 1) d.setTargetSize((i.size.width / k).toInt(), (i.size.height / k).toInt()) }
}.getOrNull()

/** Darkroom where it is installed, or whatever else edits pictures. What comes back is a new picture beside this one. */
private fun edit(c: Context, t: Taken) {
    val kind = if (t.film) "video/mp4" else "image/jpeg"
    fun i() = Intent(Intent.ACTION_EDIT).setDataAndType(t.uri, kind).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION).apply { clipData = ClipData.newRawUri(null, t.uri) }
    runCatching { c.startActivity(i().setPackage("org.rimeos.darkroom")) }.recoverCatching { c.startActivity(Intent.createChooser(i(), null)) }
}
private fun share(c: Context, t: Taken) {
    val i = Intent(Intent.ACTION_SEND).setType(if (t.film) "video/mp4" else "image/jpeg").putExtra(Intent.EXTRA_STREAM, t.uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION).apply { clipData = ClipData.newRawUri(null, t.uri) }
    c.startActivity(Intent.createChooser(i, null))
}

/** What was taken, the newest first. Pulling a picture down goes back to the camera, two fingers or a double tap look closer. */
@Composable
fun BoxScope.Viewer(m: Model, open: Open) {
    val c = LocalContext.current; val go = rememberCoroutineScope()
    val slide = remember { Animatable(0f) }
    LaunchedEffect(open.viewer) { slide.animateTo(if (open.viewer) 1f else 0f, soft(360)) }
    LaunchedEffect(m.taken.isEmpty()) { if (m.taken.isEmpty()) open.viewer = false }
    if (slide.value < 0.002f && !open.viewer) return
    val all = m.taken
    BoxWithConstraints(Modifier.fillMaxSize().background(Paint.page.copy(alpha = (slide.value * 1.5f).coerceAtMost(1f))).pointerInput(Unit) { detectTapGestures { } }) {
        val high = constraints.maxHeight.toFloat()
        Box(Modifier.fillMaxSize().graphicsLayer { translationY = (1 - slide.value) * high }.windowInsetsPadding(WindowInsets.safeDrawing)) {
            val pages = rememberPagerState { all.size }
            var near by remember { mutableStateOf(false) }; var playing by remember { mutableStateOf<Taken?>(null) }
            LaunchedEffect(pages.currentPage) { near = false; playing = null }
            LaunchedEffect(open.viewer) { if (open.viewer) pages.scrollToPage(0) else playing = null }
            HorizontalPager(pages, Modifier.fillMaxSize().padding(top = 64.dp, bottom = 84.dp), pageSpacing = EDGE, userScrollEnabled = !near, key = { all.getOrNull(it)?.uri ?: it }) { i ->
                val t = all.getOrNull(i) ?: return@HorizontalPager
                if (playing == t) Film(t) { playing = null } else One(t, i == pages.currentPage, { near = it }, { d -> go.launch { slide.snapTo((1 - d / high).coerceIn(0f, 1f)) } }, { v -> if (v > 900 || slide.value < 0.75f && v > -300) open.viewer = false else go.launch { slide.animateTo(1f, soft()) } }) { playing = t }
            }
            val at = all.getOrNull(pages.currentPage)
            Round("back", "Back to the camera", Modifier.padding(start = EDGE, top = 6.dp), fill = Paint.card) { open.viewer = false }
            if (at != null) {
                Line(whenTaken(at.at), Modifier.align(Alignment.TopCenter).padding(top = 20.dp), lines = 1)
                Row(Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(EDGE), verticalAlignment = Alignment.CenterVertically) {
                    Pill("Edit") { edit(c, at) }
                    Spacer(Modifier.weight(1f))
                    Round("share", "Share", fill = Paint.card) { share(c, at) }
                    Spacer(Modifier.width(GAP))
                    var sure by remember(at) { mutableStateOf(false) }
                    if (sure) Pill("Delete", name = "Delete it for good", lit = true) { m.drop(at) } else Round("bin", "Delete", fill = Paint.card) { sure = true }
                }
            }
        }
    }
}

@Composable
private fun One(t: Taken, here: Boolean, near: (Boolean) -> Unit, pulled: (Float) -> Unit, let: (Float) -> Unit, play: () -> Unit) {
    val c = LocalContext.current
    var z by remember { mutableFloatStateOf(1f) }; var off by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(here) { if (!here) { z = 1f; off = Offset.Zero } }
    val close = z > 1.01f
    LaunchedEffect(close) { if (here) near(close) }
    // As sharp as the screen, and all of it once somebody looks closer.
    val b by produceState<Bitmap?>(null, t.uri, close) { value = withContext(Dispatchers.IO) { read(c, t, if (close) 4096 else 1600) } ?: value }
    BoxWithConstraints(Modifier.fillMaxSize().pointerInput(t.uri) {
        detectTapGestures(onDoubleTap = { p -> if (!t.film) { if (z > 1.01f) { z = 1f; off = Offset.Zero } else { z = 3f; off = Offset(size.width / 2f - p.x, size.height / 2f - p.y) * 2f } } })
    }.pointerInput(t.uri) {
        awaitEachGesture {
            awaitFirstDown(false); var way = ""; var sum = Offset.Zero; val speed = androidx.compose.ui.input.pointer.util.VelocityTracker()
            while (true) {
                val e = awaitPointerEvent(); val n = e.changes.count { it.pressed }
                if (n >= 2 && !t.film) {
                    way = "zoom"; val k = e.calculateZoom(); val at = e.calculateCentroid() - Offset(size.width / 2f, size.height / 2f); val was = z
                    z = (z * k).coerceIn(1f, 10f); off = (off - at) * (z / was) + at + e.calculatePan(); e.changes.forEach { it.consume() }
                } else if (n == 1) {
                    val p = e.changes.first { it.pressed }; val d = p.positionChange(); sum += d; speed.addPosition(p.uptimeMillis, p.position)
                    if (way == "" && sum.getDistance() > viewConfiguration.touchSlop) way = if (z > 1.01f) "move" else if (sum.y > abs(sum.x)) "down" else "-"
                    if (way == "move" || way == "zoom") { off += d; p.consume() }
                    if (way == "down") { pulled(max(0f, sum.y)); p.consume() }
                }
                if (z > 1.01f) { val mx = size.width * (z - 1) / 2; val my = size.height * (z - 1) / 2; off = Offset(off.x.coerceIn(-mx, mx), off.y.coerceIn(-my, my)) } else off = Offset.Zero
                if (n == 0) break
            }
            if (way == "down") let(speed.calculateVelocity().y)
            if (z < 1.05f) { z = 1f; off = Offset.Zero }
        }
    }.graphicsLayer { clip = close }, Alignment.Center) {
        b?.let { p ->
            val shape = p.width.toFloat() / p.height; val w = minOf(maxWidth - EDGE * 2, maxHeight * shape)
            Image(remember(p) { p.asImageBitmap() }, whenTaken(t.at), Modifier.size(w, w / shape).graphicsLayer { scaleX = z; scaleY = z; translationX = off.x; translationY = off.y; clip = !close; this.shape = RoundedCornerShape(34.dp) }, contentScale = ContentScale.Fit)
        }
        if (t.film) Round("play", "Play the film", size = 72.dp, fill = Paint.raised, symbol = 30.dp, act = play)
    }
}

@Composable
private fun Film(t: Taken, over: () -> Unit) = Box(Modifier.fillMaxSize(), Alignment.Center) {
    AndroidView({ c -> android.widget.VideoView(c).apply {
        setVideoURI(t.uri); setOnPreparedListener { start() }; setOnCompletionListener { over() }; setOnErrorListener { _, _, _ -> over(); true }
        setOnClickListener { if (isPlaying) pause() else start() }
    } }, Modifier.wrapContentSize(), onRelease = { it.stopPlayback() })
}
