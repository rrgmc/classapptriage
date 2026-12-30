package com.rrgmc.classapptriage.updates

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.time.Duration
import java.time.Instant

@OptIn(ExperimentalCoroutinesApi::class)
class UpdatesTest {
    private class MemoryStore(var updates: StoredUpdates = StoredUpdates()) : UpdateStore {
        override fun load() = updates
        override fun save(updates: StoredUpdates) {
            this.updates = updates
        }
    }

    private val store = MemoryStore()
    private var now = Instant.parse("2026-01-01T12:00:00Z")
    private var answer: () -> String = { manifest("1.2.0") }
    private var fetches = 0

    private fun manifest(version: String, extra: String = "") = """
        {"schema": 1, "version": "$version", "tag": "v$version", "prerelease": false, "notes": "- New.",
         "url": "https://example.com/releases/v$version",
         "assets": {
           "macos": {"name": "app.dmg", "url": "https://example.com/app.dmg"},
           "android": {"name": "app.apk", "url": "https://example.com/app.apk"}
         } $extra}
    """.trimIndent()

    /** A start of the app. */
    private fun TestScope.start(version: String = "1.1.0") =
        Updates(this, store, version, now = { now }) { fetches++; answer() }

    private fun TestScope.check(updates: Updates) {
        updates.checkIfDue()
        runCurrent()
    }

    @Test
    fun announcesANewerVersion() = runTest {
        val updates = start()
        assertNull(updates.state.value.newest)
        check(updates)
        val update = updates.state.value.announced
        assertEquals("1.2.0", update?.version)
        assertEquals("https://example.com/app.apk", update?.downloadUrl)
    }

    @Test
    fun linksTheReleasePageWithoutAnApk() = runTest {
        answer = { """{"schema": 1, "version": "1.2.0", "url": "https://example.com/releases/v1.2.0", "assets": {}}""" }
        val updates = start()
        check(updates)
        assertEquals("https://example.com/releases/v1.2.0", updates.state.value.newest?.downloadUrl)
    }

    @Test
    fun checksOnceADay() = runTest {
        val updates = start()
        check(updates)
        now += Duration.ofHours(23)
        check(updates)
        check(start())
        assertEquals(1, fetches)
        now += Duration.ofHours(1)
        check(updates)
        assertEquals(2, fetches)
        // The clock was set back.
        now -= Duration.ofDays(3)
        check(updates)
        assertEquals(3, fetches)
    }

    @Test
    fun aFailedCheckIsSilentAndWaitsADayToo() = runTest {
        answer = { throw IOException("offline") }
        val updates = start()
        check(updates)
        assertNull(updates.state.value.newest)
        check(start())
        assertEquals(1, fetches)
        now += Duration.ofDays(1)
        answer = { manifest("1.2.0") }
        check(updates)
        assertEquals("1.2.0", updates.state.value.announced?.version)
    }

    @Test
    fun keepsTheLastGoodManifest() = runTest {
        check(start())
        for (text in listOf("not JSON", """{"schema": 2, "version": "3.0.0", "url": "https://example.com"}""")) {
            now += Duration.ofDays(1)
            answer = { text }
            val updates = start()
            check(updates)
            assertEquals("1.2.0", updates.state.value.newest?.version)
        }
    }

    @Test
    fun aRestartStillKnowsTheVersionUntilTheAppIsUpdated() = runTest {
        check(start())
        assertEquals("1.2.0", start().state.value.announced?.version)
        assertEquals("1.2.0", start("1.2.0-rc.1").state.value.announced?.version)
        assertNull(start("1.2.0").state.value.newest)
        assertEquals(1, fetches)
    }

    @Test
    fun announcesAVersionOnlyOnce() = runTest {
        val updates = start()
        check(updates)
        updates.dismiss()
        assertNull(updates.state.value.announced)
        // The menu still offers it.
        assertEquals("1.2.0", updates.state.value.newest?.version)
        assertNull(start().state.value.announced)
        now += Duration.ofDays(1)
        answer = { manifest("1.10.0") }
        check(updates)
        assertEquals("1.10.0", updates.state.value.announced?.version)
    }

    @Test
    fun turnedOffItAsksAndSaysNothing() = runTest {
        val updates = start()
        check(updates)
        updates.setEnabled(false)
        assertFalse(updates.state.value.enabled)
        assertNull(updates.state.value.newest)
        now += Duration.ofDays(2)
        check(start())
        assertEquals(1, fetches)
        updates.setEnabled(true)
        runCurrent()
        assertTrue(updates.state.value.enabled)
        assertEquals("1.2.0", updates.state.value.newest?.version)
        assertEquals(2, fetches)
    }

    @Test
    fun aBuildWithoutAReleaseVersionNeverAsks() = runTest {
        val updates = start("0.0.0-dev")
        check(updates)
        assertFalse(updates.canCheck)
        assertEquals(0, fetches)
    }
}
