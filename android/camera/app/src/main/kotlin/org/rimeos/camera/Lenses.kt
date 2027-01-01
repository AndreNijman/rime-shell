package org.rimeos.camera

import android.graphics.ImageFormat
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraCharacteristics.*
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.util.Range
import android.util.Size
import kotlin.math.abs
import kotlin.math.hypot

/** One lens: the camera to open for it and, where that one is several behind one name, which of them it is. */
class Lens(val open: String, val physical: String?, val zoom: Float, val about: CameraCharacteristics, val whole: CameraCharacteristics) {
    val front = whole[LENS_FACING] == CameraMetadata.LENS_FACING_FRONT
    val turn = about[SENSOR_ORIENTATION] ?: whole[SENSOR_ORIENTATION] ?: 90
    private val can = about[REQUEST_AVAILABLE_CAPABILITIES]?.toSet().orEmpty()
    val manual = (whole[REQUEST_AVAILABLE_CAPABILITIES]?.toSet().orEmpty()).contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR)
    val colours = (whole[REQUEST_AVAILABLE_CAPABILITIES]?.toSet().orEmpty()).contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_POST_PROCESSING)
    val raw: Size? = if (CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_RAW in can && about[SENSOR_INFO_COLOR_FILTER_ARRANGEMENT].let { it != null && it <= CameraMetadata.SENSOR_INFO_COLOR_FILTER_ARRANGEMENT_BGGR })
        about[SCALER_STREAM_CONFIGURATION_MAP]?.getOutputSizes(ImageFormat.RAW_SENSOR)?.maxByOrNull { it.width.toLong() * it.height } else null
    val baseIso = about[SENSOR_INFO_SENSITIVITY_RANGE]?.lower ?: 100
    val mostIso = about[SENSOR_MAX_ANALOG_SENSITIVITY] ?: about[SENSOR_INFO_SENSITIVITY_RANGE]?.upper ?: 1600
    val times: Range<Long> = about[SENSOR_INFO_EXPOSURE_TIME_RANGE] ?: Range(100_000L, 100_000_000L)
    val near = whole[LENS_INFO_MINIMUM_FOCUS_DISTANCE] ?: 0f
    val focuses = near > 0
    val whites = Whites.of(about)
    val focal = about[LENS_INFO_AVAILABLE_FOCAL_LENGTHS]?.firstOrNull() ?: 4f
    val focal35 = focal * 43.27f / (about[SENSOR_INFO_PHYSICAL_SIZE]?.let { hypot(it.width, it.height) } ?: 7f)
    val fnumber = about[LENS_INFO_AVAILABLE_APERTURES]?.firstOrNull() ?: 0f

    /** The live picture beside photos: the sensor's own shape, no finer than a screen shows. */
    fun finder(): Size = sizes().filter { abs(it.width / it.height.toFloat() - 4 / 3f) < 0.02f && it.height <= 1440 }.maxByOrNull { it.height } ?: sizes().filter { it.height <= 1440 }.maxByOrNull { it.width * it.height } ?: Size(640, 480)
    fun sizes(): List<Size> = whole[SCALER_STREAM_CONFIGURATION_MAP]?.getOutputSizes(SurfaceTexture::class.java)?.toList().orEmpty()
    fun films(lines: Int, rate: Int): Boolean {
        val map = whole[SCALER_STREAM_CONFIGURATION_MAP] ?: return false
        val s = Size(lines * 16 / 9, lines)
        return s in sizes() && map.getOutputMinFrameDuration(SurfaceTexture::class.java, s) <= 1_000_000_000L / rate + 200_000 && rates().any { it.upper >= rate }
    }
    /** 4K at 60: some phones do it and don't say so in the list above, a Pixel 10a for one. Only trying tells (Fast.kt). */
    fun mightFast(): Boolean = films(2160, 30) && rates().any { it.upper == 60 }
    fun rates(): List<Range<Int>> = whole[CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES]?.toList().orEmpty()
    /** The best of its slow motions: 240 a second where there is one. */
    val quick: Range<Int>? = whole[SCALER_STREAM_CONFIGURATION_MAP]?.let { m ->
        if (QUICK in m.highSpeedVideoSizes) m.getHighSpeedVideoFpsRangesFor(QUICK).filter { it.lower == it.upper && it.upper >= 120 }.maxByOrNull { it.upper } else null
    }
    override fun toString() = "Lens $open/${physical ?: "-"}${if (front) " front" else ""}: ${"%.2f".format(java.util.Locale.ROOT, zoom)}x, ${focal35.toInt()} mm f/$fnumber, level ${whole[INFO_SUPPORTED_HARDWARE_LEVEL]}, RAW ${raw ?: "none"}, by hand $manual, colours $colours, finder ${finder()}, " +
        "films ${listOf(1080 to 30, 1080 to 60, 2160 to 30, 2160 to 60).filter { (a, b) -> films(a, b) }.joinToString("+") { (a, b) -> "$a/$b" }}, slow ${quick?.upper ?: "none"}"
    companion object { val QUICK = Size(1920, 1080) }
}

class Lenses(manager: CameraManager) {
    val back: List<Lens>
    val front: Lens?
    val most: Float

    init {
        val all = manager.cameraIdList.mapNotNull { id -> runCatching { id to manager.getCameraCharacteristics(id) }.getOrNull() }
            .filter { (_, c) -> c[REQUEST_AVAILABLE_CAPABILITIES]?.contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_BACKWARD_COMPATIBLE) == true }
        front = all.firstOrNull { (_, c) -> c[LENS_FACING] == CameraMetadata.LENS_FACING_FRONT }?.let { (id, c) -> Lens(id, null, 1f, c, c) }
        val behind = all.filter { (_, c) -> c[LENS_FACING] != CameraMetadata.LENS_FACING_FRONT }
        val found = mutableListOf<Lens>()
        behind.firstOrNull()?.let { (id, c) ->
            val reach = c[CONTROL_ZOOM_RATIO_RANGE] ?: Range(1f, 1f)
            val parts = if (c.physicalCameraIds.size > 1) c.physicalCameraIds.mapNotNull { p -> runCatching { p to manager.getCameraCharacteristics(p) }.getOrNull() } else emptyList()
            val main = parts.minByOrNull { (_, p) -> abs(long(p) - long(c)) }
            if (main == null) found += Lens(id, null, 1f, c, c)
            // Two lenses of nearly the same view are one to the finger: the sharper of them.
            for ((p, about) in parts) {
                val z = if (p == main!!.first) 1f else long(about) / long(main.second)
                if (z < reach.lower - 0.05f || z > reach.upper || found.any { abs(it.zoom / z - 1) < 0.15f }) continue
                found += Lens(id, p, if (z < 1) maxOf(z, reach.lower) else z, about, c)
            }
            // Others that are cameras of their own.
            for ((other, about) in behind.drop(1)) { val z = long(about) / long(c); if (z < 0.85f && found.none { it.zoom < 0.95f }) found += Lens(other, null, z, about, about) }
        }
        back = found.sortedBy { it.zoom }
        most = (back.firstOrNull { it.zoom == 1f }?.whole?.get(CONTROL_ZOOM_RATIO_RANGE)?.upper ?: 8f).coerceIn(1f, 10f)
    }
    private fun long(c: CameraCharacteristics) = (c[LENS_INFO_AVAILABLE_FOCAL_LENGTHS]?.firstOrNull() ?: 4f) / (c[SENSOR_INFO_PHYSICAL_SIZE]?.let { hypot(it.width, it.height) } ?: 7f)
    fun of(zoom: Float, front: Boolean): Lens? = if (front && this.front != null) this.front else back.lastOrNull { it.zoom <= zoom + 0.005f } ?: back.firstOrNull() ?: this.front
}
