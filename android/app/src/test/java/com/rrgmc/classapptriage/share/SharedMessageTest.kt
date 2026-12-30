package com.rrgmc.classapptriage.share

import com.rrgmc.classapptriage.api.Report
import com.rrgmc.classapptriage.api.ReportResult
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneId
import java.util.Locale

class SharedMessageTest {
    @Test
    fun writesPlainText() {
        val m = SharedMessage(
            title = "Field trip",
            sender = "School",
            date = "Jan 2",
            body = "Bring water.\n\n\n\nBe early.\n",
            reports = listOf(Report(1, "Day", listOf(ReportResult(name = "Lunch", value = JsonPrimitive("Ate well"))))),
            footer = listOf("Attachments: map.pdf"),
        )
        assertEquals(
            "Field trip\nSchool · Jan 2\n\nBring water.\n\nBe early.\n\nDay\nLunch: Ate well\n\nAttachments: map.pdf",
            m.plainText(),
        )
    }

    @Test
    fun leavesOutEmptyParts() {
        assertEquals("Hi\nSchool", SharedMessage("Hi", "School", "", "", emptyList(), emptyList()).plainText())
    }

    @Test
    fun formatsDates() {
        val zone = ZoneId.of("America/Sao_Paulo")
        assertTrue(formatDateTime("2026-01-02T15:30:00Z", Locale.US, zone).startsWith("Jan 2, 2026, 12:30"))
        assertEquals("", formatDateTime(null, Locale.US, zone))
        assertEquals("", formatDateTime("soon", Locale.US, zone))
    }

    @Test
    fun writesOnlyHiddenLinkAddresses() {
        assertEquals("https://example.com/form", linkAddress("click here", "https://example.com/form"))
        assertNull(linkAddress("www.example.com", "https://example.com/"))
        assertNull(linkAddress("a@example.com", "mailto:a@example.com"))
        assertEquals("a@example.com", linkAddress("Write to us", "mailto:a@example.com"))
        assertNull(linkAddress("nothing", ""))
    }

    @Test
    fun makesSafeUniqueFileNames() {
        val taken = mutableSetOf<String>()
        assertEquals("map.pdf", shareFileName("map.pdf", "file", "pdf", taken))
        assertEquals("MAP (2).pdf", shareFileName("MAP.pdf", "file", "pdf", taken))
        assertEquals("_.._etc_passwd", shareFileName("../../etc/passwd", "file", null, taken))
        assertEquals("file.jpg", shareFileName("..", "file", "jpg", taken))
        assertEquals("photo.jpg", shareFileName("photo.png", "file", "jpg", taken, replaceExtension = true))
        assertEquals("notes.txt", shareFileName("notes", "file", "txt", taken))
        assertTrue(shareFileName("x".repeat(500) + ".pdf", "file", null, taken).length < 80)
    }

    @Test
    fun namesFilesAfterTitles() {
        assertEquals("Reunião de pais 3 4 às 19h", titleFileName("Reunião de pais: 3/4, às 19h!"))
        assertEquals("", titleFileName("?!"))
    }

    @Test
    fun findsCommonMimeType() {
        assertEquals("application/pdf", commonMimeType(listOf("application/pdf", "application/pdf")))
        assertEquals("image/*", commonMimeType(listOf("image/png", "image/jpeg")))
        assertEquals("*/*", commonMimeType(listOf("image/png", "application/pdf")))
    }
}
