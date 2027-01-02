package org.rimeos.camera

import android.Manifest
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.RectF
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.util.Log
import androidx.exifinterface.media.ExifInterface
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.FixMethodOrder
import org.junit.Rule
import org.junit.Test
import org.junit.rules.Timeout
import org.junit.runner.RunWith
import org.junit.runners.MethodSorters
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.math.roundToInt
import kotlin.math.sin

/** The whole app, by touch, as somebody would use it. Pictures of every screen are kept for people to look at. */
@RunWith(AndroidJUnit4::class)
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class CameraTest {
    @get:Rule val limit: Timeout = Timeout.seconds(240)
    @get:Rule val may: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO)
    private val instrument = InstrumentationRegistry.getInstrumentation()
    private val app = instrument.targetContext.applicationContext as App
    private val m get() = app.model
    private val d = UiDevice.getInstance(instrument)
    private val pictures = File(instrument.targetContext.getExternalFilesDir(null), "screens").apply { mkdirs() }

    @Before fun begin() {
        until(5_000) { !m.now.ready }
        app.startActivity(Intent(app, CameraActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
        val ready = until(60_000) { m.now.ready }
        if (!ready) d.takeScreenshot(File(pictures, "not-ready.png"))
        assertTrue("the camera starts: ${m.error}", ready)
        main { m.go(Mode.Photo); m.chooseLook(""); m.zoomTo(1f); m.chooseShape("4:3") }
    }
    private fun main(f: () -> Unit) = instrument.runOnMainSync(f)
    private fun until(ms: Long, f: () -> Boolean): Boolean { val end = System.currentTimeMillis() + ms; while (System.currentTimeMillis() < end) { if (f()) return true; Thread.sleep(50) }; return f() }
    private fun shot(name: String) { Thread.sleep(700); d.takeScreenshot(File(pictures, "$name.png")) }
    /** On a machine this slow the copy of the screen's names that is kept for tests can stay an old one. */
    private fun named(name: String): UiObject2 = d.wait(Until.findObject(By.desc(name)), 8000) ?: run {
        if (android.os.Build.VERSION.SDK_INT >= 34) instrument.uiAutomation.clearCache()
        d.wait(Until.findObject(By.desc(name)), 8000)
    } ?: run { shot("missing-${name.filter(Char::isLetter)}"); throw AssertionError("there is no \"$name\" on the screen") }
    private fun tap(name: String) { named(name).click(); Thread.sleep(300) }
    private fun sees(text: String) = assertNotNull("\"$text\" is on the screen", d.wait(Until.findObject(By.text(text)), 8000))

    @Test fun a_everyScreen() {
        assertEquals("", m.error)
        shot("01-photo"); for (mode in listOf("Night", "Long", "Pro", "Video")) { tap(mode); assertTrue(until(20_000) { m.now.ready }); Thread.sleep(1500); shot("02-${mode.lowercase()}") }
        tap("Photo"); tap("Shape, 4:3"); tap("1:1"); shot("03-shape"); tap("4:3"); tap("Shape, 4:3")
        tap("Settings"); sees("Camera"); shot("04-settings"); tap("Done")
        val report = m.report(); File(pictures, "report.txt").writeText(report)
        assertTrue(report, report.contains("Graphics: ") && !report.contains("not started") && report.contains("Lens ") && !report.contains("noise stays in"))
        assertTrue("its pictures take ${m.now}", m.now.ready)
    }

    @Test fun b_aPhotoIsTakenAndSeen() {
        val before = m.taken.size
        main { m.chooseLook(m.looks.first { it.id != "" }.id) }; named("Take a photo"); Thread.sleep(3000); shot("05-look"); val card = RectF(m.card)
        // It counts from under the status bar, a screenshot from above it.
        card.offset(0f, app.resources.run { getDimension(getIdentifier("status_bar_height", "dimen", "android")) })
        tap("Take a photo")
        assertTrue("a photo is there", until(60_000) { m.taken.size > before })
        val t = m.taken.first(); val bytes = app.contentResolver.openInputStream(t.uri)!!.use { it.readBytes() }
        File(pictures, "06-photo.jpg").writeBytes(bytes)
        val b = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        assertTrue("it stands: ${b.width} x ${b.height}", b.height > b.width); assertEquals(4 / 3f, b.height / b.width.toFloat(), 0.01f)
        // The live picture is the way the photo is, and not its mirror image.
        val seen = card.let { r -> Bitmap.createBitmap(BitmapFactory.decodeFile(File(pictures, "05-look.png").path), r.left.toInt(), r.top.toInt(), r.width().toInt(), r.height().toInt()) }
        File(pictures, "05-card.png").outputStream().use { seen.compress(Bitmap.CompressFormat.PNG, 100, it) }
        val as0 = alike(seen, b) { x, y -> x to y }; val others = listOf(alike(seen, b) { x, y -> x to 31 - y }, alike(seen, b) { x, y -> 23 - x to y }, alike(seen, b) { x, y -> 23 - x to 31 - y })
        assertTrue("the live picture is the right way up: $as0, turned over $others, $card", as0 > 0.5 && others.all { it < as0 - 0.2 })
        tap("The last picture"); sees("Edit"); shot("06-viewer"); d.pressBack()
        assertTrue(until(20_000) { m.now.ready })
    }

    /** How much two pictures have in common, 1 being all, once the second is turned over as said. */
    private fun alike(a: Bitmap, b: Bitmap, at: (Int, Int) -> Pair<Int, Int>): Double {
        fun greys(p: Bitmap) =
            // Halved first, so that fine patterns don't decide.
            generateSequence(p) { if (it.width >= 48) Bitmap.createScaledBitmap(it, it.width / 2, it.height / 2, true) else null }.last().let { Bitmap.createScaledBitmap(it, 24, 32, true) }.let { s -> Array(32) { y -> DoubleArray(24) { x -> s.getPixel(x, y).let { c -> ((c shr 16 and 255) + 2 * (c shr 8 and 255) + (c and 255)) / 4.0 } } } }
        val p = greys(a); val q = greys(b); val u = mutableListOf<Double>(); val v = mutableListOf<Double>()
        for (y in 2 until 30) for (x in 2 until 22) { u += p[y][x]; val (i, j) = at(x, y); v += q[j][i] }
        val mu = u.average(); val mv = v.average()
        return u.indices.sumOf { (u[it] - mu) * (v[it] - mv) } / kotlin.math.sqrt(u.sumOf { (it - mu) * (it - mu) } * v.sumOf { (it - mv) * (it - mv) })
    }

    @Test fun b_theLampComesAndGoes() {
        assumeTrue("there is a lamp", m.flash())
        tap("Flash, off"); tap("Flash, auto"); named("Flash, on")
        val before = m.taken.size; tap("Take a photo")
        assertTrue("a photo is there: ${m.notice}", until(60_000) { m.taken.size > before })
        val how = m.sensor.flashed; File(pictures, "flash.txt").writeText(how)
        assertTrue("it was the lamp: $how", how.startsWith("the lamp"))
        assertTrue("the camera goes on", until(10_000) { m.now.ready })
        tap("Flash, on"); named("Flash, off")
    }

    @Test fun c_aSquareIsSquare() {
        main { m.chooseShape("1:1") }; val before = m.taken.size; tap("Take a photo")
        assertTrue(until(60_000) { m.taken.size > before }); val t = m.taken.first(); assertEquals(t.w, t.h)
    }

    @Test fun d_aFilmHasPicturesAndSound() {
        tap("Video"); assertTrue(until(20_000) { m.now.ready }); Thread.sleep(1500)
        val before = m.taken.size
        tap("Start filming"); assertTrue("it films: ${m.notice}", until(15_000) { m.filmed > 1 }); shot("07-filming"); assertTrue(until(20_000) { m.filmed > 4 }); tap("Stop filming")
        assertTrue("it is saved: ${m.notice}", until(30_000) { m.taken.size > before && !m.filming })
        val t = m.taken.first(); assertTrue(t.film)
        MediaMetadataRetriever().use { r ->
            r.setDataSource(app, t.uri)
            fun v(k: Int) = r.extractMetadata(k)!!.toInt()
            Log.i("CameraTest", "film: ${v(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)} x ${v(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)}, turned ${v(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)}, ${v(MediaMetadataRetriever.METADATA_KEY_DURATION)} ms, ${v(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)} pictures")
            r.getFrameAtTime(2_000_000)!!.let { b -> File(pictures, "08-film.png").outputStream().use { b.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }; assertTrue("it stands", b.height > b.width) }
            assertEquals(90, v(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)); assertTrue(v(MediaMetadataRetriever.METADATA_KEY_DURATION) > 3500); // Without a graphics chip a virtual phone draws one or two a second.
            assertTrue(v(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT) >= 4)
        }
        val pictures = MediaMetadataRetriever().use { r -> r.setDataSource(app, t.uri); r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)!!.toInt() }
        val x = MediaExtractor(); x.setDataSource(app, t.uri, null)
        val kinds = (0 until x.trackCount).map { x.getTrackFormat(it) }
        assertEquals(setOf("video", "audio"), kinds.map { it.getString(MediaFormat.KEY_MIME)!!.substringBefore('/') }.toSet())
        // Sound and pictures end together.
        // (the last picture lasts as long as one does: long, in a virtual phone).
        val ends = kinds.map { it.getLong(MediaFormat.KEY_DURATION) / 1e6 }; assertEquals("$ends", ends[0], ends[1], maxOf(0.25, 2.0 * ends.max() / pictures)); x.release()
        val text = app.contentResolver.openInputStream(t.uri)!!.use { String(it.readBytes(), Charsets.ISO_8859_1) }
        assertTrue("its notes are in it", text.contains("com.rime.noise") && text.contains("\"live\""))
    }

    /** What a phone that gives raw does, with a burst worked out here: a lit ball and stripes behind it, a little further each frame. */
    @Test fun d_aFilmThatGetsNoPicturesStartsAgain() {
        tap("Video"); assertTrue(until(20_000) { m.now.ready }); Thread.sleep(1500)
        val before = m.taken.size
        // As on a phone whose graphics won't draw for one encoder, and whose next one gets nothing.
        Film.refuse = 2; Film.mute = 3
        try {
            tap("Start filming"); Thread.sleep(2000); assertEquals("nothing is kept, so the clock stands still", 0.0, m.filmed, 0.0)
            assertTrue("it says so: ${m.notice}", until(15_000) { m.notice.startsWith("No pictures came") })
            assertTrue("and films after all: ${m.notice}", until(30_000) { m.filmed > 2 }); tap("Stop filming")
            assertTrue("it is saved: ${m.notice}", until(30_000) { m.taken.size > before && !m.filming })
            MediaMetadataRetriever().use { r -> r.setDataSource(app, m.taken.first().uri); assertTrue(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)!!.toLong() > 1000) }
            assertEquals("one film, and no empty one", before + 1, m.taken.size)
            // No way at all: it ends, and says so.
            Film.mute = Film.WAYS.size
            tap("Start filming"); assertTrue("it ends: ${m.notice}", until(25_000) { !m.filming && m.notice.startsWith("This phone's encoder") }); assertEquals(before + 1, m.taken.size)
        } finally { Film.refuse = 0; Film.mute = 0 }
    }

    @Test fun d_aFilmStraightFromTheCameraGetsItsLook() {
        tap("Video"); assertTrue(until(20_000) { m.now.ready }); Thread.sleep(1500)
        val before = m.taken.size
        main { m.chooseShape("1:1"); m.chooseLook(m.looks.first { it.name == "Ink" }.id) }
        Film.through = true
        try {
            tap("Start filming"); assertTrue("it films: ${m.notice}", until(20_000) { m.filmed > 3 }); tap("Stop filming")
            assertTrue("it is saved: ${m.notice}", until(30_000) { m.taken.size > before && !m.filming })
            val first = m.taken.first()
            assertTrue("the look goes on: ${m.notice}", until(60_000) { m.taken.first().let { it.film && it.uri != first.uri && it.w == it.h } })
            assertEquals("one film and not two", before + 1, m.taken.size); assertEquals("under its own name", first.name, m.taken.first().name)
            MediaMetadataRetriever().use { r ->
                r.setDataSource(app, m.taken.first().uri)
                assertEquals("90", r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION))
                val b = r.getFrameAtTime(1_000_000)!!; File(pictures, "09-straight.png").outputStream().use { b.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
                val s = Bitmap.createScaledBitmap(b, 32, 32, true); var colour = 0; var light = 0
                for (y in 0 until 32) for (x in 0 until 32) { val v = s.getPixel(x, y); val k = intArrayOf(v shr 16 and 255, v shr 8 and 255, v and 255); colour += k.max() - k.min(); light += k[1] }
                assertTrue("it is black and white: ${colour / 1024}", colour / 1024 < 8); assertTrue("and not all black", light / 1024 > 15)
            }
        } finally { Film.through = false; main { m.chooseLook(""); m.chooseShape("16:9") } }
    }

    @Test fun e_rawFramesBecomeAPhoto() {
        val w = 2048; val h = 1536; val name = "test"; val dir = File(Jobs.folder(app), name).apply { mkdirs() }; val rnd = java.util.Random(3)
        for (f in 0 until 6) {
            val b = ByteBuffer.allocate(w * h * 2).order(ByteOrder.LITTLE_ENDIAN)
            for (y in 0 until h) for (x in 0 until w) {
                val px = x + f * 1.3; val py = y + f * 0.7
                val green = if ((x + y) % 2 == 1) 1.0 else if (y % 2 == 0) 0.55 else 0.6
                val light = (0.10 + 0.05 * sin(px / 9) + 0.05 * sin(py / 23) + if ((px - 1000) * (px - 1000) + (py - 700) * (py - 700) < 90_000) 0.3 else 0.0) * green
                b.putShort((64 + 960 * light + rnd.nextGaussian() * (2 + 20 * light)).roundToInt().coerceIn(0, 1023).toShort())
            }
            File(dir, "%02d.raw".format(f)).writeBytes(b.array())
        }
        File(dir, "job.json").writeText(JSONObject().put("name", name).put("raw", "merged").put("scale", 1.0).toString())
        File(dir, "burst.json").writeText(JSONObject().put("version", 1).put("width", w).put("height", h).put("stride", w * 2).put("format", "raw16").put("cfa", "RGGB").put("white", 1023).put("black", JSONArray(listOf(64, 64, 64, 64)))
            .put("wb", JSONArray(listOf(1.8, 1.0, 1.66))).put("ccm", JSONArray(listOf(1, 0, 0, 0, 1, 0, 0, 0, 1))).put("rotate", 90).put("mode", "photo").put("lens", JSONObject().put("make", "Rime").put("model", "Test").put("base_iso", 50)).put("taken_ms", System.currentTimeMillis()).put("zone_minutes", 480)
            .put("frames", JSONArray((0 until 6).map { JSONObject().put("file", "%02d.raw".format(it)).put("exposure_us", 10000).put("gain", 2) })).toString())
        main { Maker.start(app) }
        assertTrue("the photo is made: ${m.notice}", until(120_000) { m.taken.any { it.name == "test.jpg" } })
        val t = m.taken.first { it.name == "test.jpg" }
        assertEquals(h, t.w); assertEquals(w, t.h)
        app.contentResolver.openInputStream(t.uri)!!.use { assertEquals("Test", ExifInterface(it).getAttribute(ExifInterface.TAG_MODEL)) }
        File(pictures, "09-raw.jpg").outputStream().use { o -> app.contentResolver.openInputStream(t.uri)!!.use { it.copyTo(o) } }
        assertFalse("the burst is gone", dir.exists())
        main { m.drop(t) }; assertTrue(until(10_000) { m.taken.none { it.name == "test.jpg" } })
    }

    @Test fun f_aLookFromAFileIsThere() {
        val f = File(app.cacheDir, "Warm_Evening.cube")
        f.writeText("TITLE \"x\"\nLUT_3D_SIZE 2\n" + (0..7).joinToString("\n") { "${(it and 1)} ${(it shr 1 and 1) * 0.8} ${(it shr 2) * 0.5}" } + "\n")
        main { m.addLooks(Uri.fromFile(f)) }
        assertTrue("it is added: ${m.notice}", until(15_000) { m.looks.any { it.name == "Warm Evening" && it.own } }); Thread.sleep(1500); shot("10-own-look")
        main { m.removeLook(m.looks.first { it.own }.id) }; assertTrue(until(10_000) { m.looks.none { it.own } })
    }

    /** A whole collection in one file, as people buy them: it comes in by its packs, and each look is found in a few taps. */
    @Test fun f_aCollectionIsBrowsed() {
        val kinds = mapOf("Warm" to "1.1 1.0 0.7", "Cool" to "0.8 1.0 1.25", "Plain" to "1 1 1"); val f = File(app.cacheDir, "Collection.zip")
        ZipOutputStream(f.outputStream().buffered()).use { z ->
            for ((q, pack) in listOf("Grand Film", "Grand Night", "Grand Sea", "Coast").withIndex()) for (i in 1..12) {
                z.putNextEntry(ZipEntry("$pack/$pack $i.cube")); val k = kinds.values.toList()[i % 3].split(' ').map { it.toFloat() }; val n = 9
                val t = StringBuilder("LUT_3D_SIZE $n\n"); for (b in 0 until n) for (g in 0 until n) for (r in 0 until n) {
                    fun v(x: Int, m: Float) = (Math.pow(x / 8.0, 0.7 + i * 0.03 + q * 0.007) * m).coerceIn(0.0, 1.0)
                    t.append("%.5f %.5f %.5f\n".format(java.util.Locale.ROOT, v(r, k[0]), v(g, k[1]), v(b, k[2])))
                }
                z.write(t.toString().toByteArray()); z.closeEntry()
            }
        }
        try {
            val began = System.currentTimeMillis(); main { m.addLooks(Uri.fromFile(f)) }
            assertTrue("they are added: ${m.notice}", until(120_000) { m.looks.count { it.own } == 48 }); Log.i("CameraTest", "48 looks added in ${System.currentTimeMillis() - began} ms")
            assertTrue("and sorted by what they do", until(60_000) { m.kinds.size >= 64 }); Log.i("CameraTest", "and sorted in ${System.currentTimeMillis() - began} ms"); main { m.chooseLook("") }
            tap("All looks"); named("Search looks"); Thread.sleep(4000); shot("12-catalogue")
            assertTrue("warm ones are found as warm", places(m.looks, m.liked, m.recent, m.kinds).first { it.name == "Warm" }.looks.any { it.pack == "Coast" })
            // Further down, as a thumb would.
            fun up() { d.swipe(500, d.displayHeight - 300, 500, (m.card.bottom + 250).toInt(), 20); Thread.sleep(1500) }
            up(); shot("12-catalogue-packs"); up()
            tap("Grand Film, 12 looks"); named("Back to all looks"); Thread.sleep(3000)
            assertEquals("2 comes before 10", (1..12).map { "Grand Film $it" }, m.looks.filter { it.pack == "Grand Film" }.map { it.name }); tap("Look Grand Film 4"); assertTrue(until(5000) { m.look != "" }); Thread.sleep(1500); shot("12-catalogue-pack")
            tap("Back to all looks"); named("Search looks"); tap("Search looks"); Thread.sleep(3000); d.executeShellCommand("input text coast%s12"); named("Look Coast 12"); Thread.sleep(3000); shot("12-catalogue-search")
            tap("Look Coast 12"); tap("Done"); named("Take a photo"); assertTrue(m.looks.first { it.id == m.look }.pack == "Coast"); Thread.sleep(3000); shot("12-row")
        } finally { main { for (p in listOf("Grand Film", "Grand Night", "Grand Sea", "Coast")) m.removePack(p) }; until(20_000) { m.looks.none { it.own } }; f.delete() }
    }

    @Test fun f_looksFromDarkroomAreThere() {
        // StandIn answers for Darkroom, behind the permission only apps with the same key have.
        assertTrue("they come by themselves: ${m.looks.map { it.name }}", until(20_000) { listOf("Mine Rain", "Dusk").all { n -> m.looks.any { it.name == n } } })
        main { m.chooseLook(m.looks.first { it.name == "Mine Rain" }.id) }; Thread.sleep(2000); shot("10-darkroom-look"); main { m.chooseLook("") }
    }

    @Test fun g_theOtherSideAndTheZoom() {
        if (m.lenses.front != null) { tap("Use the front camera"); assertTrue(until(20_000) { m.front && m.now.ready }); Thread.sleep(3000); shot("11-front"); theScreenIsItsFlash(); tap("Use the back camera"); assertTrue(until(20_000) { m.now.ready }) }
        if (m.stops.contains(2f)) { tap("Zoom 2"); Thread.sleep(1500); assertEquals(2f, m.zoom, 0.01f); shot("12-zoom") } else Log.i("CameraTest", "no zoom here: ${m.stops}, ${m.lenses.most}")
    }

    private fun theScreenIsItsFlash() {
        tap("Flash, off"); named("Flash, auto"); tap("Flash, auto"); named("Flash, on"); shot("13-flash")
        m.sensor.lampless = true
        val before = m.taken.size
        named("Take a photo").click()
        assertTrue("the screen lights up", until(8000) { m.glow })
        assertTrue("a photo is there", until(60_000) { m.taken.size > before })
        assertTrue("and the screen is itself again", until(8000) { !m.glow && m.now.ready })
        m.sensor.lampless = false
        tap("Flash, on"); named("Flash, off")
    }
}
