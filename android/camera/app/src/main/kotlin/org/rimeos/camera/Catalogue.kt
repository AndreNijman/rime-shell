package org.rimeos.camera

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp

/** The live picture, small, and every look there is under it: by what they are like, by their packs, or by name. */
@Composable
fun Browser(m: Model, open: Open, across: Dp, down: Dp) {
    val view = LocalView.current; val focus = LocalFocusManager.current
    val tall = ratio(m.aspect)
    val high = min(down * 0.3f, (across - EDGE * 2) * tall); val wide = high / tall
    val x = (across - wide) / 2
    Glass(m, x, 6.dp, wide, high)
    val places = remember(m.looks, m.liked, m.recent, m.kinds) { places(m.looks, m.liked, m.recent, m.kinds) }
    val place = places.firstOrNull { it.key == open.place }
    val seen = remember(m.looks, open.typed) { if (open.typed.isBlank()) emptyList() else found(m.looks, open.typed) }
    // With the keyboard up there is room for either the live picture or what is found.
    val typing = WindowInsets.ime.getBottom(LocalDensity.current) > 0
    val leave = { focus.clearFocus(); open.all = false }
    Column(Modifier.fillMaxSize().padding(top = if (typing) 0.dp else high + 6.dp + GAP).background(Paint.page).imePadding()) {
        Row(Modifier.fillMaxWidth().height(56.dp).padding(horizontal = EDGE), Arrangement.spacedBy(GAP), Alignment.CenterVertically) {
            if (place != null && open.typed.isBlank()) {
                Round("back", "Back to all looks", size = 44.dp) { open.place = "" }
                Line(whole(place), Modifier.weight(1f), 20.sp, weight = FontWeight.SemiBold, lines = 1)
                Line("${place.looks.size}", size = 15.sp, color = Paint.second, figures = true)
            } else Row(Modifier.weight(1f).height(44.dp).clip(CircleShape).background(Paint.raised).padding(horizontal = 14.dp), Arrangement.spacedBy(GAP), Alignment.CenterVertically) {
                Symbol("find", 20.dp, Paint.second)
                Box(Modifier.weight(1f)) {
                    if (open.typed == "") Line("Search ${m.looks.size - 1} looks", color = Paint.second, lines = 1)
                    BasicTextField(
                        open.typed, { open.typed = it.take(60) }, Modifier.fillMaxWidth().semantics { contentDescription = "Search looks" }, singleLine = true, cursorBrush = SolidColor(Paint.block),
                        textStyle = TextStyle(Paint.ink, 17.sp, FontWeight.Medium, fontFamily = Paint.font), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
                    )
                }
                if (open.typed != "") Line("Clear", Modifier.press("Clear the search") { open.typed = ""; focus.clearFocus() }.padding(vertical = GAP), 15.sp, weight = FontWeight.SemiBold)
            }
            Pill("Done", lit = true) { leave() }
        }
        // What is on, and what can be done with it.
        if (!typing) m.looks.firstOrNull { it.id == m.look && it.id != "" }?.let { l ->
            Row(Modifier.fillMaxWidth().height(52.dp).padding(start = INSET, end = EDGE), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                Line(l.name, Modifier.weight(1f), weight = FontWeight.SemiBold, lines = 1)
                Pill("${(m.strength * 100).toInt()}%", name = "How strong it is") { open.tray = "strength"; leave() }
                val on = l.id in m.liked
                Round(if (on) "hearted" else "heart", if (on) "Don't keep it under Liked" else "Keep it under Liked", size = 44.dp) { view.tick(); m.like(l.id) }
                Pill("Off", name = "No look") { view.tick(); m.chooseLook("") }
            }
        }
        val choose = { l: Look, from: String -> focus.clearFocus(); view.tick(); m.chooseLook(l.id); m.chooseFrom(from) }
        key(open.place, open.typed.isBlank()) {
            LazyVerticalGrid(GridCells.Fixed(3), Modifier.fillMaxSize(), rememberLazyGridState(), PaddingValues(start = EDGE, end = EDGE, top = 6.dp, bottom = PAD), horizontalArrangement = Arrangement.spacedBy(GAP), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (open.typed.isNotBlank()) {
                    if (seen.isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) { Line("No look is called that. Try part of its name, or of its pack's.", Modifier.padding(INSET), color = Paint.second) }
                    items(seen, { it.id }) { l -> Tile(m, l.id, "Look ${l.name}", l.name, l.pack.ifEmpty { "Rime" }, l.id == m.look) { choose(l, "pack ${l.pack}") } }
                } else if (place != null) items(place.looks, { it.id }) { l -> Tile(m, l.id, "Look ${l.name}", l.name, "", l.id == m.look) { choose(l, place.key) } }
                else for ((group, of) in places.groupBy { it.group }) {
                    if (group != "") item("group $group", { GridItemSpan(maxLineSpan) }) { Line(group, Modifier.padding(start = 6.dp, top = GAP), 20.sp, weight = FontWeight.SemiBold) }
                    items(of, { it.key }) { p -> Tile(m, p.looks[0].id, "${whole(p)}, ${p.looks.size} looks", p.name, "${p.looks.size}", false) { view.tick(); open.place = p.key } }
                }
            }
        }
    }
}

fun whole(p: Place) = if (p.group == "" || p.group == "Kinds" || p.group == "Packs") p.name else "${p.group} ${p.name}"

@Composable
private fun Tile(m: Model, look: String, says: String, name: String, under: String, on: Boolean, act: () -> Unit) = Column(Modifier.press(says, Role.Button, chosen = on, act = act)) {
    val shape = RoundedCornerShape(20.dp)
    val picture by produceState(m.sampled(look), look) { value = m.sample(look) }
    Box(Modifier.fillMaxWidth().aspectRatio(1f).clip(shape).background(Paint.raised).then(if (on) Modifier.border(3.dp, Paint.ink, shape) else Modifier)) {
        picture?.let { b -> Image(remember(b) { b.asImageBitmap() }, null, Modifier.fillMaxSize().rotate(standing(m.turn)), contentScale = ContentScale.Crop) }
        if (on) Box(Modifier.fillMaxSize().border(3.dp, Paint.ink, shape))
    }
    Line(name, Modifier.padding(start = 4.dp, top = 6.dp), 15.sp, weight = FontWeight.SemiBold, lines = 1)
    if (under != "") Line(under, Modifier.padding(start = 4.dp), 13.sp, Paint.second, lines = 1, figures = true)
}
