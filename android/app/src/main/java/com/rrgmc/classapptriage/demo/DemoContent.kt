package com.rrgmc.classapptriage.demo

import com.rrgmc.classapp.triage.Config
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * The invented messages of the demo, from `demo/content.json`. The Mac app owns
 * the file (`apple/TriageKit/Sources/InventedClassApp/Resources`), and both read it.
 */
@Serializable
data class DemoContent(
    val user: User,
    val inboxes: List<Inbox>,
    /** The rules of the demo, which also know the words of the school in English. */
    val rules: Config,
    /** The width and height of the files of the moments. */
    val pictureSizes: Map<String, List<Int>>,
    val labels: List<Label>,
    val people: List<Person>,
    val messages: List<Message>,
    val moments: List<Moment>,
    /** What arrives while the demo runs. */
    val news: List<News>,
) {
    @Serializable
    data class User(val id: Long, val name: String, val email: String)

    /** [language] is that of its messages, such as "pt". */
    @Serializable
    data class Inbox(val id: Long, val name: String, val school: String, val language: String)

    @Serializable
    data class Label(val id: Long, val title: String, val color: String)

    /** [picture] is the name of a file. */
    @Serializable
    data class Person(val id: Long, val name: String, val picture: String? = null)

    /** [type] is FILE, IMAGE, VIDEO or AUDIO. */
    @Serializable
    data class File(val id: Long, val type: String, val file: String, val name: String, val size: Long)

    @Serializable
    data class Report(val id: Long, val name: String, val rows: List<Row>) {
        @Serializable
        data class Row(val name: String, val values: List<String>)
    }

    @Serializable
    data class Poll(
        val id: Long,
        val question: String,
        val options: List<Option>,
        val maxChoices: Int = 1,
        /** Below zero for a deadline that is still to come. */
        val deadlineHoursAgo: Double? = null,
        val expired: Boolean = false,
        val deleted: Boolean = false,
        val chosen: List<Long> = emptyList(),
    ) {
        @Serializable
        data class Option(val id: Long, val text: String)
    }

    @Serializable
    data class Message(
        val id: Long,
        val inbox: Long,
        val sender: Long,
        val hoursAgo: Double,
        val label: Long? = null,
        val unread: Boolean = false,
        val summary: String,
        val subject: String? = null,
        val groups: List<String> = emptyList(),
        val recipients: Int = 1,
        /** Set for a message that the inbox itself sent. */
        val recipient: Long? = null,
        val body: String,
        val files: List<File> = emptyList(),
        val reports: List<Report> = emptyList(),
        val polls: List<Poll> = emptyList(),
        val forms: Int = 0,
        val events: Int = 0,
        val charges: Int = 0,
        val deleted: Boolean = false,
    )

    @Serializable
    data class Moment(
        val id: Long,
        val inbox: Long,
        val author: Long,
        val hoursAgo: Double,
        val caption: String,
        val files: List<String>,
        val liked: Boolean = false,
        val likes: Int = 0,
    )

    @Serializable
    data class News(val inbox: Long, val sender: Long, val summary: String, val body: String)

    /** The inbox whose messages are in [language], or the first one. */
    fun inbox(language: String): Inbox = inboxes.firstOrNull { it.language == language } ?: inboxes.first()

    companion object {
        fun parse(text: String): DemoContent = Json.decodeFromString(serializer(), text)
    }
}
