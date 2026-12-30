package com.rrgmc.classapptriage.ui.messages

import com.rrgmc.classapp.ClassAppClient
import com.rrgmc.classapp.ClassAppException
import com.rrgmc.classapp.Poll
import com.rrgmc.classapp.UnauthorizedException
import com.rrgmc.classapptriage.data.runToEnd
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** The polls of the open message. */
data class PollsState(
    val loading: Boolean = true,
    val polls: List<Poll> = emptyList(),
    /** An answer is being sent. */
    val voting: Boolean = false,
    /** The last answer may or may not have been recorded: reload before voting again. */
    val unconfirmed: Boolean = false,
    val error: String? = null,
) {
    val canVote: Boolean get() = !loading && !voting && !unconfirmed
}

/** Outcome of [voteAndReload]. [error] is null when the answer was recorded. */
data class VoteResult(val polls: List<Poll>, val error: ClassAppException? = null, val unconfirmed: Boolean = false)

/**
 * Answers a poll, then reads the message's polls again. An answer is final, so
 * the result never invites a second one by mistake: a failed request counts as
 * recorded when the reload shows the answer (e.g. only the response was lost),
 * and as unconfirmed when the reload fails too. [current] is what is shown now.
 */
suspend fun ClassAppClient.voteAndReload(
    current: List<Poll>,
    messageId: Long,
    entityId: Long,
    pollId: Long,
    optionId: Long,
): VoteResult {
    val error = attempt { runToEnd { votePoll(entityId, pollId, optionId) } }.second
    val fresh = attempt { polls(messageId, entityId) }.first
    if (error == null) return VoteResult((fresh ?: current).withChosen(pollId, optionId))
    if (fresh == null) return VoteResult(current, error, unconfirmed = true)
    val recorded = fresh.any { it.id == pollId && optionId in it.chosen }
    return VoteResult(fresh, error.takeUnless { recorded })
}

/** The value or the error of [block]; a rejected token is always thrown. */
private suspend fun <T> attempt(block: suspend () -> T): Pair<T?, ClassAppException?> = try {
    block() to null
} catch (e: UnauthorizedException) {
    throw e
} catch (e: ClassAppException) {
    null to e
}

private fun List<Poll>.withChosen(pollId: Long, optionId: Long) = map {
    if (it.id == pollId && optionId !in it.chosen) it.copy(chosen = it.chosen + optionId) else it
}

/**
 * Formats a poll deadline for [locale]. The server sends the school's
 * wall-clock time as if it were UTC (classapp-lib docs/API.md §5.4.2), so it is shown
 * without converting to the device's time zone. Null when missing or unparseable.
 */
fun formatDeadline(value: String?, locale: Locale = Locale.getDefault()): String? {
    if (value.isNullOrBlank()) return null
    val iso = value.trim().replace(' ', 'T')
    val time = runCatching { OffsetDateTime.parse(iso).withOffsetSameInstant(ZoneOffset.UTC).toLocalDateTime() }
        .recoverCatching { LocalDateTime.parse(iso) }
        .getOrNull() ?: return null
    return time.format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT).withLocale(locale))
}
