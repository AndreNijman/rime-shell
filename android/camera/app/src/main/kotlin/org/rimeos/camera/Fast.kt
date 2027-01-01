package org.rimeos.camera

import android.content.SharedPreferences
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata.*
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.params.OutputConfiguration
import android.hardware.camera2.params.SessionConfiguration
import android.os.Build
import android.util.Range
import android.util.Size
import androidx.core.content.edit
import java.util.Locale

/**
 * 4K at 60 pictures a second. What a phone says about it can't be relied on, so the camera is run that way once and its pictures
 * are counted: with the best steadying first, then the ordinary one, then none but the lens's own. What kept up is remembered
 * until the phone's system changes.
 */
class Fast(private val kept: SharedPreferences) {
    /** One way of doing it, from 0. NONE: no way worked. */
    private val found = mutableMapOf<String, Int>()
    private val tried = mutableMapOf<String, String>()
    private fun name(open: String) = "fast.$open.${Build.DISPLAY}"
    fun way(open: String): Int = synchronized(found) { found.getOrPut(open) { kept.getInt(name(open), UNKNOWN) } }
    fun keep(open: String, way: Int, good: Boolean = true) { synchronized(found) { found[open] = way }; if (good) kept.edit { putInt(name(open), way) } }
    fun tell(open: String, s: String) { synchronized(found) { tried[open] = (tried[open]?.let { "$it, " } ?: "") + s } }
    fun report(): List<String> = synchronized(found) { found.keys.map { o -> "4K at 60, camera $o: ${when (val w = way(o)) { UNKNOWN -> "not tried"; NONE -> "not to be had"; else -> "works, steadied: ${WAYS[w].second}" }}" + (tried[o]?.let { ". Tried: $it" } ?: "") } }

    /** What the phone says, for the report. Android 15 can be asked about all of it together. */
    fun ask(m: CameraManager, l: Lens) {
        val size = Size(3840, 2160)
        val least = l.whole[CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP]?.getOutputMinFrameDuration(SurfaceTexture::class.java, size) ?: 0
        tell(l.open, "the phone's list says %.1f ms a picture".format(Locale.ROOT, least / 1e6))
        if (Build.VERSION.SDK_INT < 35) return
        val s = runCatching {
            if (!m.isCameraDeviceSetupSupported(l.open)) "can't be asked" else {
                val setup = m.getCameraDeviceSetup(l.open)
                WAYS.joinToString(", ") { (mode, name) ->
                    val b = setup.createCaptureRequest(CameraDevice.TEMPLATE_RECORD)
                    b[CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE] = Range(60, 60); b[CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE] = mode
                    val config = SessionConfiguration(SessionConfiguration.SESSION_REGULAR, listOf(OutputConfiguration(size, SurfaceTexture::class.java)))
                    config.sessionParameters = b.build()
                    "$name ${if (setup.isSessionConfigurationSupported(config)) "yes" else "no"}"
                }
            }
        }.getOrElse { "${it.javaClass.simpleName} ${it.message}" }
        tell(l.open, "Android says: $s")
    }

    companion object {
        const val UNKNOWN = -1; const val NONE = 99
        val WAYS = listOf(CONTROL_VIDEO_STABILIZATION_MODE_PREVIEW_STABILIZATION to "best", CONTROL_VIDEO_STABILIZATION_MODE_ON to "ordinary", CONTROL_VIDEO_STABILIZATION_MODE_OFF to "by the lens only")
        /** Enough of them: 60 a second is rarely 60.0. */
        fun enough(pictures: Int, ns: Long) = pictures * 1e9 / ns >= 57
    }
}
