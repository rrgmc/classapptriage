package com.rrgmc.classapptriage.demo

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer
import java.io.IOException
import java.time.Instant

/**
 * A ClassApp server in memory, with the messages of [content]. It answers the
 * requests of the real client. [httpClient] never opens a connection: a request
 * to any other address fails.
 */
class DemoServer(
    private val content: DemoContent,
    /** The bytes of a file of the demo, or null when there is none with this name. */
    private val readFile: (name: String) -> ByteArray?,
    private val start: Instant = Instant.now(),
) {
    private var messages = content.messages
    private var moments = content.moments

    val httpClient: OkHttpClient = OkHttpClient.Builder().addInterceptor(Interceptor(::respond)).build()

    /** The name and the bytes of the file at [uri], or null when it is not a file of the demo. */
    fun file(uri: String): Pair<String, ByteArray>? {
        val url = uri.toHttpUrlOrNull()?.takeIf { it.host == HOST && it.pathSegments.first() == "files" } ?: return null
        val name = url.pathSegments.last()
        return readFile(name)?.let { name to it }
    }

    @Synchronized
    fun hasMessage(id: Long): Boolean = messages.any { it.id == id && !it.deleted }

    /** The message that arrives in [inbox] while the demo runs. */
    @Synchronized
    fun addNews(inbox: Long) {
        val news = content.news.firstOrNull { it.inbox == inbox } ?: return
        val message = DemoContent.Message(
            id = messages.maxOf { it.id } + 1, inbox = inbox, sender = news.sender, hoursAgo = hoursAgo(Instant.now()),
            unread = true, summary = news.summary, body = news.body,
        )
        messages = listOf(message) + messages
    }

    private fun hoursAgo(time: Instant) = (start.toEpochMilli() - time.toEpochMilli()) / MILLIS_PER_HOUR

    private fun respond(chain: Interceptor.Chain): Response {
        val request = chain.request()
        if (request.url.host != HOST) throw IOException("The demo does not connect to anything")
        file(request.url.toString())?.let { (name, bytes) -> return response(request, 200, bytes, mimeType(name)) }
        if (request.url.encodedPath != "/graphql") return response(request, 404, ByteArray(0), "text/plain")
        val body = Json.parseToJsonElement(Buffer().also { request.body?.writeTo(it) }.readUtf8()).jsonObject
        val answer = try {
            buildJsonObject { put("data", answer(body.text("operationName"), Arguments(body["variables"]))) }
        } catch (e: Rejection) {
            buildJsonObject {
                putJsonArray("errors") { add(buildJsonObject { put("message", e.message); put("name", "GraphQLError") }) }
            }
        }
        return response(request, if ("errors" in answer) 400 else 200, answer.toString().toByteArray(), "application/json")
    }

    private fun response(request: Request, code: Int, body: ByteArray, type: String) = Response.Builder()
        .request(request).protocol(Protocol.HTTP_1_1).code(code).message("")
        .body(body.toResponseBody(type.toMediaType()))
        .build()

    private class Rejection(message: String) : Exception(message)

    /** The variables of a request, or its `input`. */
    private class Arguments(variables: JsonElement?) {
        private val values = (variables as? JsonObject).orEmpty().let { it["input"] as? JsonObject ?: it }

        fun text(name: String) = values.text(name)
        fun long(name: String) = (values[name] as? JsonPrimitive)?.longOrNull ?: 0
        fun int(name: String) = (values[name] as? JsonPrimitive)?.intOrNull ?: 0
        fun longs(name: String) = (values[name] as? JsonArray).orEmpty().mapNotNull { it.jsonPrimitive.longOrNull }
    }

    // The same answers as in InventedAnswers.swift of the Mac app.
    @Synchronized
    private fun answer(operation: String, args: Arguments): JsonObject {
        val inbox = args.long("entityId")
        return when (operation) {
            "ViewerQuery" -> buildJsonObject { put("viewer", viewer()) }
            "EntityLabelsQuery" -> node {
                putJsonObject("organization") { nodes("labels", content.labels.map(::label)) }
            }
            "EntityMessagesQuery" -> {
                val search = args.text("search").lowercase()
                val labels = args.longs("labelIds")
                val found = listed(inbox, args.text("folder")).filter {
                    (labels.isEmpty() || it.label in labels) && (search.isEmpty() || search in "${it.summary} ${it.body}".lowercase())
                }
                node { page("messages", found, args, ::listItem) }
            }
            "EntityMessageQuery" -> node { put("message", find(args.long("id"), inbox)?.let(::detail) ?: JsonNull) }
            "MessageQuery" -> buildJsonObject { put("node", JsonNull) }
            "MessageSurveyResultsEntityQuery" -> {
                val polls = find(args.long("messageId"), inbox)?.polls.orEmpty()
                node { putJsonObject("message") { nodes("surveys", polls.map { poll(it, inbox) }) } }
            }
            "createSurveyResult" -> done(operation) { vote(args.long("surveyId"), args.long("surveyOptionId")) }
            "updateRecipientInBatch" -> done(operation) {
                change(args.longs("messagesId"), inbox) { it.copy(unread = args.text("status") == "AS_UNREAD") }
            }
            "createMessageStatusInBatch" -> done(operation) {
                change(args.longs("messagesId"), inbox) { it.copy(deleted = true) }
            }
            "EntityMomentsQuery" -> {
                val search = args.text("search").lowercase()
                val found = moments.filter { it.inbox == inbox && (search.isEmpty() || search in it.caption.lowercase()) }
                node { page("moments", found, args, ::moment) }
            }
            "createReaction", "deleteReaction" -> done(operation) {
                like(args.long("messageId"), operation == "createReaction")
            }
            else -> throw Rejection("Invalid request")
        }
    }

    // --- Reading and changing ---------------------------------------------

    private fun listed(inbox: Long, folder: String) = messages.filter {
        it.inbox == inbox && it.deleted == (folder == "DELETED") && when (folder) {
            "", "DELETED" -> true
            "UNREAD_BY_NTF" -> it.unread
            "READ" -> !it.unread
            "SENT" -> it.sender == inbox
            "RECEIVED" -> it.sender != inbox
            else -> false
        }
    }

    private fun find(id: Long, inbox: Long) = messages.firstOrNull { it.id == id && it.inbox == inbox }

    private fun change(ids: List<Long>, inbox: Long, change: (DemoContent.Message) -> DemoContent.Message) {
        messages = messages.map { if (it.inbox == inbox && it.id in ids) change(it) else it }
    }

    private fun vote(id: Long, option: Long) {
        val message = messages.firstOrNull { m -> m.polls.any { it.id == id } } ?: throw Rejection("Unknown poll")
        val poll = message.polls.first { it.id == id }
        val isAllowed = !poll.expired && !poll.deleted && poll.chosen.size < poll.maxChoices &&
            option !in poll.chosen && poll.options.any { it.id == option }
        if (!isAllowed) throw Rejection("The answer was not accepted")
        change(listOf(message.id), message.inbox) { m ->
            m.copy(polls = m.polls.map { if (it.id == id) it.copy(chosen = it.chosen + option) else it })
        }
    }

    private fun like(id: Long, liked: Boolean) {
        moments = moments.map {
            if (it.id == id && it.liked != liked) it.copy(liked = liked, likes = it.likes + if (liked) 1 else -1) else it
        }
    }

    // --- Answers ----------------------------------------------------------

    private fun node(fill: JsonObjectBuilder.() -> Unit) = buildJsonObject { putJsonObject("node", fill) }

    private fun done(operation: String, change: () -> Unit): JsonObject {
        change()
        return buildJsonObject { putJsonObject(operation) {} }
    }

    private fun JsonObjectBuilder.nodes(name: String, values: List<JsonElement>) =
        putJsonObject(name) { put("nodes", JsonArray(values)) }

    private fun <T> JsonObjectBuilder.page(name: String, all: List<T>, args: Arguments, json: (T) -> JsonObject) {
        val offset = args.int("offset")
        val limit = args.int("limit").coerceAtLeast(1)
        putJsonObject(name) {
            put("nodes", JsonArray(all.drop(offset).take(limit).map(json)))
            putJsonObject("pageInfo") {
                put("hasPreviousPage", offset > 0)
                put("hasNextPage", all.size > offset + limit)
            }
        }
    }

    private fun time(hoursAgo: Double) = Instant.ofEpochSecond(start.epochSecond - (hoursAgo * 3600).toLong()).toString()

    private fun viewer() = buildJsonObject {
        put("id", content.user.id)
        put("fullname", content.user.name)
        put("email", content.user.email)
        put("language", "pt")
        nodes("entities", content.inboxes.map {
            buildJsonObject {
                put("id", it.id)
                put("fullname", it.name)
                put("type", "STUDENT")
                put("disabled", false)
                putJsonObject("organization") {
                    put("id", it.id + 100)
                    put("fullname", it.school)
                }
            }
        })
    }

    private fun label(label: DemoContent.Label) = buildJsonObject {
        put("id", label.id)
        put("title", label.title)
        put("color", label.color)
    }

    private fun person(id: Long) = buildJsonObject {
        val person = content.people.firstOrNull { it.id == id }
        put("id", id)
        put("fullname", person?.name.orEmpty())
        put("disabled", false)
        person?.picture?.let {
            putJsonObject("picture") {
                put("id", id)
                put("uri", FILES + it)
                put("key", it)
            }
        }
    }

    /** What the list and the detail of a message have in common. */
    private fun JsonObjectBuilder.common(message: DemoContent.Message) {
        put("id", message.id)
        put("summary", message.summary)
        put("statusText", "READ")
        put("created", time(message.hoursAgo))
        put("sentAt", time(message.hoursAgo))
        put("pin", false)
        put("public", false)
        put("recipientsCount", message.recipients)
        put("entity", person(message.sender))
        put("toEntity", message.recipient?.let(::person) ?: JsonNull)
        put("label", content.labels.firstOrNull { it.id == message.label }?.let(::label) ?: JsonNull)
    }

    private fun listItem(message: DemoContent.Message) = buildJsonObject {
        fun count(type: String) = message.files.count { it.type == type }
        common(message)
        // As on the real server, this says nothing about the person who is signed in.
        put("status", 2)
        put("unread", 0)
        put("type", "MESSAGE")
        put("imagesCount", count("IMAGE"))
        put("videosCount", count("VIDEO"))
        put("audiosCount", count("AUDIO"))
        put("filesCount", count("FILE"))
        put("surveysCount", message.polls.size)
        put("reportsCount", message.reports.size)
        put("formsCount", message.forms)
        put("commitmentsCount", message.events)
        put("chargesCount", message.charges)
    }

    private fun detail(message: DemoContent.Message) = buildJsonObject {
        val body = message.body.replace("{files}", FILES).ifEmpty { null }
        common(message)
        put("subject", message.subject)
        put("content", body)
        put("rendered", body)
        nodes("tags", message.groups.mapIndexed { i, name ->
            buildJsonObject {
                put("id", i + 1)
                put("name", name)
            }
        })
        nodes("medias", message.files.map {
            buildJsonObject {
                put("id", it.id)
                put("type", it.type)
                put("uri", FILES + it.file)
                put("original", FILES + it.file)
                put("filename", it.name)
                put("key", it.file)
                put("size", it.size)
            }
        })
        nodes("reports", message.reports.map { report ->
            buildJsonObject {
                put("id", report.id)
                put("name", report.name)
                nodes("results", report.rows.mapIndexed { i, row ->
                    buildJsonObject {
                        put("reportFieldId", i + 1)
                        put("entityId", JsonNull)
                        put("name", row.name)
                        put("type", if (row.values.size > 1) "CHECK" else "TEXT")
                        put("value", buildJsonArray { row.values.forEach { add(it) } })
                    }
                })
            }
        })
    }

    private fun poll(poll: DemoContent.Poll, inbox: Long) = buildJsonObject {
        put("id", poll.id)
        put("name", poll.question)
        put("expired", poll.expired)
        put("deleted", if (poll.deleted) JsonPrimitive(true) else JsonNull)
        put("dateLimit", poll.deadlineHoursAgo?.let(::time))
        put("optionNumber", poll.maxChoices)
        nodes("summary", poll.options.map {
            buildJsonObject {
                put("id", it.id)
                put("value", it.text)
            }
        })
        nodes("results", poll.chosen.map {
            buildJsonObject {
                put("entityId", inbox)
                put("surveyOptionId", it)
            }
        })
    }

    private fun moment(moment: DemoContent.Moment) = buildJsonObject {
        put("id", moment.id)
        put("created", time(moment.hoursAgo))
        put("content", moment.caption)
        put("type", "MOMENT")
        put("entity", person(moment.author))
        put("reaction", if (moment.liked) buildJsonObject { put("type", "LIKE") } else JsonNull)
        putJsonObject("reactions") { put("totalCount", moment.likes) }
        nodes("medias", moment.files.mapIndexed { i, file ->
            buildJsonObject {
                val isVideo = file.endsWith(".mp4")
                val size = content.pictureSizes[file]
                put("id", moment.id * 10 + i)
                put("mimetype", mimeType(file))
                // As on the real server, the plain address of a photo is a small version of it.
                put("uri", FILES + if (isVideo) file else "small-$file")
                put("original", FILES + file)
                put("thumbnail", if (isVideo) FILES + "small-photo-park.jpg" else null)
                put("origName", file)
                put("width", size?.get(0) ?: 0)
                put("height", size?.get(1) ?: 0)
            }
        })
    }

    companion object {
        /** A name that cannot exist on the internet. */
        private const val HOST = "demo.invalid"
        const val ENDPOINT = "https://$HOST/graphql"
        private const val FILES = "https://$HOST/files/"
        private const val MILLIS_PER_HOUR = 3_600_000.0

        fun mimeType(name: String): String = when (name.substringAfterLast('.')) {
            "jpg" -> "image/jpeg"
            "png" -> "image/png"
            "pdf" -> "application/pdf"
            "wav" -> "audio/x-wav"
            "mp4" -> "video/mp4"
            else -> "application/octet-stream"
        }
    }
}

private fun Map<String, JsonElement>.text(name: String) = (this[name] as? JsonPrimitive)?.contentOrNull.orEmpty()
