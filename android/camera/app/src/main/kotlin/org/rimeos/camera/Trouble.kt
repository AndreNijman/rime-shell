package org.rimeos.camera

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.SystemClock
import android.util.Log

/** What went wrong since the app started, and what this phone's cameras and graphics are, as text somebody can copy for whoever mends it. */
object Trouble {
    private val kept = ArrayDeque<String>()
    @Volatile var graphics = ""
    /** The last one, said exactly. */
    @Volatile var last = ""; private set

    fun note(what: String, e: Throwable? = null) {
        Log.w("RimeCamera", what, e)
        // Each cause once, with where in this app it was.
        val why = generateSequence(e) { it.cause }.take(4).joinToString("; ") { t ->
            val at = t.stackTrace.firstOrNull { it.className.startsWith("org.rimeos") }
            "${t.javaClass.simpleName}: ${t.message ?: "no reason given"}" + if (at != null) " (${at.fileName}:${at.lineNumber})" else ""
        }
        val s = if (why == "") what else "$what: $why"
        last = s
        synchronized(kept) { if (kept.lastOrNull()?.endsWith(s) != true) { kept += "${SystemClock.elapsedRealtime() / 1000} s  $s"; while (kept.size > 30) kept.removeFirst() } }
    }

    fun report(c: Context, lenses: Lenses, state: String): String = buildString {
        val p = c.packageManager.getPackageInfo(c.packageName, 0)
        appendLine("Camera ${p.versionName} (${p.longVersionCode}), ${Build.MANUFACTURER} ${Build.MODEL} (${Build.DEVICE}), Android ${Build.VERSION.RELEASE}, ${Build.DISPLAY}")
        appendLine("Graphics: ${graphics.ifEmpty { "not started" }}")
        for (l in lenses.back + listOfNotNull(lenses.front)) appendLine(l.toString())
        appendLine("Now: $state")
        synchronized(kept) { if (kept.isEmpty()) append("Nothing went wrong.") else { appendLine("What went wrong, at seconds since the phone started (now ${SystemClock.elapsedRealtime() / 1000}):"); append(kept.joinToString("\n")) } }
    }
    fun copy(c: Context, text: String) = c.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Camera", text))
}
