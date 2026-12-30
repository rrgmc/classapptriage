package com.rrgmc.classapptriage.data

import com.rrgmc.classapp.triage.Config
import com.rrgmc.classapp.triage.Rule
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The rules that installed apps have saved must keep loading. The files are the
 * output of version 0.8.1, the last one with a rule engine of its own.
 */
class RulesFileTest {
    private fun read(name: String) = checkNotNull(javaClass.getResource("/$name")) { name }.readText().trim()

    @Test
    fun loadsEveryFieldSavedByOldVersions() {
        val expected = Config(
            important = listOf(
                Rule(name = "urgent \"now\"", summaryContains = listOf("urgente", "atenção")),
                Rule(
                    name = "",
                    labels = listOf("Direção"),
                    labelIds = listOf(7),
                    senders = listOf("Secretaria"),
                    senderIds = listOf(9_000_000_000),
                    summaryPrefixes = listOf("Reunião"),
                    summaryContains = listOf("pais"),
                ),
            ),
            routine = listOf(Rule(name = "sem campos"), Rule(name = "meals", labels = listOf("Alimentação", "Lanche"))),
        )
        assertEquals(expected, Config.fromJson(read("rules-0.8.1.json")))
    }

    @Test
    fun loadsDefaultRulesSavedByOldVersions() {
        assertEquals(Config.default(), Config.fromJson(read("rules-0.8.1-default.json")))
    }

    @Test
    fun writesTheSameFile() {
        for (name in listOf("rules-0.8.1.json", "rules-0.8.1-default.json")) {
            assertEquals(read(name), Config.fromJson(read(name)).toJson())
        }
    }
}
