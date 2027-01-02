package org.rimeos.camera

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** What is set now and then, on a card from the bottom that follows the finger. */
@Composable
fun BoxScope.Sheet(m: Model, open: Open) {
    val there = open.sheet != ""
    var shown by remember { mutableStateOf("all") }; if (there) shown = open.sheet
    var pull by remember { mutableFloatStateOf(0f) }; var dragging by remember { mutableStateOf(false) }
    val at by animateFloatAsState(if (there) 1f else 0f, soft(360), label = "sheet")
    val back by animateFloatAsState(if (dragging) pull else 0f, if (dragging) androidx.compose.animation.core.snap() else soft(), label = "pull")
    if (at < 0.002f) return
    val shut = { open.sheet = ""; pull = 0f }
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.6f * at)).pointerInput(Unit) { detectTapGestures { shut() } })
    BoxWithConstraints(Modifier.align(Alignment.BottomCenter).fillMaxSize(), Alignment.BottomCenter) {
        val most = maxHeight * 0.82f
        Column(Modifier.graphicsLayer { translationY = (1 - at) * size.height + back }.widthIn(max = 480.dp).fillMaxWidth().heightIn(max = most).clip(RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp)).background(Paint.page).pointerInput(Unit) { detectTapGestures { } }) {
            Row(
                Modifier.fillMaxWidth().height(64.dp).draggable(rememberDraggableState { pull = maxOf(0f, pull + it) }, Orientation.Vertical, onDragStarted = { dragging = true }, onDragStopped = { v -> dragging = false; if (v > 900 || pull > 300) shut() else pull = 0f }).padding(start = INSET, end = EDGE),
                verticalAlignment = Alignment.CenterVertically,
            ) { Line(when (shown) { "mic" -> "Microphone"; "looks" -> "Looks"; else -> "Camera" }, Modifier.weight(1f), 24.sp, weight = FontWeight.SemiBold); Pill("Done") { shut() } }
            key(shown) { Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = EDGE).windowInsetsPadding(WindowInsets.navigationBars).padding(bottom = PAD)) { when (shown) { "mic" -> Microphones(m); "looks" -> OwnLooks(m); else -> Everything(m, open) } } }
        }
    }
}

@Composable
private fun Everything(m: Model, open: Open) {
    val films = @Composable {
        Section("Video")
        Group {
            SwitchRow("Take the noise out", m.calm, if (m.calm && m.film && m.now.ready) "While filming, and in the live picture" else "While filming, following what moves") { m.chooseCalm(it) }
            SwitchRow("Steady", m.steady, "Takes the shake out, and a little off the edges") { m.chooseSteady(it) }
            if (m.fine) Pick("Size", listOf(Choice(1080, "1080p"), Choice(2160, "4K")), m.lines) { m.chooseLines(it) }
            val rates = listOf(Choice(30, "30")) + (if (m.lines <= 1080 || m.fineFast) listOf(Choice(60, "60", if (m.lines > 1080) "In 8 bit at this size, so that none are lost" else "")) else emptyList()) + if (m.quick && m.lines <= 1080) listOf(Choice(120, "Slow", "${m.lens?.quick?.upper ?: 120} pictures a second, played at 30, without sound")) else emptyList()
            Pick("Pictures a second", rates, m.rate) { m.chooseRate(it) }
            Pick("Time lapse", LAPSES.map { Choice(it, if (it == 1) "Off" else "$it×") }, m.lapse) { m.lapse = it; m.chooseRate(m.rate) }
            Row2("Microphone", end = if (m.mic == "off") "Off" else if (m.mic == "") "Usual" else m.mics.firstOrNull { it.key == m.mic }?.title ?: "Not connected") { open.sheet = "mic" }
        }
    }
    if (m.film) films()
    Section("Photos")
    Group { Pick("Keep a RAW too", RAWS, m.raw) { m.chooseRaw(it) } }
    if (m.now.ready && !m.film && !m.now.raw) Line("This camera gives no RAW to other apps, so its photos are the phone's own, with your look on them.", Modifier.padding(horizontal = 6.dp, vertical = GAP), 15.sp, Paint.second)
    Section("Looks")
    Group { Row2("Add or remove looks", end = m.looks.count { it.own }.takeIf { it > 0 }?.toString().orEmpty()) { open.sheet = "looks" } }
    Section("On the picture")
    Group {
        SwitchRow("Lines in thirds", m.grid) { m.chooseGrid(it) }
        SwitchRow("How bright it is", m.counts, "A chart from dark to light") { m.chooseCounts(it) }
        SwitchRow("Stripes where it is too bright", m.zebra) { m.chooseZebra(it) }
        SwitchRow("Colour what is in focus", m.peaking) { m.choosePeaking(it) }
    }
    if (!m.film) films()
    Section("If something is wrong")
    var copied by remember { mutableStateOf(false) }
    val context = androidx.compose.ui.platform.LocalContext.current
    Group { Row2(if (copied) "Copied" else "Copy the details", "This phone's lenses and graphics, and what went wrong. No photos and nothing about you.", glyph = if (copied) "check" else "share") { Trouble.copy(context, m.report()); copied = true } }
}

@Composable
private fun Microphones(m: Model) {
    Group {
        Row2("The usual one", glyph = if (m.mic == "") "check" else "") { m.chooseMic("") }
        for (i in m.mics) Row2(i.title, i.hears(), glyph = if (m.mic == i.key) "check" else "") { m.chooseMic(i.key) }
        Row2("None", "Films without sound", glyph = if (m.mic == "off") "check" else "") { m.chooseMic("off") }
    }
    Line("A pair of earbuds that sends left and right by themselves records what you hear, where you hear it: listen with headphones.", Modifier.padding(horizontal = 6.dp, vertical = GAP), 15.sp, Paint.second)
    Section("Sound comes late")
    val late = m.mics.firstOrNull { it.key == m.mic }?.let { m.lates[it.key] }
    Group { SwitchRow("Match it by itself", m.matching, if (late == null) "Found out while you film, with the phone's own microphone" else if (late == 0) "On time in the last film" else "${kotlin.math.abs(late)} ms ${if (late > 0) "late" else "early"} in the last film, and put right") { m.chooseMatching(it) } }
}

@Composable
private fun OwnLooks(m: Model) {
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u: Uri? -> if (u != null) m.addLooks(u) }
    Line("They go on photos and films as they are taken. Choose a .cube file, or a whole .zip of them. Looks you make in Darkroom show up by themselves.", Modifier.padding(horizontal = 6.dp).padding(bottom = EDGE), color = Paint.second)
    Group { Row2(if (m.adding) "Reading it…" else "Choose a file", glyph = "plus") { if (!m.adding) pick.launch(arrayOf("*/*")) } }
    var leaving by remember { mutableStateOf("") }
    val own = m.looks.filter { it.own }; val packs = own.map { it.pack }.distinct().filter { it != "" }; val single = own.filter { it.pack == "" }
    if (packs.isNotEmpty()) { Section("Packs"); Group { for (p in packs) Row2(p, if (leaving == p) "Tap again to take it away" else "${own.count { it.pack == p }} looks", glyph = "bin") { if (leaving == p) { m.removePack(p); leaving = "" } else leaving = p } } }
    if (single.isNotEmpty()) { Section("Single ones"); Group { for (l in single) Row2(l.name, glyph = "bin") { m.removeLook(l.id) } } }
}
