package com.rrgmc.classapptriage.data

import com.rrgmc.classapp.ClassAppClient
import com.rrgmc.classapptriage.demo.DemoServer
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

private const val USER_AGENT = "classapptriage-android/1.0"

/** Creates a client; without a [token] it is only for the login flow. */
fun newClient(token: String?, locale: String, tzOffset: Int) =
    ClassAppClient(token, locale = locale, tzOffset = tzOffset, userAgent = USER_AGENT)

/** A client that only reaches the server of the demo. */
fun demoClient(server: DemoServer, token: String?, locale: String, tzOffset: Int) = ClassAppClient(
    token, httpClient = server.httpClient, endpoint = DemoServer.ENDPOINT, locale = locale, tzOffset = tzOffset,
    userAgent = USER_AGENT,
)

/**
 * Keeps the client of the current session. A client remembers that the server
 * rejects the undocumented message fields, so a new one for each load would
 * send a request that fails every time.
 */
class SessionClient(private val create: (token: String, locale: String, tzOffset: Int) -> ClassAppClient = ::newClient) {
    private var key: List<Any>? = null
    private var client: ClassAppClient? = null

    /** The last client, or a new one when an argument has changed. */
    @Synchronized
    fun get(token: String, locale: String, tzOffset: Int): ClassAppClient {
        val wanted = listOf(token, locale, tzOffset)
        client?.takeIf { key == wanted }?.let { return it }
        return create(token, locale, tzOffset).also {
            key = wanted
            client = it
        }
    }
}

/**
 * Runs [block], which changes something on the server, to its end even when the
 * caller is canceled, such as when its screen closes. The client cancels the
 * request of a canceled call, and the change could then be lost.
 */
suspend fun <T> runToEnd(block: suspend () -> T): T {
    // The exception is raised outside withContext, which in debug mode throws a
    // copy that hides the cause.
    val result = withContext(NonCancellable) { runCatching { block() } }
    currentCoroutineContext().ensureActive()
    return result.getOrThrow()
}
