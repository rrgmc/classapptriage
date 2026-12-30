package com.rrgmc.classapptriage.ui.messages

import com.rrgmc.classapptriage.api.Message
import org.junit.Assert.assertEquals
import org.junit.Test

class UnsupportedTest {
    @Test
    fun listsUnsupportedFromCounts() {
        assertEquals(emptyList<UnsupportedContent>(), unsupportedContent(null))
        assertEquals(emptyList<UnsupportedContent>(), unsupportedContent(Message(reportsCount = 1, filesCount = 2)))
        assertEquals(
            listOf(UnsupportedContent.SURVEY, UnsupportedContent.CHARGE),
            unsupportedContent(Message(chargesCount = 1, surveysCount = 2)),
        )
        assertEquals(
            listOf(UnsupportedContent.CHARGE),
            unsupportedContent(Message(chargesCount = 1, surveysCount = 2), pollsShown = true),
        )
    }
}
