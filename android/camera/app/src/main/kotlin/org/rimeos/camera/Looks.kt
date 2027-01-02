package org.rimeos.camera

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.security.MessageDigest
import java.util.zip.ZipInputStream

/** `id` is what the shared code takes: a built-in look's name, or the path of a .cube file. */
data class Look(val id: String, val name: String, val pack: String, val own: Boolean)
data class Added(val added: Int, val same: Int, val bad: Int, val presets: Int, val packs: List<String>, val first: String) {
    fun words(): String {
        if (added == 0) return if (same > 1) "You have all of these already." else "You have this one already."
        val a = if (added == 1) "Added." else "$added looks added" + (if (packs.size == 1) ", under ${packs[0]}" else if (packs.size > 1) ", in ${packs.size} packs" else "") + "."
        return listOfNotNull(a, if (bad > 0) "$bad couldn't be read." else null, if (presets > 0) "$presets Lightroom preset" + (if (presets == 1) " was" else "s were") + " left out: Darkroom takes those." else null).joinToString(" ")
    }
}

const val LIKED = "\u2665"
const val DARKROOM = "Darkroom"

class Looks(private val c: Context) {
    private val folder = File(c.filesDir, "looks").apply { mkdirs() }
    private val dark = File(c.filesDir, "darkroom").apply { mkdirs() }
    private val own = Native.looks().toList().chunked(2).map { (id, name) -> Look(id, name, "", false) }

    fun all(): List<Look> {
        fun cubes(d: File, pack: String, mine: Boolean) = d.listFiles { f -> f.extension == "cube" }.orEmpty().sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name }).map { Look(it.path, it.nameWithoutExtension, pack, mine) }
        val packs = folder.listFiles { f -> f.isDirectory }.orEmpty().sortedBy { it.name.lowercase() }.flatMap { cubes(it, it.name, true) }
        return listOf(Look("", "Natural", "", false)) + own + cubes(folder, "", true) + packs + cubes(dark, DARKROOM, false)
    }

    fun remove(id: String) { val f = File(id); if (f.startsWith(folder)) { f.delete(); f.parentFile?.takeIf { it != folder && it.list().isNullOrEmpty() }?.delete() } }
    fun removePack(pack: String) { val f = File(folder, pack); if (pack != "" && f.parentFile == folder) f.deleteRecursively() }

    // ── From a file ─────────────────────────────────────────────────────────
    // On the disk meanwhile: hundreds of them are more than an app may have in its head.
    private class Found(val place: String, val name: String, val file: File, val mark: String)
    private val desk = File(c.cacheDir, "looks")
    private inner class Bag { val looks = mutableListOf<Found>(); var bad = 0; var presets = 0; var why = ""; var size = 0L }

    private fun take(b: Bag, path: String, read: () -> ByteArray?) {
        val file = path.substringAfterLast('/')
        if (path.startsWith("__MACOSX") || file.startsWith(".")) return
        when (file.substringAfterLast('.', "").lowercase()) {
            "xmp", "lrtemplate" -> b.presets++
            "cube" -> {
                if (b.looks.size >= 3000) throw java.io.IOException("there are too many looks in it")
                val text = read(); if (text == null) { b.bad++; return }
                val log = forLog(path + " " + String(text, 0, minOf(400, text.size), Charsets.UTF_8).substringBefore("LUT_3D_SIZE"))
                try { val cube = Native.tidy(text, log); b.looks += Found(path.substringBeforeLast('/', ""), titled(cleaned(file.substringBeforeLast('.')), log), put(cube, b.looks.size), mark(cube)) } catch (e: Exception) { b.bad++; if (b.why == "") b.why = e.message.orEmpty() }
            }
        }
    }
    private fun put(cube: ByteArray, n: Int): File { desk.mkdirs(); return File(desk, "$n.cube").also { it.writeBytes(cube) } }
    private fun mark(cube: ByteArray) = MessageDigest.getInstance("SHA-256").digest(cube).joinToString("") { "%02x".format(it) }
    private fun unzip(b: Bag, from: InputStream, under: String, deep: Int) {
        val z = ZipInputStream(from); var any = false
        while (true) {
            val e = z.nextEntry ?: break
            any = true
            if (e.isDirectory) continue
            val path = under + e.name.replace('\\', '/').split('/').filter { it != "" && it != "." && it != ".." }.joinToString("/")
            if (path.endsWith(".zip", true) && deep < 2) limited(z, 256 shl 20)?.let { inner -> runCatching { unzip(b, inner.inputStream(), path.dropLast(4) + "/", deep + 1) }.onFailure { b.bad++ } } ?: b.bad++
            else take(b, path) { limited(z, LARGEST) }
        }
        if (!any) throw java.io.IOException("the zip can't be opened")
    }
    private fun limited(s: InputStream, most: Int): ByteArray? {
        val o = ByteArrayOutputStream(); val p = ByteArray(1 shl 16)
        while (true) { val n = s.read(p); if (n < 0) return o.toByteArray(); if (o.size() + n > most) return null; o.write(p, 0, n) }
    }

    /** A .cube file or a whole .zip of them. Throws with words for a person. */
    fun add(from: Uri): Added {
        val name = c.contentResolver.query(from, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null } ?: from.lastPathSegment.orEmpty().substringAfterLast('/')
        val s = c.contentResolver.openInputStream(from) ?: throw java.io.IOException("the file isn't there")
        return s.use { add(name, it.buffered()) }
    }
    fun add(name: String, s: InputStream): Added { desk.deleteRecursively(); try { return sorted(name, s) } finally { desk.deleteRecursively() } }
    private fun sorted(name: String, s: InputStream): Added {
        val b = Bag()
        s.mark(4); val zip = s.read() == 'P'.code && s.read() == 'K'.code; s.reset()
        if (zip) unzip(b, s, "", 0) else take(b, if (name.endsWith(".cube", true)) name else "$name.cube") { limited(s, LARGEST) }
        if (b.looks.isEmpty()) throw java.io.IOException(if (b.presets > 0) "these are Lightroom presets: open them in Darkroom, and they show up here" else b.why.ifEmpty { "there is no look in it" })
        b.looks.sortBy { it.name.lowercase() }
        val places = b.looks.map { it.place }.distinct(); val whole = cleaned(name.substringBeforeLast('.'))
        var added = 0; var same = 0; var first = ""; val packs = mutableListOf<String>(); val known = mutableSetOf<String>()
        for (place in places) {
            val of = b.looks.filter { it.place == place }; val names = shortened(of.map { it.name })
            val last = cleaned(place.substringAfterLast('/'))
            val pack = if (!zip) "" else if (places.size == 1 || last == "") whole else last
            val to = if (pack == "") folder else File(folder, pack).apply { mkdirs() }
            for ((i, f) in of.withIndex()) {
                if (!known.add(f.mark)) { same++; continue }
                val word = names[i].ifEmpty { "Look" }
                // The same look again takes its own place. Another one of that name gets a number.
                var file = File(to, "$word.cube"); var n = 2; var there = false
                while (file.exists()) { if (file.length() == f.file.length() && mark(file.readBytes()) == f.mark) { there = true; break }; if (!zip) break; file = File(to, "$word ${n++}.cube") }
                if (first == "") first = file.path
                if (there) { same++; continue }
                if (!f.file.renameTo(file)) { f.file.copyTo(file, true); f.file.delete() }
                added++
            }
            if (pack != "") packs += pack
        }
        return Added(added, same, b.bad, b.presets, packs, first)
    }

    // ── What they are like ──────────────────────────────────────────────────
    private val known = File(c.filesDir, "kinds")
    /** Each look's kinds, worked out once: some milliseconds each. `some` is told now and then how far it is. */
    fun kinds(looks: List<Look>, some: (Map<String, Int>) -> Unit) {
        val before = runCatching { known.readLines().map { it.split('\t') }.filter { it.size == 3 }.associate { (id, stamp, k) -> id to (stamp to k.toInt()) } }.getOrDefault(emptyMap())
        fun stamp(id: String) = if (id.startsWith("/")) File(id).let { "$RULE ${it.length()} ${it.lastModified()}" } else "$RULE"
        val out = LinkedHashMap<String, Pair<String, Int>>(); var fresh = 0
        for (l in looks) if (l.id != "") {
            val s = stamp(l.id); val old = before[l.id]
            if (old != null && old.first == s) { out[l.id] = old; continue }
            out[l.id] = s to runCatching { Native.kinds(l.id) }.getOrDefault(0)
            if (++fresh % 100 == 0) some(out.mapValues { it.value.second })
        }
        if (fresh > 0 || out.size != before.size) runCatching { known.writeText(out.entries.joinToString("\n") { "${it.key}\t${it.value.first}\t${it.value.second}" }) }
        some(out.mapValues { it.value.second })
    }

    /** Looks made in Darkroom, where it is installed: fetched when they changed. True if anything did. */
    fun fetch(): Boolean {
        val base = Uri.parse("content://org.rimeos.darkroom.looks/looks")
        val there = mutableMapOf<String, String>()
        try {
            c.contentResolver.query(base, null, null, null, null)?.use { q ->
                val id = q.getColumnIndex("id"); val name = q.getColumnIndex("name"); val pack = q.getColumnIndex("pack"); val ships = q.getColumnIndex("own")
                val mine = folder.list().orEmpty().map { it.lowercase() }.toSet()
                if (id < 0 || name < 0) return false
                while (q.moveToNext()) { val p = if (pack >= 0) q.getString(pack).orEmpty() else ""
                    // Packs that were added there and are here as well are not shown twice.
                    val added = if (ships >= 0) q.getInt(ships) == 0 else p != "" && p != "Rime"
                    if (added && cleaned(p).lowercase() in mine) continue
                    there[q.getString(id)] = cleaned(if (p == "") q.getString(name) else "$p ${q.getString(name)}") }
            } ?: return false
        } catch (e: Exception) { return false }
        var changed = false
        val keep = there.values.map { "$it.cube" }.toSet()
        dark.listFiles().orEmpty().filter { it.name !in keep }.forEach { it.delete(); changed = true }
        for ((id, name) in there) {
            val f = File(dark, "$name.cube")
            runCatching {
                val text = c.contentResolver.openInputStream(Uri.withAppendedPath(base, Uri.encode(id)))?.use { limited(it, LARGEST) } ?: return@runCatching
                val cube = Native.tidy(text, false)
                if (!f.exists() || !f.readBytes().contentEquals(cube)) { f.writeBytes(cube); changed = true }
            }
        }
        return changed
    }
    companion object { private const val LARGEST = 64 shl 20; private const val RULE = 1 }
}
