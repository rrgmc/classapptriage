package com.rrgmc.classapptriage.demo

import com.rrgmc.classapp.ClassAppException
import com.rrgmc.classapp.MessageFolder
import com.rrgmc.classapp.MessageStatus
import com.rrgmc.classapp.triage.Category
import com.rrgmc.classapptriage.data.demoClient
import com.rrgmc.classapptriage.ui.isNetworkError
import kotlinx.coroutines.test.runTest
import okhttp3.Request
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

/** The demo server with the real client and the real file of messages. */
class DemoServerTest {
    private fun resource(name: String) = javaClass.getResourceAsStream("/demo/$name")?.use { it.readBytes() }

    private val content = DemoContent.parse(resource("content.json")!!.decodeToString())
    private val server = DemoServer(content, ::resource)
    private val client = demoClient(server, "demo", "en", 0)

    @Test
    fun hasASchoolForEachLanguage() = runTest {
        assertEquals(content.inboxes.map { it.id }, client.viewer().entities.map { it.id })
        assertEquals("Ben Example", content.inbox("en").name)
        assertEquals("Bia Exemplo", content.inbox("pt").name)
        assertEquals("Bia Exemplo", content.inbox("xx").name)
        assertTrue(client.labels(content.inbox("en").id).isNotEmpty())
    }

    @Test
    fun bothSchoolsHaveImportantAndRoutineMessages() = runTest {
        for (inbox in content.inboxes) {
            val messages = client.recentMessages(inbox.id, 200).messages
            assertEquals(content.messages.count { it.inbox == inbox.id }, messages.size)
            val categories = messages.map { content.rules.classify(it).category }
            assertTrue(Category.IMPORTANT in categories && Category.ROUTINE in categories)
            assertTrue(client.unreadMessageIds(inbox.id).isNotEmpty())
        }
    }

    @Test
    fun everyMessageOpensAndItsFilesExist() = runTest {
        for (message in content.messages) {
            val detail = client.message(message.id, message.inbox)
            assertEquals(message.summary, detail.summary)
            assertEquals(message.reports.map { it.rows.size }, detail.reports.map { it.results.size })
            for (media in detail.medias) assertNotNull(server.file(media.displayUri!!))
            assertFalse("{files}" in detail.rendered.orEmpty())
        }
    }

    @Test
    fun changesStay() = runTest {
        val inbox = content.inbox("en").id
        val (first, second) = client.unreadMessageIds(inbox).toList()
        client.setMessagesStatus(inbox, listOf(first), MessageStatus.READ)
        assertFalse(first in client.unreadMessageIds(inbox))
        client.setMessagesStatus(inbox, listOf(first), MessageStatus.UNREAD)
        assertTrue(first in client.unreadMessageIds(inbox))
        client.setMessagesStatus(inbox, listOf(second), MessageStatus.DELETED)
        assertFalse(second in client.recentMessages(inbox, 200).messages.map { it.id })
        assertTrue(second in client.messagesPage(inbox, folder = MessageFolder.DELETED).messages.map { it.id })
        assertFalse(server.hasMessage(second))
    }

    @Test
    fun aPollTakesOneAnswer() = runTest {
        val message = content.messages.first { m -> m.inbox == content.inbox("en").id && m.polls.any { !it.expired } }
        val poll = message.polls.first()
        client.votePoll(message.inbox, poll.id, poll.options[1].id)
        assertEquals(listOf(poll.options[1].id), client.polls(message.id, message.inbox).first().chosen)
        val second = runCatching { client.votePoll(message.inbox, poll.id, poll.options[0].id) }.exceptionOrNull()
        assertTrue(second is ClassAppException)
    }

    @Test
    fun momentsHaveTheirFilesAndCanBeLiked() = runTest {
        for (inbox in content.inboxes) {
            val moments = client.momentsPage(inbox.id, limit = 100).moments
            for (media in moments.flatMap { it.medias }) {
                assertNotNull(server.file(media.uri!!))
                assertNotNull(server.file(media.displayUri!!))
                assertTrue(media.width > 0 && media.height > 0)
            }
            val moment = moments.first { !it.liked }
            client.setMomentLiked(inbox.id, moment.id, true)
            val liked = client.momentsPage(inbox.id).moments.first { it.id == moment.id }
            assertTrue(liked.liked)
            assertEquals(moment.likes + 1, liked.likes)
        }
    }

    @Test
    fun theNewMessageIsImportantAndUnread() = runTest {
        for (inbox in content.inboxes) {
            server.addNews(inbox.id)
            val newest = client.recentMessages(inbox.id, 1).messages.single()
            assertTrue(newest.id in client.unreadMessageIds(inbox.id))
            assertEquals(Category.IMPORTANT, content.rules.classify(newest).category)
        }
    }

    @Test
    fun neverConnects() = runTest {
        for (address in listOf("https://web.classapp.com.br/graphql", "http://localhost/", "https://example.com/files/flyer.png")) {
            assertThrows(IOException::class.java) {
                server.httpClient.newCall(Request.Builder().url(address).build()).execute()
            }
            assertNull(server.file(address))
        }
        assertFalse(ClassAppException("x").isNetworkError)
    }

    @Test
    fun theLoginOfTheDemo() {
        assertTrue(Demo.isLogin(" Demo ", "demo"))
        assertFalse(Demo.isLogin("demo@example.com", "demo"))
        assertFalse(Demo.isLogin("demo", "other"))
    }
}
