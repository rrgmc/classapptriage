package com.rrgmc.classapptriage.updates

import org.junit.Assert.assertEquals
import org.junit.Test

class PlainNotesTest {
    @Test
    fun removesTheMarksOfMarkdown() {
        val notes = """
            ### Added

            - **Android:** a `Share` button. See [the guide](https://example.com/guide).
              - Nested, with 2 * 3 - 1.
        """.trimIndent()
        assertEquals(
            "Added\n\n• Android: a Share button. See the guide.\n  • Nested, with 2 * 3 - 1.",
            plainNotes(notes),
        )
    }

    @Test
    fun cutsVeryLongNotes() = assertEquals(20_001, plainNotes("x".repeat(30_000)).length)
}
