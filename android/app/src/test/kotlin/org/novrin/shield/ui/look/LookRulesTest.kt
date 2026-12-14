package org.novrin.shield.ui.look

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class LookRulesTest {
    @Test
    fun `a single word of nine or more letters drops to 12 sp on one line`() {
        assertEquals(ActionLabelFit(12f, -0.01f, 1, false), actionLabelFit("Disconnect"))
    }

    @Test
    fun `short words and several words keep 14 sp and wrap to two lines`() {
        assertEquals(ActionLabelFit(14f, 0f, 2, true), actionLabelFit("Connect"))
        assertEquals(ActionLabelFit(14f, 0f, 2, true), actionLabelFit("Check again"))
        assertEquals(ActionLabelFit(14f, 0f, 2, true), actionLabelFit("Cancel"))
    }

    @Test
    fun `an animator duration scale of 0 turns motion off`() {
        assertFalse(motionEnabled(0f))
        assertTrue(motionEnabled(1f))
        assertTrue(motionEnabled(.5f))
    }

    @Test
    fun `the score counts up with a cubic ease-out and lands on the score`() {
        assertEquals(0, countUpNumber(60, 0f))
        assertEquals(53, countUpNumber(60, .5f)) // 60 * (1 - .5^3) = 52.5
        assertEquals(60, countUpNumber(60, 1f))
        assertEquals(60, countUpNumber(60, 2f))
    }
}
