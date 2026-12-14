package org.novrin.shield.ui

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.novrin.shield.checkup.CheckId

/** The scan sequence: every check active then resolved, in order, with the tokens' waits (none without motion). */
class RevealStepsTest {
    private val report = Samples.mixed

    @Test
    fun `each check is shown active then resolved, in order, with the ones before it finished`() {
        val states = revealSteps(report, motion = true).map { it.first }
        val n = CheckId.entries.size
        assertEquals((0 until n).flatMap { listOf(it to false, it to true) }, states.map { it.active to it.activeResolved })
        states.forEach { s ->
            assertEquals(true, s.running)
            assertEquals(report.results[s.active], s.activeResult)
            assertEquals(report.results.take(s.active), s.finished)
        }
    }

    @Test
    fun `with motion the waits follow the tokens, without motion they are all zero and the order is kept`() {
        val timed = revealSteps(report, motion = true)
        val n = CheckId.entries.size
        assertEquals(listOf(500L, 700L) + List(n - 1) { listOf(560L, 700L) }.flatten(), timed.map { it.second })
        val still = revealSteps(report, motion = false)
        assertEquals(List(2 * n) { 0L }, still.map { it.second })
        assertEquals(timed.map { it.first }, still.map { it.first })
    }
}
