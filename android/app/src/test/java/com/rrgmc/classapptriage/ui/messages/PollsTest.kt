package com.rrgmc.classapptriage.ui.messages

import com.rrgmc.classapptriage.api.ClassAppClient
import com.rrgmc.classapptriage.api.Poll
import com.rrgmc.classapptriage.api.PollOption
import com.rrgmc.classapptriage.api.UnauthorizedException
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.SocketPolicy
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.util.Locale

class PollsTest {
    private lateinit var server: MockWebServer

    @Before fun setUp() { server = MockWebServer().apply { start() } }
    @After fun tearDown() = server.shutdown()

    private val shown = listOf(
        Poll(1, "Class?", listOf(PollOption(11, "Yes"), PollOption(12, "No")), 1, null, expired = false, deleted = false, chosen = emptyList()),
    )

    private fun enqueue(body: String, code: Int = 200) = server.enqueue(MockResponse().setResponseCode(code).setBody(body))
    private fun enqueueVoted() = enqueue("""{"data":{"createSurveyResult":{"clientMutationId":null}}}""")
    private fun enqueueRejected() = enqueue("""{"errors":[{"message":"Survey expired"}]}""", code = 400)
    private fun enqueueLost() = server.enqueue(MockResponse().setSocketPolicy(SocketPolicy.DISCONNECT_DURING_RESPONSE_BODY).setBody("{\"data\":{}}"))
    private fun enqueuePolls(vararg chosen: Long) = enqueue(
        """{"data":{"node":{"message":{"surveys":{"nodes":[{"id":1,"name":"Class?","optionNumber":1,
            "summary":{"nodes":[{"id":11,"value":"Yes"},{"id":12,"value":"No"}]},
            "results":{"nodes":[${chosen.joinToString { """{"entityId":5,"surveyOptionId":$it}""" }}]}}]}}}}}""",
    )

    private suspend fun vote() = ClassAppClient(token = "tok", endpoint = server.url("/graphql").toString())
        .voteAndReload(shown, messageId = 42, entityId = 5, pollId = 1, optionId = 11)

    @Test
    fun recordedVoteIsShown() = runTest {
        enqueueVoted()
        enqueuePolls(11)
        val r = vote()
        assertNull(r.error)
        assertEquals(listOf(11L), r.polls.single().chosen)
    }

    @Test
    fun recordedVoteIsShownWhenReloadFailsOrLags() = runTest {
        enqueueVoted()
        enqueue("oops", code = 502)
        enqueueVoted()
        enqueuePolls()
        repeat(2) {
            val r = vote()
            assertNull(r.error)
            assertFalse(r.unconfirmed)
            assertFalse(r.polls.single().canChoose(12))
        }
    }

    @Test
    fun rejectedVoteCanBeRetried() = runTest {
        enqueueRejected()
        enqueuePolls()
        val r = vote()
        assertEquals("Survey expired", r.error?.message)
        assertFalse(r.unconfirmed)
        assertTrue(r.polls.single().canChoose(11))
    }

    @Test
    fun lostResponseCountsAsRecordedWhenReloadShowsIt() = runTest {
        enqueueLost()
        enqueuePolls(11)
        val r = vote()
        assertNull(r.error)
        assertEquals(listOf(11L), r.polls.single().chosen)
    }

    @Test
    fun unconfirmedWhenVoteAndReloadFail() = runTest {
        enqueueLost()
        enqueue("oops", code = 502)
        val r = vote()
        assertNotNull(r.error)
        assertTrue(r.unconfirmed)
        assertEquals(shown, r.polls)
        assertFalse(PollsState(loading = false, polls = r.polls, unconfirmed = true).canVote)
    }

    @Test
    fun rejectedTokenIsThrown() = runTest {
        enqueue("""{"errors":[{"message":"Not authorized"}]}""", code = 401)
        try {
            vote()
            fail("expected error")
        } catch (e: UnauthorizedException) {
            assertEquals(1, server.requestCount)
        }
    }

    @Test
    fun deadlineKeepsWallClockTime() {
        val us = { s: String? -> formatDeadline(s, Locale.US)?.replace('\u202f', ' ') }
        val expected = "Dec 20, 2026, 11:59 PM"
        assertEquals(expected, us("2026-12-20T23:59:00.000Z"))
        assertEquals(expected, us("2026-12-20T20:59:00-03:00"))
        assertEquals(expected, us("2026-12-20 23:59:00"))
        assertNull(us(null))
        assertNull(us("soon"))
    }
}
