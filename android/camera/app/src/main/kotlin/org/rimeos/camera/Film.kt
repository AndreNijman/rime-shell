package org.rimeos.camera

import android.content.ContentValues
import android.content.Context
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.provider.MediaStore
import android.util.Log
import android.view.Surface
import org.json.JSONArray
import org.json.JSONObject
import java.nio.ByteBuffer
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** What a film should be. */
data class Filming(
    val w: Int, val h: Int, val rate: Int, val hint: Int, val mirror: Boolean, val lapse: Int, val slow: Int, val sound: Boolean, val mic: Mic?, val late: Long?, val matching: Boolean, val shift: Int, val calm: Float, val way: Int = 0,
    /** How slow motion goes in: the camera gives its pictures to this surface itself (nothing: no more of them), and says what was wrong. */
    val straight: ((Surface?, (String?) -> Unit) -> Unit)? = null,
)

/** A film being made: pictures from the finder and sound from the microphones, through the phone's own encoders into one file. */
class Film(private val c: Context, private val finder: Finder, private val s: Filming, private val told: Told) {
    interface Told {
        fun loud(v: List<Float>)
        fun late(mic: Mic, ms: Int)
        /** `bare`: it came straight from the camera, without its look and its shape. */
        fun ended(uri: Uri?, why: String?, bare: Boolean)
        /** Pictures have come out of the encoder, made in this way: one of WAYS. */
        fun runs(way: Int)
        /** None have, and there is no use in waiting. */
        fun stuck(way: Int)
        /** It lost pictures, which a simpler way may not. */
        fun slowed(way: Int)
    }
    private class Packet(val data: ByteBuffer, val info: MediaCodec.BufferInfo)

    private val uri: Uri
    private lateinit var file: ParcelFileDescriptor
    private lateinit var muxer: MediaMuxer
    private lateinit var video: MediaCodec
    private var way = s.way
    private var straight = s.straight != null
    private var audio: MediaCodec? = null
    private var ear: Ear? = null
    private var own: Ear? = null                       // the phone's own, which only listens along
    private var clock = 0L
    private val lock = Any()
    private var videoTrack = -1
    private var audioTrack = -1
    private var started = false
    private val waiting = mutableListOf<Pair<Boolean, Packet>>()
    private var sounds = mutableListOf<Packet>()      // until it is known how late they are
    private var late: Long? = null                     // µs
    private var held = false
    @Volatile private var zero = 0L                    // the first picture, on the camera's clock
    @Volatile private var ending = false
    private val drained = CountDownLatch(1)
    private var frames = 0L
    @Volatile var lastNs = 0L; private set
    private var wrong: String? = null
    @Volatile private var given = false                // up: a picture that comes now is too late
    var notes = JSONObject()
    val name = freshName(c)
    /** What is in the film, not what the camera has seen: the clock stands still where nothing is being kept. */
    val seconds: Double get() = lastUs / 1e6
    @Volatile private var lastUs = 0L
    @Volatile private var out = 0                      // pictures that came out of the encoder

    init {
        val resolver = c.contentResolver
        uri = checkNotNull(resolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, "$name.mp4"); put(MediaStore.Video.Media.MIME_TYPE, "video/mp4"); put(MediaStore.Video.Media.RELATIVE_PATH, Album.FOLDER); put(MediaStore.Video.Media.IS_PENDING, 1)
        })) { "the film can't be saved" }
        try {
            file = checkNotNull(resolver.openFileDescriptor(uri, "rw")) { "the film can't be saved" }
            muxer = MediaMuxer(file.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4).apply { setOrientationHint(s.hint) }
            begun()
            thread(name = "film") { pictures() }
            if (s.sound && s.lapse == 1 && s.slow == 1) startSound()
            thread(name = "film watch") { watch() }
        } catch (e: Exception) {
            if (::muxer.isInitialized) runCatching { muxer.release() }
            if (::file.isInitialized) runCatching { file.close() }
            resolver.delete(uri, null, null); throw e
        }
    }

    /** The best way this phone has of filming, from `way` on: what an encoder says it can take and what the graphics can draw are two things. */
    private fun begun() {
        if (straight && went()) return
        straight = false
        var why = "this phone can't make a film of this size"
        while (way < WAYS.size) {
            val to = WAYS[way]
            val h = if (to.small) s.h * SMALL / maxOf(s.w, SMALL) / 8 * 8 else s.h; val w = if (to.small) minOf(s.w, SMALL) else s.w
            if (!to.deep || finder.mixes) for (codec in encoders(to, w, h, if (to.small) minOf(s.rate, 30) else s.rate, if (s.lapse == 1) (if (to.small) minOf(s.rate, 30) else s.rate) * s.slow else 0, false)) {
                val done = CountDownLatch(1); var wrong: String? = "the graphics didn't answer"
                runCatching {
                    val surface = codec.createInputSurface(); codec.start()
                    finder.film(Finder.Into(surface, w, h, to.deep, s.mirror, ::time)) { wrong = if (way < refuse) "refused, to try what then" else it; done.countDown() }
                    done.await(4, TimeUnit.SECONDS)
                }.onFailure { wrong = it.message ?: it.javaClass.simpleName }
                if (wrong == null) { video = codec; Log.i("RimeCamera", "film ${w}x$h by ${codec.name}, ${to.name}"); return }
                why = wrong!!; Trouble.note("no film with ${codec.name}, ${to.name}: $why")
                val gone = CountDownLatch(1); finder.film(null) { gone.countDown() }; gone.await(4, TimeUnit.SECONDS)
                frames = 0; zero = 0; lastNs = 0
                runCatching { codec.stop() }; codec.release()
            }
            way++
        }
        error(why)
    }

    /** Straight from the camera: nothing stands between two pictures but the encoder. */
    private fun went(): Boolean {
        for (i in WAYS.indices) if (!WAYS[i].deep && !WAYS[i].small && i >= s.way) for (codec in encoders(WAYS[i], Lens.QUICK.width, Lens.QUICK.height, 30 * s.slow, 30 * s.slow, true)) {
            val done = CountDownLatch(1); var wrong: String? = "the camera didn't answer"
            runCatching {
                val surface = codec.createInputSurface(); codec.start()
                s.straight!!(surface) { wrong = it; done.countDown() }
                done.await(5, TimeUnit.SECONDS)
            }.onFailure { wrong = it.message ?: it.javaClass.simpleName }
            if (wrong == null) { way = i; video = codec; Log.i("RimeCamera", "film ${Lens.QUICK} by ${codec.name}, ${WAYS[i].name}, straight from the camera"); return true }
            Trouble.note("no film straight into ${codec.name}, ${WAYS[i].name}: $wrong")
            val gone = CountDownLatch(1); s.straight!!(null) { gone.countDown() }; gone.await(5, TimeUnit.SECONDS)
            runCatching { codec.stop() }; codec.release()
        }
        return false
    }

    /** A film that gets no pictures must not look as if it were one. */
    private fun watch() {
        val until = SystemClock.elapsedRealtime() + 4000 + s.lapse * 200L
        while (out == 0 && !ending && SystemClock.elapsedRealtime() < until) Thread.sleep(50)
        if (ending) return
        if (out == 0) { given = true; Trouble.note("no pictures came out of the film's encoder, ${WAYS[way].name}: $frames went in"); if (way == WAYS.size - 1) wrong = "This phone's encoder gives no pictures. Copy the details in Settings."; told.stuck(way); return }
        told.runs(way)
        // The file is begun when the sound is there as well. Pictures alone are better than nothing.
        val sound = SystemClock.elapsedRealtime() + 4000
        while (!started && !ending && SystemClock.elapsedRealtime() < sound) Thread.sleep(50)
        synchronized(lock) { if (!started && !ending) { Trouble.note("no sound came"); wrong = "The film has no sound: the microphone gave none."; audioTrack = NONE; begin() } }
    }

    private fun startSound() {
        val want = s.mic?.channels?.coerceIn(1, 2) ?: 2
        // On which clock the camera tells its times is seen from the first picture: both are asked for what they say now.
        thread(name = "sound", priority = Thread.MAX_PRIORITY) {
            while (zero == 0L && !ending) Thread.sleep(5)
            if (ending) { synchronized(lock) { audioTrack = NONE; begin() }; return@thread }
            val monotonic = kotlin.math.abs(System.nanoTime() - zero) < kotlin.math.abs(SystemClock.elapsedRealtimeNanos() - zero)
            runCatching { listen(want, monotonic) }.onFailure { Trouble.note("no sound", it); wrong = "The film has no sound: " + (it.message ?: "the microphone can't be used") + "."; synchronized(lock) { if (audioTrack < 0) audioTrack = NONE; begin() } }
        }
    }

    /** When in the film a picture of the camera belongs, in nanoseconds. On the finder's thread. */
    private fun time(ns: Long): Long {
        if (ending) return -1
        if (way < mute) return -1
        val n = frames++
        if (zero == 0L) zero = ns
        if (s.lapse > 1) { lastNs = ns; return if (n % s.lapse == 0L) n / s.lapse * 1_000_000_000L / 30 else -1 }
        if (ns <= lastNs) return -1
        lastNs = ns
        return (ns - zero) * s.slow
    }

    private fun pictures() {
        val info = MediaCodec.BufferInfo()
        try {
            while (true) {
                val i = video.dequeueOutputBuffer(info, 20_000)
                if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) synchronized(lock) { videoTrack = muxer.addTrack(video.outputFormat); if (!(s.sound && s.lapse == 1 && s.slow == 1)) audioTrack = NONE; begin() }
                if (i < 0) continue
                // The camera's own time, a microsecond at a time: from the first picture on, and as slow as it is to be.
                if (straight && info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    val ns = info.presentationTimeUs * 1000
                    if (zero == 0L) zero = ns
                    lastNs = ns; frames++; info.presentationTimeUs = (ns - zero) / 1000 * s.slow
                }
                if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) { write(true, video.getOutputBuffer(i)!!, info); if (out++ == 0) Log.i("RimeCamera", "film: the first picture came out of the encoder, ${info.size} bytes"); if (started) lastUs = maxOf(lastUs, info.presentationTimeUs) }
                video.releaseOutputBuffer(i, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
        } catch (e: Exception) { if (!ending || out > 0) { Trouble.note("the film stopped", e); wrong = "The film stopped by itself: there may be no room left." } }
        drained.countDown()
    }

    private fun begin() {
        if (started || videoTrack < 0 || audioTrack == -1) return
        muxer.start(); started = true; Log.i("RimeCamera", "film: the file is begun, sound ${audioTrack != NONE}")
        waiting.forEach { (v, p) -> muxer.writeSampleData(if (v) videoTrack else audioTrack, p.data, p.info) }; waiting.clear()
    }
    private fun write(v: Boolean, data: ByteBuffer, info: MediaCodec.BufferInfo) = synchronized(lock) {
        if (!v && audioTrack == NONE) Unit
        else if (started) muxer.writeSampleData(if (v) videoTrack else audioTrack, data, info)
        else {
            val copy = ByteBuffer.allocate(info.size); data.position(info.offset); data.limit(info.offset + info.size); copy.put(data); copy.flip()
            waiting += v to Packet(copy, MediaCodec.BufferInfo().apply { set(0, info.size, info.presentationTimeUs, info.flags) })
        }
    }

    // ── Sound ───────────────────────────────────────────────────────────────
    private val fresh = java.util.concurrent.LinkedBlockingQueue<Pair<FloatArray, Long>>(500)
    private fun listen(want: Int, monotonic: Boolean) {
        val first = Ear(c, s.mic, want, monotonic) { v, n, k, ns -> told.loud(loudest(v, k, n)); fresh.offer(v.copyOf(n * k) to ns) }
        ear = first
        clock = Native.ears(first.channels)
        Native.earsBegin(clock, zero)
        val outside = s.mic?.outside == true
        late = if (outside) s.late?.times(1000) else 0
        held = outside && s.matching && late == null
        if (outside && s.matching) own = runCatching { Ear(c, null, 1, monotonic) { v, n, k, ns -> synchronized(lock) { if (clock != 0L) Native.match(clock, 1, v, n, k, ns) } } }.onFailure { held = false; if (late == null) late = 0 }.getOrNull() else if (late == null) late = 0
        val k = first.channels
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).also { audio = it }
        codec.configure(MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, Ear.RATE, k).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC); setInteger(MediaFormat.KEY_BIT_RATE, if (k == 2) 320_000 else 192_000)
            setInteger(MediaFormat.KEY_PCM_ENCODING, android.media.AudioFormat.ENCODING_PCM_16BIT); setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
        }, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec.start()
        var count = 0L; val info = MediaCodec.BufferInfo(); var over = false
        fun drain(wait: Long): Boolean {
            while (true) {
                val i = codec.dequeueOutputBuffer(info, wait)
                if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) { synchronized(lock) { if (!started) { audioTrack = muxer.addTrack(codec.outputFormat); begin() } }; continue }
                if (i < 0) return false
                val data = codec.getOutputBuffer(i)!!
                if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) sounded(data, info)
                val last = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                codec.releaseOutputBuffer(i, false)
                if (last) return true
            }
        }
        fun give(v: FloatArray, end: Boolean) {
            var at = 0
            while (at < v.size || end) {
                val i = codec.dequeueInputBuffer(50_000); if (i < 0) { drain(0); continue }
                val b = codec.getInputBuffer(i)!!; b.clear()
                val n = minOf((v.size - at) / k, b.remaining() / 2 / k)
                val shorts = b.order(java.nio.ByteOrder.nativeOrder()).asShortBuffer()
                for (x in 0 until n * k) shorts.put((v[at + x].coerceIn(-1f, 1f) * 32767).toInt().toShort())
                at += n * k
                val last = end && at >= v.size
                codec.queueInputBuffer(i, 0, n * k * 2, count * 1_000_000 / Ear.RATE, if (last) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                count += n
                if (last) return
            }
        }
        while (!over) {
            val p = fresh.poll(50, TimeUnit.MILLISECONDS)
            if (p != null) {
                val n = p.first.size / k
                if (own != null) {
                    val found = synchronized(lock) { Native.match(clock, 0, p.first, n, k, p.second) }
                    if (!found.isNaN()) { val ms = Math.round(found * 1000).toInt(); if (late == null || held) { late = ms * 1000L }; s.mic?.let { told.late(it, ms) }; if (held) synchronized(lock) { held = false; release() } }
                }
                if (held && (p.second - zero) > 40_000_000_000L) { late = 0; held = false; release() }
                // Up to the last picture, and no further.
                val out = synchronized(lock) { Native.heard(clock, p.first, n, p.second) }
                if (out.isNotEmpty()) give(out, false)
                drain(0)
            }
            if (ending && (p == null || p.second > lastNs + 300_000_000L + (late ?: 0) * 1000)) {
                ear?.end(); own?.end()
                give(synchronized(lock) { Native.silence(clock, lastNs) }, true)
                while (!drain(100_000)) Unit
                over = true
            }
        }
        if (late == null) late = 0
        held = false; release()
        codec.stop(); codec.release(); audio = null
        synchronized(lock) { Native.earsEnd(clock); clock = 0 }
        soundDone.countDown()
    }
    private val soundDone = CountDownLatch(1)
    private fun sounded(data: ByteBuffer, info: MediaCodec.BufferInfo) {
        val copy = ByteBuffer.allocate(info.size); data.position(info.offset); data.limit(info.offset + info.size); copy.put(data); copy.flip()
        sounds += Packet(copy, MediaCodec.BufferInfo().apply { set(0, info.size, info.presentationTimeUs, info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME) })
        if (!held) release()
    }
    /** What came late is moved to where it belongs; what would lie before the film or after it is left out. */
    private fun release() {
        val off = (late ?: 0) + s.shift * 1000L
        val end = if (ending) (lastNs - zero) / 1000 else Long.MAX_VALUE
        for (p in sounds) { p.info.presentationTimeUs -= off; if (p.info.presentationTimeUs in 0..end) write(false, p.data, p.info) }
        sounds = mutableListOf()
    }

    // ── The end ─────────────────────────────────────────────────────────────
    fun stop() {
        if (ending) return
        ending = true
        if (straight) s.straight!!(null) { finish() } else finder.film(null) { finish() }
    }
    private fun finish() {
        thread(name = "film end") {
            runCatching { video.signalEndOfInputStream() }
            // One that was given nothing may never say that it is done.
            drained.await(if (out == 0) 1 else 8, TimeUnit.SECONDS)
            if (audioTrack != NONE) soundDone.await(8, TimeUnit.SECONDS)
            val good = started && out > 0 && !given
            val kept = (frames - 1) * 1e9 / (lastNs - zero).coerceAtLeast(1)
            if (good && s.lapse == 1 && s.slow == 1 && s.rate == 60 && way == 0 && lastNs - zero > 2_000_000_000L && kept < 56) told.slowed(way)
            Log.i("RimeCamera", "film: the end, $frames pictures in, $out out, ${WAYS[way].name}, " + "%.1f a second${if (straight) ", straight" else ""}, ".format(java.util.Locale.ROOT, kept) + finder.times())
            runCatching { if (started) muxer.stop() }.onFailure { wrong = "The film couldn't be finished." }
            runCatching { muxer.release() }; runCatching { video.stop() }; video.release()
            if (good && wrong?.contains("finished") != true) runCatching { Tags.add(file, "com.rime.noise", notes.toString()) }.onFailure { Trouble.note("the film's notes weren't kept", it) }
            runCatching { file.close() }
            if (good) { c.contentResolver.update(uri, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null); told.ended(uri, wrong, straight) }
            else { c.contentResolver.delete(uri, null, null); told.ended(null, wrong ?: "Nothing was filmed.", false) }
        }
    }
    companion object {
        private const val NONE = -2
        /** Ways of making a film, the best first. */
        class Way(val name: String, val mime: String, val deep: Boolean, val small: Boolean = false)
        val WAYS = listOf(
            Way("HEVC in 10 bit", MediaFormat.MIMETYPE_VIDEO_HEVC, true), Way("HEVC", MediaFormat.MIMETYPE_VIDEO_HEVC, false),
            Way("H.264", MediaFormat.MIMETYPE_VIDEO_AVC, false), Way("H.264 in 1080p", MediaFormat.MIMETYPE_VIDEO_AVC, false, true),
        )
        private const val SMALL = 1920
        /** For tests: ways before this one are refused by the graphics, or get no pictures. */
        @Volatile internal var refuse = 0
        @Volatile internal var mute = 0
        /** For tests: every film goes straight, as slow motion does. A virtual phone has no quick camera. */
        @Volatile internal var through = false
        fun notes(us: Double, iso: Double, gains: List<Float>, noise: List<List<Double>>, seen: FloatArray, live: Float): JSONObject = JSONObject()
            .put("version", 1).put("live", live.toDouble()).put("tone", "phone").put("exposure_us", us).put("iso", iso).put("gains", JSONArray(gains.map { it.toDouble() }))
            .put("sensor", JSONArray(noise.map { JSONArray(it) })).put("seen", JSONArray(seen.map { it.toDouble() }))
    }
}

/**
 * Those that take it, set up and not started. `hurry`: how many pictures really come in a second, or 0 where nobody waits.
 * `straight`: from the camera, whose pictures say themselves what their colours are.
 */
fun encoders(to: Film.Companion.Way, w: Int, h: Int, fps: Int, hurry: Int, straight: Boolean) = sequence {
    fun format(mime: String, ten: Boolean) = MediaFormat.createVideoFormat(mime, w, h).apply {
        val whole = w.toLong() * h
        // Much, for it is to be edited: about 0.38 bits a pixel of HEVC at 30 a second, and a half more for twice the pictures.
        val much = whole * 30 * 0.38 * (if (mime == MediaFormat.MIMETYPE_VIDEO_AVC) 1.5 else 1.0) * (if (fps > 60) 5.0 else if (fps > 30) 1.5 else 1.0)
        setInteger(MediaFormat.KEY_BIT_RATE, much.toInt().coerceIn(4_000_000, 160_000_000))
        setInteger(MediaFormat.KEY_BITRATE_MODE, MediaCodecInfo.EncoderCapabilities.BITRATE_MODE_VBR)
        setInteger(MediaFormat.KEY_FRAME_RATE, fps); setFloat(MediaFormat.KEY_I_FRAME_INTERVAL, 1f)
        setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
        if (!straight) { setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT709); setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO); setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED) }
        setInteger(MediaFormat.KEY_PRIORITY, if (hurry > 0) 0 else 1)
        // How fast they really come: an encoder told of 30 takes its time, and slow motion waits for it.
        if (hurry > 0) setInteger(MediaFormat.KEY_OPERATING_RATE, hurry)
        if (ten) setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10)
        else if (mime == MediaFormat.MIMETYPE_VIDEO_AVC) setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.AVCProfileHigh)
    }
    val hevc = MediaFormat.MIMETYPE_VIDEO_HEVC; val list = MediaCodecList(MediaCodecList.REGULAR_CODECS)
    val hard = list.codecInfos.filter { it.isEncoder && it.isHardwareAccelerated }
    val mime = to.mime; val d = to.deep
    if (d && hard.none { i -> hevc in i.supportedTypes && i.getCapabilitiesForType(hevc).profileLevels.any { it.profile == MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10 } }) return@sequence
    // Hardware first; a virtual phone has none.
    val names = (hard.filter { mime in it.supportedTypes } + list.codecInfos.filter { it.isEncoder && !it.isHardwareAccelerated && mime == MediaFormat.MIMETYPE_VIDEO_AVC && mime in it.supportedTypes }).map { it.name }
    for (n in names) {
        val codec = runCatching { MediaCodec.createByCodecName(n) }.getOrNull() ?: continue
        val good = runCatching { codec.configure(format(mime, d), null, null, MediaCodec.CONFIGURE_FLAG_ENCODE) }.recoverCatching { e ->
            // Some take no profile, as long as they are not told of one.
            if (d) throw e
            codec.reset(); codec.configure(format(mime, false).apply { removeKey(MediaFormat.KEY_PROFILE); removeKey(MediaFormat.KEY_BITRATE_MODE); removeKey(MediaFormat.KEY_OPERATING_RATE) }, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        }
        if (good.isSuccess) yield(codec) else { Trouble.note("$n can't, ${to.name}", good.exceptionOrNull()); codec.release() }
    }
}
