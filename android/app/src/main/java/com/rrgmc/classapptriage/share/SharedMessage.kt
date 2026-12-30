package com.rrgmc.classapptriage.share

import com.rrgmc.classapptriage.api.Report
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/**
 * The parts of a message that are shared. The recipients are left out on
 * purpose: they can name a child or a class.
 */
class SharedMessage(
    val title: String,
    val sender: String,
    val date: String,
    /** May carry Android text styles, which only the image and the PDF show. */
    val body: CharSequence,
    val reports: List<Report>,
    /** Closing lines, such as the names of the attachments. */
    val footer: List<String>,
) {
    /** "sender · date", without the empty parts. */
    val byline: String get() = listOf(sender, date).filter { it.isNotBlank() }.joinToString(" · ")

    fun plainText(): String = buildList {
        add(listOf(title, byline).filter { it.isNotBlank() }.joinToString("\n"))
        add(body.toString().replace(Regex("\n{3,}"), "\n\n").trim())
        reports.forEach { r -> add((listOf(r.name) + r.results.map { "${it.name}: ${it.displayValue}" }).joinToString("\n")) }
        add(footer.joinToString("\n"))
    }.filter { it.isNotBlank() }.joinToString("\n\n")
}

/** The ISO-8601 timestamp [iso] as a local date and time, or "" when missing or unparseable. */
fun formatDateTime(iso: String?, locale: Locale, zone: ZoneId = ZoneId.systemDefault()): String {
    val then = runCatching { OffsetDateTime.parse(iso.orEmpty()) }.getOrNull() ?: return ""
    return DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
        .withLocale(locale)
        .format(then.atZoneSameInstant(zone))
}

/**
 * The address to write after a link's [text], since a shared copy can't be
 * tapped; null when the text already shows it.
 */
fun linkAddress(text: String, url: String): String? {
    fun bare(s: String) = s.trim().lowercase()
        .removePrefix("mailto:").removePrefix("tel:")
        .removePrefix("https://").removePrefix("http://")
        .removePrefix("www.").trimEnd('/')
    val address = url.trim().removePrefix("mailto:").removePrefix("tel:")
    return address.takeIf { it.isNotEmpty() && bare(it) !in bare(text) }
}

/**
 * A safe file name for [name], which comes from the server, not in [taken]
 * (it is added). [extension] is appended when the name has none, or replaces
 * its own with [replaceExtension].
 */
fun shareFileName(
    name: String?,
    fallback: String,
    extension: String?,
    taken: MutableSet<String>,
    replaceExtension: Boolean = false,
): String {
    val clean = name.orEmpty()
        .replace(Regex("[\\p{Cntrl}/\\\\:*?\"<>|]+"), "_")
        .trim { it.isWhitespace() || it == '.' }
    val own = clean.substringAfterLast('.', "").takeIf { it.matches(Regex("[A-Za-z0-9]{1,5}")) }
    val base = (if (own != null) clean.dropLast(own.length + 1) else clean).trim().take(MAX_NAME).trim().ifEmpty { fallback }
    val ext = if (own == null || (replaceExtension && extension != null)) extension else own
    val suffix = ext?.let { ".$it" }.orEmpty()
    var candidate = base + suffix
    var n = 2
    while (!taken.add(candidate.lowercase())) candidate = "$base (${n++})$suffix"
    return candidate
}

/** A message [title] as a file name without extension: words only, since punctuation is unsafe or looks like one. */
fun titleFileName(title: String): String =
    title.replace(Regex("[^\\p{L}\\p{M}\\p{N}_-]+"), " ").trim().take(50).trim()

/** The narrowest MIME type that covers all of [types]. */
fun commonMimeType(types: List<String>): String {
    types.distinct().singleOrNull()?.let { return it }
    return types.map { it.substringBefore('/') }.distinct().singleOrNull()?.let { "$it/*" } ?: "*/*"
}

private const val MAX_NAME = 60
