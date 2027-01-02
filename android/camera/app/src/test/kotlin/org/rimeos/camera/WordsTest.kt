package org.rimeos.camera

import org.junit.Assert.*
import org.junit.Test
import java.nio.ByteBuffer
import java.time.LocalDate
import java.time.LocalDateTime

class WordsTest {
    @Test fun numbersAreSaidAsPhotographersDo() {
        assertEquals("+0.7", ev(2 / 3.0)); assertEquals("−1", ev(-1.0)); assertEquals("0", ev(0.01))
        assertEquals("1/125", shutter(8000.0)); assertEquals("0.5 s", shutter(5e5)); assertEquals("5600 K", kelvin(5610.0))
        assertEquals(".5", zoom(0.5f)); assertEquals("1", zoom(1f)); assertEquals("2.4", zoom(2.4f))
        assertEquals("1:02:05", time(3725.0)); assertEquals("0:07", time(7.9))
    }
    @Test fun zoomsAreWhatTheLensesGive() {
        assertEquals(listOf(0.5f, 1f, 2f, 5f), stops(listOf(0.5f, 1f))); assertEquals(listOf(0.5f, 1f, 2f, 5f), stops(listOf(0.5f, 1f, 5f))); assertEquals(1, stop(listOf(0.5f, 1f, 2f), 1.7f))
    }
    @Test fun looksGetPlainNames() {
        assertTrue(forLog("S-Log3 film")); assertTrue(forLog("LOG_to_709")); assertFalse(forLog("Catalogue")); assertFalse(forLog("Logan"))
        assertEquals("Night 07", titled("Night - LOG 07", true)); assertEquals("Gray 3", titled("Gray (3)", false))
        assertEquals(listOf("Teal", "Rose", "Sand"), shortened(listOf("LUT - Teal", "LUT - Rose", "LUT - Sand")))
        assertEquals(listOf("Film 01", "Film 02", "Film 03"), shortened(listOf("Film - 01", "Film - 02", "Film - 03")))
        assertEquals("a b", cleaned("a_b/")); assertEquals("hid", cleaned("..hid"))
    }
    @Test fun daysHaveNames() {
        val d = LocalDate.of(2027, 1, 2)
        assertEquals("Today, 9:05", whenTaken(LocalDateTime.of(2027, 1, 2, 9, 5), d)); assertEquals("Yesterday, 23:00", whenTaken(LocalDateTime.of(2027, 1, 1, 23, 0), d)); assertEquals("30 December 2026, 1:00", whenTaken(LocalDateTime.of(2026, 12, 30, 1, 0), d))
    }

    private fun wish(m: Mode, own: Boolean = false, seconds: Int = 4) = Wish(m, "4:3", 1f, 0, "", 1f, "", 0.0, seconds, false, own)
    @Test fun brightLightsGetShortTimes() {
        val sun = plan(wish(Mode.Photo), 1000.0, 50, 50, 800, 1e6, 0.02f, false)
        assertEquals(500.0, sun.us, 1.0); assertEquals(50, sun.iso); assertEquals(6, sun.frames); assertTrue(sun.extraUs > sun.us)
        val dim = plan(wish(Mode.Photo), 33000.0, 1600, 50, 3200, 1e6, 0f, false)
        assertEquals(13, dim.frames); assertEquals(0.0, dim.extraUs, 0.0)
        // Less light than the live picture had, but never more.
        assertTrue(dim.us * dim.iso <= 33000.0 * 1600)
    }
    @Test fun nightWaitsLongerOnSomethingStill() {
        val hand = plan(wish(Mode.Night), 33000.0, 3200, 50, 3200, 1e6, 0f, false); val table = plan(wish(Mode.Night), 33000.0, 3200, 50, 3200, 1e6, 0f, true)
        assertEquals(100_000.0, hand.us, 1.0); assertEquals(250_000.0, table.us, 1.0); assertTrue(table.iso < hand.iso)
    }
    @Test fun theScreenIsAShortFlash() {
        val p = plan(wish(Mode.Photo), 33000.0, 1600, 50, 3200, 1e6, 0.02f, false).brief(); assertTrue("$p", p.frames in 2..6 && p.frames * p.us <= 200_000 && p.extraUs == 0.0)
        assertEquals(1, plan(wish(Mode.Pro, true), 500_000.0, 50, 50, 3200, 1e6, 0f, false).brief().frames)
    }
    @Test fun byHandIsByHand() { val p = plan(wish(Mode.Pro, true), 4000.0, 200, 50, 800, 1e6, 0.5f, false); assertEquals(4000.0, p.us, 0.0); assertEquals(200, p.iso) }
    @Test fun longOnesLastAsLongAsAsked() { val p = plan(wish(Mode.Long, seconds = 8), 20000.0, 400, 50, 800, 1e6, 0f, true); assertEquals("silk", p.kind); assertTrue(p.frames * p.everyMs in 7000..8000) }

    @Test fun theMiddleOfTheSensorIsKept() {
        assertArrayEquals(doubleArrayOf(0.0, 0.0, 1.0, 1.0), crop(4000, 3000, 90, "4:3", 1f), 1e-6)
        assertArrayEquals(doubleArrayOf(0.0, 0.125, 1.0, 0.75), crop(4000, 3000, 90, "16:9", 1f), 1e-6)
        assertArrayEquals(doubleArrayOf(0.25 + 0.0625, 0.25, 0.375, 0.5), crop(4000, 3000, 90, "1:1", 2f), 1e-6)
    }

    @Test fun daylightIsWhiteWhereItWasMeasured() {
        // A sensor that sees XYZ itself: the gains are the light's own, turned over.
        val xyz = floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f)
        val w = Whites(xyz, 2856.0, xyz, 6504.0); val (r, b) = w.at(6504.0)
        assertEquals(1 / 0.9504f, r, 0.01f); assertEquals(1 / 1.0888f, b, 0.01f)
        for (k in listOf(2500.0, 4000.0, 5600.0, 8000.0)) { val (red, blue) = w.at(k); assertEquals(k, w.of(red, blue), 60.0) }
    }

    @Test fun aFilmKeepsItsNotes() {
        fun box(k: String, b: ByteArray) = ByteBuffer.allocate(8 + b.size).putInt(8 + b.size).put(k.toByteArray()).put(b).array()
        val plain = box("moov", box("mvhd", ByteArray(100)))
        val once = Tags.with(plain, "com.rime.noise", "{\"live\":1}"); val twice = Tags.with(once, "com.rime.more", "x")
        assertEquals(once.size, ByteBuffer.wrap(once).int); val s = String(twice, Charsets.ISO_8859_1)
        assertTrue(s.contains("com.rime.noise") && s.contains("com.rime.more") && s.contains("{\"live\":1}")); assertEquals(1, Regex("meta").findAll(s).count { s.substring(it.range.last + 5).startsWith("hdlr") })
    }

    @Test fun looksAreFoundByPlaceAndByName() {
        fun l(pack: String, name: String) = Look("$pack/$name", name, pack, pack != "")
        val all = listOf(Look("", "Natural", "", false), l("", "Ember"), l("Grand Film", "One"), l("Grand Film", "Two"), l("Grand Night", "Three"), l("Grand Sea", "Four"), l("Coast Road", "Five"))
        val p = places(all, setOf("/Ember"), listOf("Grand Film/Two", "gone"), mapOf("Grand Film/One" to 1, "/Ember" to 2, "Coast Road/Five" to 3))
        assertEquals(listOf("Liked", "Recent", "Black and white", "Warm", "Rime", "Coast Road", "Film", "Night", "Sea"), p.map { it.name })
        assertEquals(listOf("", "", "Kinds", "Kinds", "Packs", "Packs", "Grand", "Grand", "Grand"), p.map { it.group })
        assertEquals(listOf("One", "Five"), p[2].looks.map { it.name }); assertEquals(listOf("Two"), p[1].looks.map { it.name })
        assertEquals(listOf("Three"), found(all, " night THR").map { it.name }); assertEquals(0, found(all, "natural").size)
    }

    @Test fun namesAreSortedAsPeopleCount() {
        assertEquals(listOf("Film 1", "film 02", "Film 10", "Night"), listOf("Night", "Film 10", "film 02", "Film 1").sortedBy { counted(it) })
    }
}
