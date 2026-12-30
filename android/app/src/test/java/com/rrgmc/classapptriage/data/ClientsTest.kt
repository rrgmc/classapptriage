package com.rrgmc.classapptriage.data

import com.rrgmc.classapp.ClassAppClient
import com.rrgmc.classapp.ClassAppException
import com.rrgmc.classapp.MessageStatus
import com.rrgmc.classapp.UnauthorizedException
import com.rrgmc.classapptriage.ui.isNetworkError
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

class ClientsTest {
    private lateinit var server: MockWebServer

    @Before fun setUp() { server = MockWebServer().apply { start() } }
    @After fun tearDown() = server.shutdown()

    private val sessions = SessionClient { token, locale, tzOffset ->
        ClassAppClient(token, endpoint = server.url("/graphql").toString(), locale = locale, tzOffset = tzOffset)
    }

    private fun client() = sessions.get("tok", "pt", -180)

    private fun enqueue(body: String, code: Int = 200) = server.enqueue(MockResponse().setResponseCode(code).setBody(body))

    private suspend fun errorOf(block: suspend () -> Unit): ClassAppException {
        try {
            block()
        } catch (e: ClassAppException) {
            return e
        }
        fail("expected error")
        throw AssertionError()
    }

    @Test
    fun keepsTheClientOfASession() {
        val first = client()
        assertSame(first, client())
        assertNotSame(first, sessions.get("tok2", "pt", -180))
        assertNotSame(first, client())
        assertNotSame(client(), sessions.get("tok", "en", -180))
        assertNotSame(client(), sessions.get("tok", "pt", 0))
    }

    @Test
    fun remembersRejectedMessageFieldsBetweenLoads() = runTest {
        val page = """{"data":{"node":{"messages":{"nodes":[{"id":1}],"pageInfo":{"hasNextPage":false}}}}}"""
        enqueue("""{"errors":[{"message":"Cannot query field"}]}""", code = 400)
        enqueue(page)
        enqueue(page)
        client().messagesPage(5)
        client().messagesPage(5)
        assertEquals(3, server.requestCount)
    }

    @Test
    fun offlineIsANetworkErrorForReadsAndChanges() = runTest {
        val client = client()
        server.shutdown()
        val read = errorOf { client.viewer() }
        val change = errorOf { runToEnd { client.setMessagesStatus(5, listOf(1), MessageStatus.READ) } }
        for (e in listOf(read, change)) {
            assertTrue(e.isNetworkError)
            assertFalse(e is UnauthorizedException)
        }
    }

    @Test
    fun expiredSessionIsUnauthorizedForReadsAndChanges() = runTest {
        repeat(2) { enqueue("""{"errors":[{"message":"Not authorized"}]}""", code = 401) }
        assertTrue(errorOf { client().unreadMessageIds(5) } is UnauthorizedException)
        assertTrue(errorOf { runToEnd { client().setMomentLiked(5, 1, liked = true) } } is UnauthorizedException)
        assertEquals(2, server.requestCount)
    }

    @Test
    fun signInPageOfANetworkDoesNotEndTheSession() = runTest {
        enqueue("<html>Sign in to Wi-Fi</html>")
        val e = errorOf { client().viewer() }
        assertFalse(e is UnauthorizedException)
        assertFalse(e.isNetworkError)
    }

    @Test
    fun changesRunToTheEndWhenCanceled() = runBlocking {
        val started = CompletableDeferred<Unit>()
        val answer = CompletableDeferred<Unit>()
        var changed = false
        var continued = false
        val job = launch {
            runToEnd {
                started.complete(Unit)
                answer.await()
                changed = true
            }
            continued = true
        }
        started.await()
        job.cancel()
        answer.complete(Unit)
        job.join()
        assertTrue(changed)
        assertFalse(continued)
    }
}
