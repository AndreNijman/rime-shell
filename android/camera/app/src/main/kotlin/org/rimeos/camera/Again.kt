package org.rimeos.camera

import android.content.ContentValues
import android.content.Context
import android.graphics.SurfaceTexture
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES30
import android.os.Handler
import android.os.HandlerThread
import android.provider.MediaStore
import android.util.Log
import android.view.Surface
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit

/**
 * A film that went from the camera straight into the encoder is gone through once more, for its look and its shape: there is
 * time for that now, and there wasn't between two pictures of 240 a second. The first one stays until the second is whole.
 */
class Again(private val c: Context, private val look: String, private val strength: Float, private val tall: Float, private val hint: Int) {
    private val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
    private var context: EGLContext = EGL14.EGL_NO_CONTEXT
    private var film: EGLSurface = EGL14.EGL_NO_SURFACE

    private fun config(deep: Boolean): EGLConfig? {
        val n = if (deep) 10 else 8
        for (films in intArrayOf(1, -1)) {
            val out = arrayOfNulls<EGLConfig>(64); val many = IntArray(1)
            EGL14.eglChooseConfig(display, intArrayOf(EGL14.EGL_RED_SIZE, n, EGL14.EGL_GREEN_SIZE, n, EGL14.EGL_BLUE_SIZE, n, EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT, 0x3142, films, EGL14.EGL_NONE), 0, out, 0, out.size, many, 0)
            fun of(c: EGLConfig?, what: Int) = IntArray(1).also { EGL14.eglGetConfigAttrib(display, c, what, it, 0) }[0]
            out.take(many[0]).firstOrNull { of(it, EGL14.EGL_RED_SIZE) == n && of(it, EGL14.EGL_BLUE_SIZE) == n && (!deep || of(it, EGL14.EGL_ALPHA_SIZE) == 2) }?.let { return it }
        }
        return null
    }

    /** The new film, or nothing where it couldn't be made: then the first one is still there. Takes its time. */
    fun make(from: Uri): Uri? {
        val resolver = c.contentResolver
        val name = resolver.query(from, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null } ?: return null
        val to = resolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name.substringBeforeLast('.') + "-look.mp4"); put(MediaStore.Video.Media.MIME_TYPE, "video/mp4"); put(MediaStore.Video.Media.RELATIVE_PATH, Album.FOLDER); put(MediaStore.Video.Media.IS_PENDING, 1)
        }) ?: return null
        val good = runCatching { through(from, to) }.onFailure { Trouble.note("the look couldn't be put on the film", it) }.isSuccess
        if (!good) { resolver.delete(to, null, null); return null }
        resolver.update(to, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null)
        resolver.delete(from, null, null)
        runCatching { resolver.update(to, ContentValues().apply { put(MediaStore.Video.Media.DISPLAY_NAME, name) }, null, null) }
        return to
    }

    private fun through(from: Uri, to: Uri) {
        val began = System.nanoTime()
        val x = MediaExtractor(); val waits = HandlerThread("again").apply { start() }
        var reader: MediaCodec? = null; var writer: MediaCodec? = null; var muxer: MediaMuxer? = null; var glass = 0L; var source: SurfaceTexture? = null; var surface: Surface? = null
        val file = checkNotNull(c.contentResolver.openFileDescriptor(to, "rw")) { "the film can't be saved" }
        try {
            x.setDataSource(c, from, null)
            val track = (0 until x.trackCount).first { x.getTrackFormat(it).getString(MediaFormat.KEY_MIME)!!.startsWith("video/") }
            x.selectTrack(track)
            val format = x.getTrackFormat(track); val w = format.getInteger(MediaFormat.KEY_WIDTH); val h = format.getInteger(MediaFormat.KEY_HEIGHT)
            format.setInteger(MediaFormat.KEY_ROTATION, 0)
            // As much of it as the shape has, and no bigger than it was.
            val have = h.toFloat() / w
            val ow = if (tall > have) (h / tall / 8).toInt() * 8 else w; val oh = if (tall > have) h else (w * tall / 8).toInt() * 8
            val part = if (tall > have) { val p = have / tall; floatArrayOf((1 - p) / 2, 0f, p, 1f) } else { val p = tall / have; floatArrayOf(0f, (1 - p) / 2, 1f, p) }

            check(EGL14.eglInitialize(display, IntArray(1), 0, IntArray(1), 0)) { "the graphics chip can't be used" }
            var mixes = false
            for (way in Film.WAYS.indices) {
                val kind = Film.WAYS[way]; if (kind.small) continue
                val chosen = config(kind.deep) ?: continue
                for (codec in encoders(kind, ow, oh, 30, 0, false)) {
                    val input = runCatching { codec.createInputSurface().also { codec.start() } }.getOrNull()
                    if (input != null) film = EGL14.eglCreateWindowSurface(display, chosen, input, intArrayOf(EGL14.EGL_NONE), 0)
                    if (film != EGL14.EGL_NO_SURFACE) {
                        mixes = Native.context(display.nativeHandle, film.nativeHandle)
                        if (!mixes) { context = EGL14.eglCreateContext(display, chosen, EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0); mixes = context != EGL14.EGL_NO_CONTEXT && EGL14.eglMakeCurrent(display, film, film, context) }
                        else context = EGL14.eglGetCurrentContext()
                    }
                    if (mixes) { writer = codec; Log.i("RimeCamera", "again: ${ow}x$oh by ${codec.name}, ${kind.name}"); break }
                    if (film != EGL14.EGL_NO_SURFACE) { EGL14.eglDestroySurface(display, film); film = EGL14.EGL_NO_SURFACE }
                    EGL14.eglGetError(); runCatching { codec.stop() }; codec.release()
                }
                if (writer != null) break
            }
            val out = checkNotNull(writer) { "no encoder takes it" }
            glass = Native.glass(); if (look != "") Native.look(glass, look)
            val t = IntArray(1); GLES30.glGenTextures(1, t, 0); GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, t[0])
            for (p in intArrayOf(GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_TEXTURE_MAG_FILTER)) GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, p, GLES30.GL_LINEAR)
            val there = Semaphore(0)
            val seen = SurfaceTexture(t[0]).apply { setDefaultBufferSize(w, h); setOnFrameAvailableListener({ there.release() }, Handler(waits.looper)) }; source = seen
            surface = Surface(seen)
            val into = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!); reader = into
            into.configure(format, surface, null, 0); into.start()
            val mux = MediaMuxer(file.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4).apply { setOrientationHint(hint) }; muxer = mux

            val info = MediaCodec.BufferInfo(); val place = FloatArray(16); var fed = false; var shown = false; var done = false; var to1 = -1; var n = 0; var wrote = 0
            val how = floatArrayOf(0f, 0f, ow.toFloat(), oh.toFloat(), part[0], part[1], part[2], part[3], 0f, 0f, strength, 0f, 0f, 0f, 0f, 0f, 0f, 1f)
            var quiet = System.nanoTime()
            while (!done) {
                check(System.nanoTime() - quiet < 10_000_000_000L) { "nothing came for ten seconds" }
                if (!fed) {
                    val i = into.dequeueInputBuffer(0)
                    if (i >= 0) { val size = x.readSampleData(into.getInputBuffer(i)!!, 0); if (size < 0) { into.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM); fed = true } else { into.queueInputBuffer(i, 0, size, x.sampleTime, 0); x.advance() } }
                }
                if (!shown) {
                    val i = into.dequeueOutputBuffer(info, 2000)
                    if (i >= 0) {
                        val last = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0; val some = info.size > 0; val us = info.presentationTimeUs
                        into.releaseOutputBuffer(i, some)
                        if (some) {
                            check(there.tryAcquire(3, TimeUnit.SECONDS)) { "a picture didn't come" }
                            seen.updateTexImage(); seen.getTransformMatrix(place)
                            Native.picture(glass, t[0], place, w, h, 0f); Native.show(glass, 0, how)
                            EGLExt.eglPresentationTimeANDROID(display, film, us * 1000)
                            check(EGL14.eglSwapBuffers(display, film)) { "the encoder doesn't take it, EGL error ${EGL14.eglGetError()}" }
                            n++; quiet = System.nanoTime()
                        }
                        if (last) { shown = true; out.signalEndOfInputStream() }
                    }
                }
                while (true) {
                    val i = out.dequeueOutputBuffer(info, if (shown) 20_000 else 0)
                    if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) { to1 = mux.addTrack(out.outputFormat); mux.start(); continue }
                    if (i < 0) break
                    if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) { mux.writeSampleData(to1, out.getOutputBuffer(i)!!, info); wrote++; quiet = System.nanoTime() }
                    out.releaseOutputBuffer(i, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) { done = true; break }
                }
            }
            check(wrote > 0 && wrote == n) { "$wrote of $n pictures came out" }
            mux.stop()
            Log.i("RimeCamera", "again: $n pictures in %.1f s".format(java.util.Locale.ROOT, (System.nanoTime() - began) / 1e9))
        } finally {
            runCatching { reader?.stop() }; reader?.release(); runCatching { writer?.stop() }; writer?.release()
            runCatching { muxer?.release() }; x.release(); surface?.release(); source?.release()
            if (glass != 0L) Native.glassEnd(glass)
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            if (film != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, film)
            if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
            EGL14.eglReleaseThread(); waits.quitSafely(); file.close()
        }
    }
}
