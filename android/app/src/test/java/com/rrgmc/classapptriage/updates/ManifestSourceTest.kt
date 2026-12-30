package com.rrgmc.classapptriage.updates

import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.SocketPolicy
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Before
import org.junit.Test
import java.io.IOException
import java.time.Duration

class ManifestSourceTest {
    private val server = MockWebServer()

    @Before
    fun start() = server.start()

    @After
    fun stop() = server.shutdown()

    private fun fetch() = runBlocking {
        ManifestSource("1.2.0", server.url("/update.json").toString(), Duration.ofMillis(500)).fetch()
    }

    @Test
    fun followsTheRedirectAndSendsOnlyTheVersion() {
        server.enqueue(MockResponse().setResponseCode(302).setHeader("Location", "/file"))
        server.enqueue(MockResponse().setBody("{}"))
        assertEquals("{}", fetch())
        assertEquals("classapptriage-android/1.2.0", server.takeRequest().getHeader("User-Agent"))
        assertEquals("/file", server.takeRequest().path)
    }

    @Test
    fun everyFailureIsAnIOException() {
        server.enqueue(MockResponse().setResponseCode(404))
        assertThrows(IOException::class.java) { fetch() }
        server.enqueue(MockResponse().setBody("x".repeat(1024 * 1024 + 1)))
        assertThrows(IOException::class.java) { fetch() }
        server.enqueue(MockResponse().setSocketPolicy(SocketPolicy.NO_RESPONSE))
        assertThrows(IOException::class.java) { fetch() }
    }
}
