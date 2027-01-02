package org.rimeos.camera

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.exifinterface.media.ExifInterface
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.File
import kotlin.concurrent.thread
import kotlin.math.roundToInt

/** Makes photos of the bursts that wait, one after the other. What it was stopped in the middle of it begins again. */
class Maker : Service() {
    private var busy = false
    private var again = false

    // Held by the camera while it is on the screen, which gives this the quick processors as well.
    override fun onBind(intent: Intent?): IBinder = android.os.Binder()

    override fun onStartCommand(intent: Intent?, flags: Int, id: Int): Int {
        getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("photos", getString(R.string.photos), NotificationManager.IMPORTANCE_LOW))
        val note = Notification.Builder(this, "photos").setSmallIcon(R.drawable.note).setContentTitle(getString(R.string.making)).setOngoing(true).build()
        try { if (Build.VERSION.SDK_INT >= 34) startForeground(1, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE) else startForeground(1, note) } catch (e: Exception) { Trouble.note("in the background", e) }
        synchronized(this) { again = true; if (!busy) { busy = true; thread(name = "maker") { work() } } }
        return START_NOT_STICKY
    }
    // A short service has three minutes; what is left is made when the camera is opened again.
    override fun onTimeout(startId: Int) { stopSelf(); android.os.Process.killProcess(android.os.Process.myPid()) }

    private fun work() {
        runCatching { android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_FOREGROUND) }      // and its helpers, which take after it
        val awake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "RimeCamera:making")
        awake.acquire(10 * 60_000L)
        while (true) {
            synchronized(this) { again = false }
            for (dir in Jobs.waiting(this)) make(dir)
            if (synchronized(this) { if (again) false else { busy = false; true } }) break
        }
        awake.release()
        stopSelf()
    }

    private fun make(dir: File) {
        val job = runCatching { JSONObject(File(dir, "job.json").readText()) }.getOrElse { dir.deleteRecursively(); return }
        val name = job.getString("name"); val raw = job.optString("raw")
        // One that stopped the maker twice won't work the third time either.
        val tried = File(dir, "tried"); val times = if (tried.exists()) tried.length() else 0
        if (times >= 2) { dir.deleteRecursively(); tell(name, null, "A photo couldn't be made."); return }
        tried.appendText("x")
        val jpeg = File(dir, "photo.jpg"); val dng = File(dir, "photo.dng")
        try {
            val args = mutableListOf(dir.path, "--photo", jpeg.path, "--quality", "95", "--scale", job.optDouble("scale", 1.0).toString())
            if (raw != "") { args += if (raw == "sensor") "--raw" else "--dng"; args += dng.path }
            val said = Native.develop(args.toTypedArray())
            Log.i(TAG, said)
            val uri = Album.save(this, jpeg, "$name.jpg", "image/jpeg")
            if (raw != "") Album.save(this, dng, "$name.dng", "image/x-adobe-dng")
            dir.deleteRecursively()
            tell(name, uri.toString(), null)
        } catch (e: Exception) {
            Trouble.note("no photo", e)
            dir.deleteRecursively()
            tell(name, null, "The photo couldn't be made: " + e.message + ".")
        }
    }
    private fun tell(name: String, uri: String?, why: String?) = sendBroadcast(Intent(MADE).setPackage(packageName).putExtra("name", name).putExtra("uri", uri).putExtra("why", why))

    companion object {
        const val MADE = "org.rimeos.camera.MADE"
        private const val TAG = "RimeCamera"
        private val hold = object : android.content.ServiceConnection {
            override fun onServiceConnected(n: android.content.ComponentName?, b: IBinder?) = Unit
            override fun onServiceDisconnected(n: android.content.ComponentName?) = Unit
        }
        private var holding = false
        /** While photos are being made and the camera is on the screen. On the main thread. */
        fun hurry(c: Context, on: Boolean) {
            if (on == holding) return
            holding = on
            if (on) runCatching { c.bindService(Intent(c, Maker::class.java), hold, Context.BIND_AUTO_CREATE or Context.BIND_IMPORTANT) }.onFailure { Trouble.note("the maker isn't hurried", it) }
            else runCatching { c.unbindService(hold) }
        }
        fun start(c: Context) { runCatching { c.startForegroundService(Intent(c, Maker::class.java)) }.onFailure { Trouble.note("the maker starts later", it) } }

        /** A photo that the phone's own camera made, where there is no raw: its shape and its look. */
        fun dress(c: Context, name: String, jpeg: ByteArray, w: Wish): android.net.Uri {
            val long = ratio(w.shape)
            if (w.look == "" && kotlin.math.abs(long - 4 / 3f) < 0.02f) return Album.save(c, "$name.jpg", "image/jpeg") { it.write(jpeg) }
            val from = ExifInterface(ByteArrayInputStream(jpeg))
            val turn = from.rotationDegrees
            var b = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: throw java.io.IOException("the camera's photo can't be read")
            val have = maxOf(b.width, b.height) / minOf(b.width, b.height).toFloat(); val lying = b.width >= b.height
            val longSide = if (long >= have) maxOf(b.width, b.height) else (minOf(b.width, b.height) * long).roundToInt()
            val short = if (long >= have) (maxOf(b.width, b.height) / long).roundToInt() else minOf(b.width, b.height)
            val cw = if (lying) longSide else short; val ch = if (lying) short else longSide
            b = Bitmap.createBitmap(b, (b.width - cw) / 2, (b.height - ch) / 2, cw, ch, if (turn != 0) Matrix().apply { postRotate(turn.toFloat()) } else null, true)
            if (b.config != Bitmap.Config.ARGB_8888 || !b.isMutable) b = b.copy(Bitmap.Config.ARGB_8888, true)
            if (w.look != "") Native.dress(b, w.look, w.strength)
            val file = File(c.cacheDir, "$name.jpg")
            file.outputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 96, it) }
            ExifInterface(file).apply {
                for (t in listOf(ExifInterface.TAG_MAKE, ExifInterface.TAG_MODEL, ExifInterface.TAG_DATETIME_ORIGINAL, ExifInterface.TAG_DATETIME, ExifInterface.TAG_OFFSET_TIME, ExifInterface.TAG_OFFSET_TIME_ORIGINAL, ExifInterface.TAG_EXPOSURE_TIME, ExifInterface.TAG_F_NUMBER, ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY, ExifInterface.TAG_FOCAL_LENGTH, ExifInterface.TAG_FOCAL_LENGTH_IN_35MM_FILM))
                    from.getAttribute(t)?.let { setAttribute(t, it) }
                setAttribute(ExifInterface.TAG_SOFTWARE, "Rime Camera"); saveAttributes()
            }
            return Album.save(c, file, "$name.jpg", "image/jpeg").also { file.delete() }
        }
    }
}
