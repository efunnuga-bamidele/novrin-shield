package org.novrin.shield.checkup

import java.io.File
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** The check engine stays plain Kotlin, so every rule runs as a JVM unit test. */
class NoAndroidImportsTest {
    private val androidReference = Regex("""(^|[^\w.])(androidx?|com\.android|dalvik)\.\w""")

    @Test
    fun `the checkup sources use no Android types`() {
        val dir = File(System.getProperty("novrin.checkupSources") ?: error("novrin.checkupSources is not set"))
        val sources = dir.walkTopDown().filter { it.isFile && it.extension == "kt" }.toList()
        assertTrue(sources.size >= 4, "expected the checkup sources in $dir, found ${sources.size}")
        val offending = sources.flatMap { file ->
            file.readLines().mapIndexedNotNull { i, line ->
                val code = line.substringBefore("//")
                if (androidReference.containsMatchIn(code)) "${file.name}:${i + 1}: ${line.trim()}" else null
            }
        }
        assertEquals(emptyList<String>(), offending)
    }
}
