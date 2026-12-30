package com.rrgmc.classapptriage.ui.messages

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MessageContentTest {
    private val flyer = InlineImage("https://example.com/flyer.png")
    private val logo = InlineImage("https://example.com/logo.png", link = "https://example.com/")

    private fun text(s: String) = BodyBlock.Text(AnnotatedString(s))

    @Test
    fun keepsPicturesInReadingOrder() {
        val body = splitBody(AnnotatedString("Hello\n\n\uFFFC\n\nBye\n\uFFFC\n"), listOf(flyer, logo))
        assertEquals(listOf(text("Hello"), BodyBlock.Image(flyer), text("Bye"), BodyBlock.Image(logo)), body.blocks)
        assertFalse(body.hasUnknownObjects)
    }

    @Test
    fun showsABodyThatIsOnlyAPicture() {
        assertEquals(listOf(BodyBlock.Image(flyer)), splitBody(AnnotatedString("\uFFFC\n\n"), listOf(flyer)).blocks)
    }

    @Test
    fun dropsUnknownObjectsKeepingStyles() {
        val s = buildAnnotatedString {
            append("Pay \uFFFC")
            withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append("now") }
            append("\uFFFC")
        }
        val body = splitBody(s, listOf(null))
        assertTrue(body.hasUnknownObjects)
        val out = (body.blocks.single() as BodyBlock.Text).text
        assertEquals("Pay now", out.text)
        assertEquals(1, out.spanStyles.size)
        assertEquals(4, out.spanStyles[0].start)
        assertEquals(7, out.spanStyles[0].end)
    }

    @Test
    fun hasNoBlocksWhenBlank() {
        assertEquals(BodyContent(emptyList(), false), splitBody(AnnotatedString(" \n\u00A0"), emptyList()))
    }

    @Test
    fun readsPictureAddresses() {
        assertEquals("https://example.com/a.png", imageUri(" https://example.com/a.png "))
        assertEquals("https://example.com/a.png", imageUri("http://example.com/a.png"))
        assertEquals("https://example.com/a.png", imageUri("//example.com/a.png"))
        assertEquals("data:image/png;base64,AAAA", imageUri("data:image/png;base64,AAAA"))
        assertNull(imageUri("file:///data/a.png"))
        assertNull(imageUri("cid:1"))
        assertNull(imageUri(null))
    }

    @Test
    fun recognizesHtml() {
        assertTrue(looksLikeHtml("<img src=\"https://example.com/a.png\">"))
        assertFalse(looksLikeHtml("1 < 2, <imagine>"))
    }
}
