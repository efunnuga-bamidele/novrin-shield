package org.novrin.shield.checkup

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.EnumSource

class ScoreTest {
    private fun scoreOf(facts: DeviceFacts) = Checkup.run(facts).score

    @Test
    fun `weights cover every check and add up to 100`() {
        assertEquals(CheckId.entries.toSet(), ScoreRules.WEIGHTS.keys)
        assertEquals(100, ScoreRules.WEIGHTS.values.sum())
    }

    @Test
    fun `the weights are the documented ones`() {
        assertEquals(
            mapOf(
                CheckId.SCREEN_LOCK to 25, CheckId.SECURITY_PATCH to 20, CheckId.DEVELOPER_OPTIONS to 10,
                CheckId.INSTALL_APPS to 10, CheckId.ACCESSIBILITY to 10, CheckId.RISKY_PERMISSIONS to 10,
                CheckId.PRIVATE_DNS to 10, CheckId.DEVICE_ADMIN to 5,
            ),
            ScoreRules.WEIGHTS,
        )
    }

    @Test
    fun `nothing to fix scores 100, good`() {
        assertEquals(Score(100, Band.GOOD, attention = 0, unknown = 0), scoreOf(allOk()))
    }

    @ParameterizedTest
    @EnumSource(CheckId::class)
    fun `a check needing attention takes off exactly its weight`(id: CheckId) {
        val score = scoreOf(attentionFor(id))
        assertEquals(100 - ScoreRules.WEIGHTS.getValue(id), score.value)
        assertEquals(1, score.attention)
    }

    @ParameterizedTest
    @EnumSource(CheckId::class)
    fun `an unknown check does not lower the score and is counted as unknown`(id: CheckId) {
        val score = scoreOf(unknownFor(id))
        assertEquals(100, score.value)
        assertEquals(1, score.unknown)
        assertEquals(0, score.attention)
    }

    @ParameterizedTest
    @EnumSource(CheckId::class)
    fun `hiding a check that needs attention never lowers the score`(id: CheckId) {
        val withProblem = attentionFor(CheckId.SCREEN_LOCK)
        val hidden = when (id) {
            CheckId.SCREEN_LOCK -> withProblem.copy(screenLockSecure = null)
            else -> unknownFor(id).copy(screenLockSecure = false)
        }
        assertTrue(scoreOf(hidden).value!! >= scoreOf(withProblem).value!!, "$id")
    }

    @Test
    fun `everything hidden gives no score and no band`() {
        val score = scoreOf(allUnknown())
        assertNull(score.value)
        assertNull(score.band)
        assertEquals(CheckId.entries.size, score.unknown)
    }

    @Test
    fun `every check needing attention scores 0, needs attention`() {
        val facts = DeviceFacts(
            screenLockSecure = false, patchDate = TODAY.minusYears(2), today = TODAY,
            developerOptions = true, adbEnabled = true,
            installerApps = listOf(SOME_APP), accessibilityApps = listOf(SOME_APP), deviceAdminApps = listOf(SOME_APP),
            riskyPermissionApps = listOf(RiskyApp(SOME_APP, setOf(RiskyPermission.READ_CALL_LOG))),
            privateDns = PrivateDns(PrivateDnsMode.OFF, null),
        )
        assertEquals(Score(0, Band.NEEDS_ATTENTION, attention = 8, unknown = 0), scoreOf(facts))
    }

    @Test
    fun `band boundaries mirror the desktop colours`() {
        assertEquals(Band.GOOD, ScoreRules.band(100))
        assertEquals(Band.GOOD, ScoreRules.band(80))
        assertEquals(Band.FAIR, ScoreRules.band(79))
        assertEquals(Band.FAIR, ScoreRules.band(50))
        assertEquals(Band.NEEDS_ATTENTION, ScoreRules.band(49))
        assertEquals(Band.NEEDS_ATTENTION, ScoreRules.band(0))
    }

    @Test
    fun `screen lock off alone lands in fair`() {
        // 100 - 25 = 75
        assertEquals(Score(75, Band.FAIR, attention = 1, unknown = 0), scoreOf(attentionFor(CheckId.SCREEN_LOCK)))
    }

    @Test
    fun `screen lock and patch both needing attention land in fair at 55, adding developer options drops below 50`() {
        val two = allOk().copy(screenLockSecure = false, patchDate = TODAY.minusDays(200))
        assertEquals(Score(55, Band.FAIR, 2, 0), scoreOf(two))
        assertEquals(Score(45, Band.NEEDS_ATTENTION, 3, 0), scoreOf(two.copy(adbEnabled = true)))
    }
}
