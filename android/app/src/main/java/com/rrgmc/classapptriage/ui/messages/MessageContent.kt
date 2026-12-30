package com.rrgmc.classapptriage.ui.messages

import android.text.Spanned
import android.text.style.ImageSpan
import android.text.style.URLSpan
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.fromHtml
import androidx.core.text.HtmlCompat

/** Object replacement character: what an `<img>` or other embedded object turns into in text (shown as "OBJ"). */
const val OBJECT_CHAR = '\uFFFC'

/** A picture inside a message's HTML (classapp-lib docs/API.md §5.4.1); [link] is set when the picture is a link. */
data class InlineImage(val uri: String, val link: String? = null)

/** A part of a message's body, in reading order. */
sealed interface BodyBlock {
    data class Text(val text: AnnotatedString) : BodyBlock
    data class Image(val image: InlineImage) : BodyBlock
}

/** A message's body; [hasUnknownObjects] when it also embeds something that can't be shown. */
data class BodyContent(val blocks: List<BodyBlock>, val hasUnknownObjects: Boolean)

/** The body [raw], HTML or plain text, as blocks to show. */
fun parseBody(raw: String): BodyContent {
    if (!looksLikeHtml(raw)) return splitBody(AnnotatedString(raw), emptyList())
    // Compose's conversion drops the address of a picture, the platform's keeps it.
    // Both leave one OBJECT_CHAR per object, in the same order.
    return splitBody(AnnotatedString.fromHtml(raw), HtmlCompat.fromHtml(raw, HtmlCompat.FROM_HTML_MODE_COMPACT).inlineImages())
}

/**
 * Splits [text] at its [OBJECT_CHAR]s, replacing the nth one with the nth of
 * [images]. One without a picture (null or missing) is dropped.
 */
fun splitBody(text: AnnotatedString, images: List<InlineImage?>): BodyContent {
    val blocks = mutableListOf<BodyBlock>()
    var pending = AnnotatedString("")
    fun flush() {
        val start = pending.text.indexOfFirst { !it.isWhitespace() }
        if (start >= 0) blocks += BodyBlock.Text(pending.subSequence(start, pending.text.indexOfLast { !it.isWhitespace() } + 1))
        pending = AnnotatedString("")
    }

    var unknown = false
    var start = 0
    var n = 0
    while (true) {
        val end = text.text.indexOf(OBJECT_CHAR, start).let { if (it < 0) text.length else it }
        pending += text.subSequence(start, end)
        if (end == text.length) break
        val image = images.getOrNull(n++)
        if (image == null) {
            unknown = true
        } else {
            flush()
            blocks += BodyBlock.Image(image)
        }
        start = end + 1
    }
    flush()
    return BodyContent(blocks, unknown)
}

/** The picture of each [OBJECT_CHAR] of converted HTML, in order; null for one that can't be loaded. */
fun Spanned.inlineImages(): List<InlineImage?> = indices.filter { this[it] == OBJECT_CHAR }.map { i ->
    imageUri(getSpans(i, i + 1, ImageSpan::class.java).firstOrNull()?.source)?.let { uri ->
        val link = getSpans(i, i + 1, URLSpan::class.java).firstOrNull()?.url
        InlineImage(uri, link?.takeIf(::isWebUri))
    }
}

/** The `src` of an `<img>` as an address the app can load, or null. Plain HTTP is upgraded, as browsers do. */
fun imageUri(src: String?): String? {
    val s = src?.trim().orEmpty()
    return when {
        s.startsWith("https://", ignoreCase = true) || s.startsWith("data:image/", ignoreCase = true) -> s
        s.startsWith("http://", ignoreCase = true) -> "https://" + s.drop("http://".length)
        s.startsWith("//") -> "https:$s"
        else -> null
    }
}

/** Whether [uri] opens in a browser, unlike the picture data of a `data:` address. */
fun isWebUri(uri: String): Boolean = Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(uri)

internal fun looksLikeHtml(s: String) =
    Regex("<(p|br|div|span|a|b|i|strong|em|ul|ol|li|h[1-6]|img)\\b", RegexOption.IGNORE_CASE).containsMatchIn(s)
