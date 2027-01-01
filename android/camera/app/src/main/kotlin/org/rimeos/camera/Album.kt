package org.rimeos.camera

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

data class Taken(val uri: Uri, val name: String, val film: Boolean, val at: LocalDateTime, val w: Int, val h: Int)

/** The camera's own folder among the phone's pictures. */
object Album {
    val FOLDER = Environment.DIRECTORY_DCIM + "/Rime"
    private val files: Uri = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)

    /** What was taken, the newest first. Raw photos go with theirs. */
    fun all(c: Context): List<Taken> {
        val f = MediaStore.Files.FileColumns.MEDIA_TYPE
        val cols = arrayOf(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME, f, MediaStore.MediaColumns.DATE_ADDED, MediaStore.MediaColumns.DATE_TAKEN, MediaStore.MediaColumns.WIDTH, MediaStore.MediaColumns.HEIGHT, MediaStore.MediaColumns.ORIENTATION)
        val out = mutableListOf<Taken>()
        c.contentResolver.query(files, cols, "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND $f IN (1, 3) AND ${MediaStore.MediaColumns.MIME_TYPE} NOT LIKE '%dng'", arrayOf("$FOLDER/"), "${MediaStore.MediaColumns.DISPLAY_NAME} DESC")?.use { q ->
            while (q.moveToNext()) {
                val film = q.getInt(2) == 3
                val base = if (film) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                val ms = q.getLong(4).takeIf { it > 0 } ?: (q.getLong(3) * 1000)
                val lying = q.getInt(7) % 180 != 0
                out += Taken(ContentUris.withAppendedId(base, q.getLong(0)), q.getString(1).orEmpty(), film, LocalDateTime.ofInstant(Instant.ofEpochMilli(ms), ZoneId.systemDefault()), q.getInt(if (lying) 6 else 5), q.getInt(if (lying) 5 else 6))
            }
        }
        return out
    }

    fun save(c: Context, name: String, kind: String, write: (java.io.OutputStream) -> Unit): Uri {
        val r = c.contentResolver
        val uri = r.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name); put(MediaStore.MediaColumns.MIME_TYPE, kind); put(MediaStore.MediaColumns.RELATIVE_PATH, FOLDER); put(MediaStore.MediaColumns.IS_PENDING, 1)
        }) ?: throw java.io.IOException("the photo can't be saved")
        try { checkNotNull(r.openOutputStream(uri)).use(write) } catch (e: Exception) { r.delete(uri, null, null); throw e }
        r.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        return uri
    }
    fun save(c: Context, file: File, name: String, kind: String): Uri = save(c, name, kind) { o -> file.inputStream().use { it.copyTo(o, 1 shl 20) } }

    /** Away with it, and with its raw photo. */
    fun drop(c: Context, t: Taken): Boolean {
        val raw = t.name.substringBeforeLast('.') + ".dng"
        if (!t.film) runCatching { c.contentResolver.delete(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} = ?", arrayOf("$FOLDER/", raw)) }
        return runCatching { c.contentResolver.delete(t.uri, null, null) > 0 }.getOrDefault(false)
    }
}
