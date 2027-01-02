package org.rimeos.camera

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class CameraActivity : ComponentActivity() {
    private val m get() = (application as App).model
    private val open = Open()
    private var may by mutableStateOf(false)
    private var refused by mutableStateOf(false)
    private val asks = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { got ->
        may = m.allowed(Manifest.permission.CAMERA)
        refused = !may && !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA) && Manifest.permission.CAMERA in got
        if (got[Manifest.permission.RECORD_AUDIO] == false) m.say("Films will have no sound until the microphone is allowed.")
        if (may) m.appear(this)
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge(SystemBarStyle.dark(0), SystemBarStyle.dark(0))
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (state == null) wanted(intent)
        setContent {
            if (may) Screen(m, open) { what -> if (what == "sound" && !m.allowed(Manifest.permission.RECORD_AUDIO)) asks.launch(arrayOf(Manifest.permission.RECORD_AUDIO)) } else Ask()
            BackHandler(m.filming || open.sheet != "" || open.viewer || open.count > 0 || open.tray != "usual" || open.all) {
                when { open.sheet != "" -> open.sheet = ""; open.viewer -> open.viewer = false; open.all -> if (open.place != "" || open.typed != "") { open.place = ""; open.typed = "" } else open.all = false; open.count > 0 -> open.count = 0; m.filming -> m.stopFilm(); else -> open.tray = "usual" }
            }
        }
    }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); setIntent(i); wanted(i) }

    private fun wanted(i: Intent) {
        m.asked = null
        when (i.action) {
            MediaStore.INTENT_ACTION_VIDEO_CAMERA, MediaStore.ACTION_VIDEO_CAPTURE -> m.go(Mode.Video)
            MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA, MediaStore.ACTION_IMAGE_CAPTURE -> m.go(Mode.Photo)
        }
        if (i.action != MediaStore.ACTION_IMAGE_CAPTURE && i.action != MediaStore.ACTION_VIDEO_CAPTURE) return
        m.asked = { uri -> m.asked = null; answer(i, uri) }
    }
    /** Another app wanted a picture: it gets this one, and ours stays in the album. */
    private fun answer(i: Intent, uri: Uri) {
        @Suppress("DEPRECATION") val to = i.getParcelableExtra<Uri>(MediaStore.EXTRA_OUTPUT)
        val back = Intent().setFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val ok = runCatching {
            if (to != null) contentResolver.openOutputStream(to, "rwt")!!.use { o -> contentResolver.openInputStream(uri)!!.use { it.copyTo(o) } }
            else { back.data = uri; if (i.action == MediaStore.ACTION_IMAGE_CAPTURE) back.putExtra("data", contentResolver.loadThumbnail(uri, android.util.Size(320, 320), null)) }
        }.isSuccess
        setResult(if (ok) Activity.RESULT_OK else Activity.RESULT_CANCELED, back); finish()
    }

    override fun onStart() { super.onStart(); may = m.allowed(Manifest.permission.CAMERA); if (may) m.appear(this) }
    override fun onStop() { super.onStop(); m.leave(this); open.count = 0 }

    override fun onKeyDown(code: Int, e: KeyEvent): Boolean {
        if (code !in SHUTTER || !may || open.viewer) return super.onKeyDown(code, e)
        if (e.repeatCount == 0) pressed(m, open, window.decorView)
        return true
    }
    override fun onKeyUp(code: Int, e: KeyEvent) = if (code in SHUTTER && may && !open.viewer) true else super.onKeyUp(code, e)

    @androidx.compose.runtime.Composable
    private fun Ask() {
        LaunchedEffect(Unit) { if (!refused) asks.launch(arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO)) }
        Column(Modifier.fillMaxSize().background(Paint.page).windowInsetsPadding(WindowInsets.safeDrawing).padding(INSET), Arrangement.Bottom, Alignment.Start) {
            Line("It needs your camera", size = 32.sp, weight = FontWeight.SemiBold)
            Line("And the microphone, for the sound of films. Nothing leaves your phone.", Modifier.padding(top = GAP, bottom = 32.dp), color = Paint.second)
            Pill(if (refused) "Open settings" else "Allow", lit = true) {
                if (refused) startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))) else asks.launch(arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO))
            }
        }
    }
    private companion object { val SHUTTER = setOf(KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN, KeyEvent.KEYCODE_CAMERA, KeyEvent.KEYCODE_HEADSETHOOK) }
}
