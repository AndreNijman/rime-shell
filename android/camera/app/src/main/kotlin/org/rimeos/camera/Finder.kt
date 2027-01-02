package org.rimeos.camera

import android.graphics.Bitmap
import android.graphics.RectF
import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES30
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import android.util.Size
import android.view.Surface
import java.util.concurrent.CountDownLatch
import kotlin.math.abs

/**
 * What the camera sees, to the screen and into films: each picture goes through the shared code's Glass on a thread of its
 * own, which takes the noise out, puts the look on and draws the card with its round corners.
 */
class Finder(private val told: Told) {
    interface Told {
        /** A small picture as it is without a look, a few times a second while somebody wants it. */
        fun small(picture: Bitmap)
        fun failed(why: String)
        /** Taking the noise out of pictures with this many points was too much for the graphics chip. */
        fun tooBig(points: Int)
        /** The first picture since the camera changed. */
        fun sees()
    }

    /** How it is to be shown. Replaced as a whole, from any thread. */
    data class Shown(
        val card: RectF = RectF(), val corner: Float = 0f, val round: Int = 0xff151515.toInt(), val tall: Float = 4 / 3f, val look: String = "", val strength: Float = 1f,
        val zebra: Boolean = false, val peaking: Boolean = false, val calm: Float = 1f, val small: Boolean = true,
    )
    @Volatile var shown = Shown()

    /** Where a film's pictures go. `time` says when in the film one belongs, or -1 to leave it out. */
    class Into(val surface: Surface, val w: Int, val h: Int, val deep: Boolean, val mirror: Boolean, val time: (Long) -> Long)

    private val thread = HandlerThread("finder", android.os.Process.THREAD_PRIORITY_URGENT_DISPLAY).apply { start() }
    private val handler = Handler(thread.looper)
    private var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var context: EGLContext = EGL14.EGL_NO_CONTEXT
    private var usual: EGLConfig? = null
    private var nothing: EGLSurface = EGL14.EGL_NO_SURFACE
    private var screen: EGLSurface = EGL14.EGL_NO_SURFACE
    private var film: EGLSurface = EGL14.EGL_NO_SURFACE
    private var into: Into? = null
    private var glass = 0L
    private var texture = 0
    private var source: SurfaceTexture? = null
    private var size = Size(1440, 1080)
    private var hurry = false                   // slow motion: a picture every few milliseconds, and each that isn't fetched in time is gone
    private var drawnAt = 0L
    private val place = FloatArray(16)
    private var look = ""
    private var fresh = true
    private var last = 0L
    private var smallAt = 0L
    private val little = arrayOf(Bitmap.createBitmap(SMALL, SMALL, Bitmap.Config.ARGB_8888), Bitmap.createBitmap(SMALL, SMALL, Bitmap.Config.ARGB_8888))
    private var which = 0
    // How long pictures take, against how often they come: the noise is left in where the graphics chip can't keep up.
    private var busy = 0f
    private var every = 33f
    @Volatile var calming = 1f; private set
    // Pictures of this size were too much for it. The next film doesn't begin by finding that out again.
    @Volatile var tooBig = Int.MAX_VALUE
    @Volatile var cost = ""; private set        // what it took, where it was too much
    val rate: Float get() = 1000 / every
    @Volatile var took = 0f; private set       // milliseconds for one, smoothed

    @Volatile var mixes = false; private set

    init { handler.post { runCatching { begin() }.onFailure { Trouble.note("no graphics, ${runCatching { EGL14.eglQueryString(display, EGL14.EGL_VERSION) }.getOrNull()}, EGL error ${EGL14.eglGetError()}, GL error ${if (context != EGL14.EGL_NO_CONTEXT) GLES30.glGetError() else 0}", it); told.failed("This phone's graphics can't show the camera.") } } }

    /** The surface the camera draws into, for pictures of this size. */
    fun surface(s: Size, hurried: Boolean, got: (Surface) -> Unit) {
        handler.post {
            val t = source ?: return@post
            hurry = hurried
            size = s; fresh = true; busy = 0f; calming = if (hurried || s.width * s.height >= tooBig) 0f else 1f
            t.setDefaultBufferSize(s.width, s.height)
            if (glass != 0L) Native.forget(glass)
            got(Surface(t))
        }
    }

    fun screen(surface: Surface?) {
        val done = CountDownLatch(1)
        handler.post {
            if (screen != EGL14.EGL_NO_SURFACE) { use(nothing); EGL14.eglDestroySurface(display, screen); screen = EGL14.EGL_NO_SURFACE }
            if (surface != null && surface.isValid && usual != null) {
                screen = EGL14.eglCreateWindowSurface(display, usual, surface, intArrayOf(EGL14.EGL_NONE), 0)
                if (screen != EGL14.EGL_NO_SURFACE) { use(screen); EGL14.eglSwapInterval(display, 0); draw() } else { Trouble.note("the screen can't be drawn on, EGL error ${EGL14.eglGetError()}"); told.failed("This phone's graphics can't show the camera.") }
            }
            done.countDown()
        }
        // The surface is gone as soon as this returns.
        if (surface == null) done.await(1, java.util.concurrent.TimeUnit.SECONDS)
    }

    /** `done` is told why it can't be drawn, or nothing. */
    fun film(to: Into?, done: (String?) -> Unit = {}) {
        handler.post {
            if (film != EGL14.EGL_NO_SURFACE) { use(nothing); EGL14.eglDestroySurface(display, film); film = EGL14.EGL_NO_SURFACE }
            if (into != null) timed = timing()
            into = null; lostFrames = 0; drawn = false; spent.fill(0); most.fill(0); laps = 0
            val wrong = if (to == null) null else runCatching {
                val c = if (to.deep) checkNotNull(config(true)) { "no ten bits" } else usual
                film = EGL14.eglCreateWindowSurface(display, c, to.surface, intArrayOf(EGL14.EGL_NONE), 0)
                val made = EGL14.eglGetError()
                check(film != EGL14.EGL_NO_SURFACE) { "no surface, EGL error $made" }
                check(use(film)) { "the surface can't be drawn on, EGL error ${EGL14.eglGetError()}" }
                use(nothing)
                into = to
                Log.i("RimeCamera", "film: a surface to draw on, ${to.w}x${to.h}, ten bits ${to.deep}, EGL config ${IntArray(1).also { EGL14.eglGetConfigAttrib(display, c, EGL14.EGL_CONFIG_ID, it, 0) }[0]}")
            }.exceptionOrNull()?.let { it.message ?: it.javaClass.simpleName }
            if (wrong != null && film != EGL14.EGL_NO_SURFACE) { use(nothing); EGL14.eglDestroySurface(display, film); film = EGL14.EGL_NO_SURFACE }
            done(wrong)
        }
    }

    /** Draws what there is again, where how it is shown has changed. */
    fun again() { handler.post { if (!fresh) draw() } }

    fun noise(got: (FloatArray) -> Unit) { handler.post { got(if (glass != 0L) Native.noise(glass) else FloatArray(8)) } }

    private fun use(s: EGLSurface) = EGL14.eglMakeCurrent(display, s, s, context)

    // One for films if there is one; if not, one that can at least show the picture.
    // Some have ten bits and don't call them fit for films; whether an encoder takes them is seen by trying.
    private fun config(deep: Boolean): EGLConfig? = config(deep, true) ?: config(deep, false)
    private fun config(deep: Boolean, films: Boolean): EGLConfig? {
        val n = if (deep) 10 else 8
        val want = intArrayOf(
            EGL14.EGL_RED_SIZE, n, EGL14.EGL_GREEN_SIZE, n, EGL14.EGL_BLUE_SIZE, n, EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT or if (deep) 0 else EGL14.EGL_PBUFFER_BIT, if (films) RECORDABLE else EGL14.EGL_NONE, 1, EGL14.EGL_NONE,
        )
        val out = arrayOfNulls<EGLConfig>(64); val many = IntArray(1)
        if (!EGL14.eglChooseConfig(display, want, 0, out, 0, out.size, many, 0)) return null
        if (!deep) return out[0]
        // "At least ten" can be more than an encoder takes: exactly ten, ten, ten and two.
        fun of(c: EGLConfig?, what: Int) = IntArray(1).also { EGL14.eglGetConfigAttrib(display, c, what, it, 0) }[0]
        return out.take(many[0]).firstOrNull { of(it, EGL14.EGL_RED_SIZE) == 10 && of(it, EGL14.EGL_BLUE_SIZE) == 10 && of(it, EGL14.EGL_ALPHA_SIZE) == 2 }
    }

    /** Which ways of drawing with ten bits there are, for the details. */
    private fun depths(): String {
        val all = arrayOfNulls<EGLConfig>(256); val many = IntArray(1)
        EGL14.eglGetConfigs(display, all, 0, all.size, many, 0)
        fun of(c: EGLConfig?, what: Int) = IntArray(1).also { EGL14.eglGetConfigAttrib(display, c, what, it, 0) }[0]
        val chosen = config(true)?.let { of(it, EGL14.EGL_CONFIG_ID) }
        return all.take(many[0]).filter { of(it, EGL14.EGL_RED_SIZE) == 10 && of(it, EGL14.EGL_ALPHA_SIZE) == 2 && of(it, EGL14.EGL_SAMPLES) == 0 && of(it, EGL14.EGL_DEPTH_SIZE) == 0 }
            .joinToString(" ") { val id = of(it, EGL14.EGL_CONFIG_ID); "$id${if (of(it, RECORDABLE) == 1) "f" else ""}${if (id == chosen) "*" else ""}" }.ifEmpty { "none" } + if (chosen == null) ", none chosen" else ""
    }

    private fun begin() {
        display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(EGL14.eglInitialize(display, IntArray(1), 0, IntArray(1), 0)) { "the graphics chip can't be used" }
        usual = checkNotNull(config(false)) { "the graphics chip has no way of drawing films" }
        nothing = EGL14.eglCreatePbufferSurface(display, usual, intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0)
        check(nothing != EGL14.EGL_NO_SURFACE) { "the graphics chip gives no surface" }
        // One that goes with surfaces of any kind: a film may have ten bits where the screen has eight.
        mixes = Native.context(display.nativeHandle, nothing.nativeHandle)
        context = if (mixes) EGL14.eglGetCurrentContext() else EGL14.eglCreateContext(display, usual, EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0)
        check(context != EGL14.EGL_NO_CONTEXT) { "the graphics chip is too old for this camera" }
        check(use(nothing)) { "the graphics chip can't draw" }
        Trouble.graphics = "${GLES30.glGetString(GLES30.GL_RENDERER)}, ${GLES30.glGetString(GLES30.GL_VERSION)}, ${if (mixes) "any depth" else "one depth"}, ten bits ${depths()}"
        glass = Native.glass()
        Native.lacks(glass).let { if (it != "") { Trouble.graphics += ", noise stays in"; Trouble.note("the noise can't be taken out: $it") } }
        val t = IntArray(1); GLES30.glGenTextures(1, t, 0); texture = t[0]
        GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, texture)
        for (p in intArrayOf(GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_TEXTURE_MAG_FILTER)) GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, p, GLES30.GL_LINEAR)
        for (p in intArrayOf(GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_TEXTURE_WRAP_T)) GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, p, GLES30.GL_CLAMP_TO_EDGE)
        source = SurfaceTexture(texture).apply { setOnFrameAvailableListener({ runCatching { came() }.onFailure { e -> Trouble.note("a picture was lost", e) } }, handler) }
        Log.i("RimeCamera", "graphics: ${Trouble.graphics}")
    }

    private fun came() {
        val t = source ?: return
        // Going from one surface to another costs time, which slow motion doesn't have.
        use(if (hurry && into != null) film else if (screen != EGL14.EGL_NO_SURFACE) screen else nothing)
        t.updateTexImage(); t.getTransformMatrix(place)
        val now = t.timestamp
        val gap = (now - last) / 1e6f
        if (last != 0L && gap in 1f..200f) every += 0.1f * (gap - every)
        last = now
        val start = SystemClock.elapsedRealtimeNanos(); var mark = start
        fun lap(i: Int) { val n = SystemClock.elapsedRealtimeNanos(); spent[i] += n - mark; most[i] = maxOf(most[i], n - mark); mark = n }
        // Upright already: the matrix turns it.
        val turned = abs(place[0]) < 0.5f
        val w = if (turned) size.height else size.width; val h = if (turned) size.width else size.height
        Native.picture(glass, texture, place, w, h, shown.calm * calming)
        if (shown.look != look) { look = shown.look; runCatching { Native.look(glass, look) }.onFailure { Trouble.note("a look can't be read", it); told.failed("This look can't be read.") } }
        val first = fresh; fresh = false; laps++; lap(0)
        into?.let { f ->
            val at = f.time(now)
            if (at >= 0 && !use(film)) lostOne("can't be drawn on")
            else if (at >= 0) {
                Native.show(glass, 0, how(0, 0, f.w, f.h, part(w, h, f.w.toFloat() / f.h), turn = 270, mirror = f.mirror))
                EGLExt.eglPresentationTimeANDROID(display, film, at); lap(1)
                if (!EGL14.eglSwapBuffers(display, film)) lostOne("doesn't take it") else if (!drawn) { drawn = true; Log.i("RimeCamera", "film: the first picture is drawn and taken, GL error ${GLES30.glGetError()}") }
                lap(2)
            }
        }
        // The eye is content with fewer, and waiting for the screen costs pictures.
        val filming = into != null
        if (!hurry && !(filming && every < 25)) draw() else { val t0 = SystemClock.elapsedRealtime(); if (t0 - drawnAt >= 30) { drawnAt = t0; draw() } }
        lap(3)
        if (hurry && filming) { if (first) told.sees(); return }
        if (shown.small && SystemClock.elapsedRealtime() - smallAt > if (into != null) 1000 else 250) {
            smallAt = SystemClock.elapsedRealtime(); which = which xor 1
            Native.read(glass, how(0, 0, SMALL, SMALL, part(w, h, 1f), plain = true), little[which])
            told.small(little[which])
        }
        // The chip's own time, now and then: waiting for it costs some.
        if (!hurry && frames++ % 8 == 4) { GLES30.glFinish(); measured((SystemClock.elapsedRealtimeNanos() - start) / 1e6f) }
        if (first) { Log.i("RimeCamera", "pictures: $size, turned by ${place.slice(listOf(0, 4, 12, 1, 5, 13))}"); told.sees() }
    }
    private val spent = LongArray(4); private val most = LongArray(4); private var laps = 0
    /** Where a picture's time went since the film began, in milliseconds: on average and at most. */
    private fun timing() = "a picture took " + listOf("taking", "drawing", "giving to the encoder", "screen").withIndex().joinToString(", ") { (i, w) -> "$w %.1f/%.1f".format(java.util.Locale.ROOT, spent[i] / 1e6 / laps.coerceAtLeast(1), most[i] / 1e6) }
    @Volatile private var timed = ""
    fun times() = timed
    private var frames = 0
    private var lostFrames = 0
    private var drawn = false
    private fun lostOne(how: String) { val e = EGL14.eglGetError(); if (lostFrames++ % 100 == 0) Trouble.note("a film's picture was lost: the surface $how, EGL error $e") }
    private fun measured(ms: Float) {
        took = if (took == 0f) ms else took + 0.3f * (ms - took)
        busy = if (ms > every * 20) 4f else if (ms > every * 4) busy + 2 else if (ms > every * 0.9f) busy + 1 else maxOf(0f, busy - 0.5f)
        if (busy >= 4 && calming > 0) {
            calming = 0f; busy = 0f
            // Slow motion has less time for each, which says nothing about the ordinary rate.
            if (every > 25) { tooBig = minOf(tooBig, size.width * size.height); told.tooBig(tooBig) }
            cost = ", with it %.1f ms at $size".format(java.util.Locale.ROOT, took); took = 0f
            Log.i("RimeCamera", "no denoising: %.1f ms a picture, one every %.1f".format(ms, every))
        }
    }

    /** The middle of a picture, as much of it as a card of this shape has. */
    private fun part(w: Int, h: Int, tall: Float): FloatArray {
        val have = h.toFloat() / w
        return if (tall > have) { val p = have / tall; floatArrayOf((1 - p) / 2, 0f, p, 1f) } else { val p = tall / have; floatArrayOf(0f, (1 - p) / 2, 1f, p) }
    }
    private fun how(x: Int, y: Int, w: Int, h: Int, part: FloatArray, turn: Int = 0, mirror: Boolean = false, corner: Float = 0f, plain: Boolean = false, marks: Boolean = false): FloatArray {
        val s = shown; val c = s.round
        return floatArrayOf(
            x.toFloat(), y.toFloat(), w.toFloat(), h.toFloat(), part[0], part[1], part[2], part[3], turn.toFloat(), if (mirror) 1f else 0f, if (plain) 0f else s.strength, corner,
            (c shr 16 and 255) / 255f, (c shr 8 and 255) / 255f, (c and 255) / 255f, if (marks && s.zebra) 1f else 0f, if (marks && s.peaking) 1f else 0f, 1f,
        )
    }

    private fun draw() {
        if (screen == EGL14.EGL_NO_SURFACE || !use(screen)) return
        val s = shown
        val high = IntArray(1); EGL14.eglQuerySurface(display, screen, EGL14.EGL_HEIGHT, high, 0)
        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
        GLES30.glClearColor((s.round shr 16 and 255) / 255f, (s.round shr 8 and 255) / 255f, (s.round and 255) / 255f, 1f)
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT)
        if (!fresh && s.card.width() > 1) {
            val turned = abs(place[0]) < 0.5f
            val w = if (turned) size.height else size.width; val h = if (turned) size.width else size.height
            val cw = s.card.width().toInt(); val ch = s.card.height().toInt()
            Native.show(glass, 0, how(s.card.left.toInt(), high[0] - s.card.top.toInt() - ch, cw, ch, part(w, h, ch.toFloat() / cw), corner = s.corner, marks = true))
        }
        EGL14.eglSwapBuffers(display, screen)
    }

    fun end() {
        handler.post {
            source?.release(); source = null
            if (glass != 0L) { use(nothing); Native.glassEnd(glass); glass = 0 }
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            for (s in listOf(screen, film, nothing)) if (s != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, s)
            if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
            EGL14.eglReleaseThread()
            thread.quitSafely()
        }
    }
    companion object { const val SMALL = 132; private const val RECORDABLE = 0x3142 }
}
