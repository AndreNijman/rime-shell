package org.rimeos.camera

import android.os.ParcelFileDescriptor
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.ByteBuffer

/** A word of our own among an mp4's, as `key` and its text. Android's muxer knows only its own. */
object Tags {
    private class Box(val at: Int, val size: Int, val kind: String)

    fun add(file: ParcelFileDescriptor, key: String, text: String) {
        val read = FileInputStream(file.fileDescriptor).channel; val write = FileOutputStream(file.fileDescriptor).channel
        var at = 0L; val end = read.size()
        while (at + 8 <= end) {
            val head = ByteBuffer.allocate(16); read.read(head, at); head.flip()
            val small = head.int.toLong() and 0xffffffffL; val kind = name(head)
            val size = when (small) { 0L -> end - at; 1L -> head.long; else -> small }
            if (size < 8) return
            if (kind == "moov") {
                if (size > 64 shl 20 || small == 1L) return
                val old = ByteBuffer.allocate(size.toInt()); var n = 0L
                while (old.hasRemaining()) { val r = read.read(old, at + n); if (r < 0) return; n += r }
                // Written anew at the end, so that nothing else in the file moves; where it was there is then a gap.
                write.write(ByteBuffer.wrap(with(old.array(), key, text)), end)
                write.write(ByteBuffer.wrap("free".toByteArray()), at + 4)
                write.force(true)
                return
            }
            at += size
        }
    }

    fun with(moov: ByteArray, key: String, text: String): ByteArray {
        val meta = boxes(moov, 8, moov.size).firstOrNull { it.kind == "meta" }
        val without = if (meta == null) moov.copyOfRange(8, moov.size) else moov.copyOfRange(8, meta.at) + moov.copyOfRange(meta.at + meta.size, moov.size)
        var keys = listOf<ByteArray>(); var items = ByteArray(0)
        if (meta != null) for (b in boxes(moov, meta.at + 8, meta.at + meta.size)) when (b.kind) {
            "keys" -> { var p = b.at + 16; keys = List(int(moov, b.at + 12)) { val n = int(moov, p); moov.copyOfRange(p, p + n).also { p += n } } }
            "ilst" -> items = moov.copyOfRange(b.at + 8, b.at + b.size)
        }
        val all = keys + box("mdta", key.toByteArray())
        val item = box(ByteBuffer.allocate(4).putInt(all.size).array(), box("data", ints(1, 0) + text.toByteArray()))
        val fresh = box("meta", box("hdlr", ints(0, 0) + "mdta".toByteArray() + ByteArray(13)) + box("keys", ints(0, all.size) + all.reduce(ByteArray::plus)) + box("ilst", items + item))
        return box("moov", without + fresh)
    }
    private fun boxes(d: ByteArray, from: Int, to: Int): List<Box> {
        val o = mutableListOf<Box>(); var p = from
        while (p + 8 <= to) { val n = int(d, p); if (n < 8 || p + n > to) break; o += Box(p, n, String(d, p + 4, 4, Charsets.ISO_8859_1)); p += n }
        return o
    }
    private fun name(b: ByteBuffer) = ByteArray(4).also { b.get(it) }.toString(Charsets.ISO_8859_1)
    private fun int(d: ByteArray, at: Int) = ByteBuffer.wrap(d).getInt(at)
    private fun ints(vararg v: Int) = ByteBuffer.allocate(v.size * 4).apply { v.forEach { putInt(it) } }.array()
    private fun box(kind: String, body: ByteArray) = box(kind.toByteArray(), body)
    private fun box(kind: ByteArray, body: ByteArray): ByteArray = ByteBuffer.allocate(8 + body.size).putInt(8 + body.size).put(kind).put(body).array()
}
