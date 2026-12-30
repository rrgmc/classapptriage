package com.rrgmc.classapptriage.ui.rules

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SameLabelTest {
    @Test
    fun ignoresCaseAccentsAndSpaces() {
        assertTrue(sameLabel("alimentacao ", "Alimentação"))
        assertFalse(sameLabel("Alimentação", "Alimentação infantil"))
        assertFalse(sameLabel("Rotina", ""))
    }
}
