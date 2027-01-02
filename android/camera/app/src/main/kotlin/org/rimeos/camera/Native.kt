package org.rimeos.camera

import android.graphics.Bitmap

/** What is shared with Rime's own Camera app: cpp/jni.cpp says what each does. */
object Native {
    init { System.loadLibrary("rimecamera") }

    external fun develop(args: Array<String>): String
    external fun looks(): Array<String>
    /** What a look is like: bits, as Kind has them. */
    external fun kinds(look: String): Int
    external fun tidy(text: ByteArray, log: Boolean): ByteArray
    external fun dress(bitmap: Bitmap, look: String, strength: Float)

    external fun context(display: Long, surface: Long): Boolean
    external fun glass(): Long
    external fun lacks(glass: Long): String
    external fun glassEnd(glass: Long)
    external fun forget(glass: Long)
    external fun picture(glass: Long, texture: Int, place: FloatArray, w: Int, h: Int, strength: Float)
    external fun look(glass: Long, id: String)
    external fun noise(glass: Long): FloatArray
    external fun show(glass: Long, framebuffer: Int, how: FloatArray)
    external fun read(glass: Long, how: FloatArray, bitmap: Bitmap)

    external fun ears(channels: Int): Long
    external fun earsEnd(ears: Long)
    external fun earsBegin(ears: Long, ns: Long)
    external fun heard(ears: Long, samples: FloatArray, frames: Int, ns: Long): FloatArray
    external fun silence(ears: Long, until: Long): FloatArray
    external fun match(ears: Long, which: Int, samples: FloatArray, frames: Int, channels: Int, ns: Long): Double
}
