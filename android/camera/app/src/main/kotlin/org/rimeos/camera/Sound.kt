package org.rimeos.camera

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTimestamp
import android.media.MediaRecorder
import android.os.Build
import android.os.SystemClock
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.max

/** A microphone somebody can choose. `key` is the same after a restart and says nothing about whose it is. */
class Mic(val id: Int, val key: String, val title: String, val channels: Int, val outside: Boolean, val wireless: Boolean) {
    fun hears() = if (channels > 1) "Left and right" else "One microphone"
}

private val WIRELESS = setOf(AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_BLE_HEADSET)
private val CABLE = setOf(AudioDeviceInfo.TYPE_USB_DEVICE, AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_LINE_ANALOG)

fun mics(c: Context): List<Mic> = c.getSystemService(AudioManager::class.java).getDevices(AudioManager.GET_DEVICES_INPUTS)
    .filter { it.type in WIRELESS || it.type in CABLE }
    .map { d ->
        val name = d.productName?.toString().orEmpty().ifBlank { "Microphone" }
        Mic(d.id, "%08x".format("${d.type}/$name".hashCode()), name, d.channelCounts.maxOrNull() ?: if (d.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO) 1 else 2, true, d.type in WIRELESS)
    }.distinctBy { it.key }

/** One microphone, heard on a thread of its own, each piece with the time it was heard on the camera's clock. */
class Ear(private val c: Context, private val mic: Mic?, channels: Int, private val monotonic: Boolean, private val heard: (FloatArray, Int, Int, Long) -> Unit) {
    val channels: Int
    private val record: AudioRecord
    @Volatile private var on = true
    private val manager = c.getSystemService(AudioManager::class.java)
    private var routed = false

    init {
        val device = mic?.let { m -> manager.getDevices(AudioManager.GET_DEVICES_INPUTS).firstOrNull { it.id == m.id } }
        // Earbuds open their microphones only for a call, or what looks like one to them.
        if (mic?.wireless == true) manager.availableCommunicationDevices.firstOrNull { it.productName == device?.productName && it.type in WIRELESS }?.let { routed = manager.setCommunicationDevice(it) }
        var made: AudioRecord? = null; var n = channels
        while (made == null && n >= 1) { made = make(n, device); if (made == null) n-- }
        record = made ?: throw java.io.IOException("the microphone can't be used")
        this.channels = n
        record.startRecording()
        thread(name = "ear", priority = Thread.MAX_PRIORITY) { listen() }
    }

    @SuppressLint("MissingPermission")
    private fun make(n: Int, device: AudioDeviceInfo?): AudioRecord? = runCatching {
        val format = AudioFormat.Builder().setSampleRate(RATE).setEncoding(AudioFormat.ENCODING_PCM_FLOAT).setChannelMask(if (n == 2) AudioFormat.CHANNEL_IN_STEREO else AudioFormat.CHANNEL_IN_MONO).build()
        val least = AudioRecord.getMinBufferSize(RATE, format.channelMask, AudioFormat.ENCODING_PCM_FLOAT)
        AudioRecord.Builder().setAudioSource(if (device != null) MediaRecorder.AudioSource.MIC else MediaRecorder.AudioSource.CAMCORDER).setAudioFormat(format).setBufferSizeInBytes(max(least, RATE * 4 * n / 2)).build()
            .also { if (device != null) it.preferredDevice = device }.takeIf { it.state == AudioRecord.STATE_INITIALIZED }
    }.getOrNull()

    private fun listen() {
        val piece = FloatArray(RATE / 50 * channels); val at = AudioTimestamp(); var read = 0L
        val base = if (monotonic) AudioTimestamp.TIMEBASE_MONOTONIC else AudioTimestamp.TIMEBASE_BOOTTIME
        while (on) {
            val n = record.read(piece, 0, piece.size, AudioRecord.READ_BLOCKING) / channels
            if (n <= 0) { if (n < 0) break; continue }
            val ns = if (record.getTimestamp(at, base) == AudioRecord.SUCCESS) at.nanoTime + (read - at.framePosition) * 1_000_000_000L / RATE
            else (if (monotonic) System.nanoTime() else SystemClock.elapsedRealtimeNanos()) - n * 1_000_000_000L / RATE
            read += n
            heard(piece, n, channels, ns)
        }
        runCatching { record.stop() }; record.release()
        if (routed) manager.clearCommunicationDevice()
    }
    fun end() { on = false }
    companion object { const val RATE = 48000 }
}

fun loudest(v: FloatArray, channels: Int, frames: Int): List<Float> = (0 until channels).map { k -> var m = 0f; for (i in 0 until frames) m = max(m, abs(v[i * channels + k])); m }
