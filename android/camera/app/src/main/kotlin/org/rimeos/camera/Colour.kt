package org.rimeos.camera

import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraCharacteristics.*
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.params.ColorSpaceTransform
import android.hardware.camera2.params.RggbChannelVector
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.pow

/** From a light's kelvins to the gains that make it white on this sensor, by the matrices its maker measured. */
class Whites(private val warm: FloatArray, private val warmAt: Double, private val cold: FloatArray, private val coldAt: Double) {
    /** Red and blue, green being 1. */
    fun at(kelvin: Double): Pair<Float, Float> {
        val k = if (warmAt == coldAt) 0.0 else ((1 / warmAt - 1 / kelvin) / (1 / warmAt - 1 / coldAt)).coerceIn(0.0, 1.0)
        val (x, y) = daylight(kelvin)
        val light = doubleArrayOf(x / y, 1.0, (1 - x - y) / y)
        val seen = DoubleArray(3) { r -> (0..2).sumOf { c -> (warm[r * 3 + c] * (1 - k) + cold[r * 3 + c] * k) * light[c] } }
        return (seen[1] / max(seen[0], 1e-3)).toFloat().coerceIn(0.4f, 8f) to (seen[1] / max(seen[2], 1e-3)).toFloat().coerceIn(0.4f, 8f)
    }
    /** The kelvins whose gains are the nearest to these. */
    fun of(red: Float, blue: Float): Double = (2000..10000 step 50).minBy { val (r, b) = at(it.toDouble()); abs(r / b - red / blue) }.toDouble()

    companion object {
        /** Where a light of so many kelvins lies: a glowing thing up to 4000, the sky's own line from there. */
        fun daylight(t: Double): Pair<Double, Double> {
            if (t >= 4000) {
                val x = if (t <= 7000) -4.6070e9 / t.pow(3) + 2.9678e6 / t.pow(2) + 0.09911e3 / t + 0.244063 else -2.0064e9 / t.pow(3) + 1.9018e6 / t.pow(2) + 0.24748e3 / t + 0.237040
                return x to -3.0 * x * x + 2.870 * x - 0.275
            }
            val x = -0.2661239e9 / t.pow(3) - 0.2343589e6 / t.pow(2) + 0.8776956e3 / t + 0.179910
            return x to if (t <= 2222) -1.1063814 * x.pow(3) - 1.34811020 * x * x + 2.18555832 * x - 0.20219683 else -0.9549476 * x.pow(3) - 1.37418593 * x * x + 2.09137015 * x - 0.16748867
        }
        private fun kelvins(light: Int?) = when (light) {
            CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_STANDARD_A, CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_TUNGSTEN -> 2856.0
            CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_D50 -> 5003.0
            CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_D55 -> 5503.0
            CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_D75 -> 7504.0
            CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_FLUORESCENT, CameraMetadata.SENSOR_REFERENCE_ILLUMINANT1_COOL_WHITE_FLUORESCENT -> 4230.0
            else -> 6504.0
        }
        fun of(c: CameraCharacteristics): Whites? {
            val one = c[SENSOR_COLOR_TRANSFORM1]?.floats() ?: return null
            val two = c[SENSOR_COLOR_TRANSFORM2]?.floats()
            val a = kelvins(c[SENSOR_REFERENCE_ILLUMINANT1]); val b = if (two == null) a else kelvins(c[SENSOR_REFERENCE_ILLUMINANT2]?.toInt())
            return if (a <= b) Whites(one, a, two ?: one, b) else Whites(two!!, b, one, a)
        }
    }
}

fun ColorSpaceTransform.floats() = FloatArray(9) { getElement(it % 3, it / 3).toFloat() }
fun gains(red: Float, blue: Float) = RggbChannelVector(red, 1f, 1f, blue)
