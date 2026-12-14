package org.novrin.shield.ui

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class WifiNoticeModelTest {
    private val off = WifiNoticeModel(on = false, notificationsOff = false)

    @Test
    fun `a refused request shows the warning and keeps the switch off`() {
        assertEquals(WifiNoticeModel(on = false, notificationsOff = true), off.answered(granted = false, notificationsAllowed = false))
    }

    @Test
    fun `the warning stays after resume while notifications are still off`() {
        val denied = off.answered(granted = false, notificationsAllowed = false)
        assertEquals(denied, denied.resumed(notificationsAllowed = false))
    }

    @Test
    fun `enabling notifications in Settings clears the warning on resume`() {
        val denied = off.answered(granted = false, notificationsAllowed = false)
        assertEquals(WifiNoticeModel(on = false, notificationsOff = false), denied.resumed(notificationsAllowed = true))
    }

    @Test
    fun `turning notifications off in Settings while the notice is on shows the warning on resume`() {
        val on = off.applied(true, notificationsAllowed = true)
        assertEquals(WifiNoticeModel(on = true, notificationsOff = true), on.resumed(notificationsAllowed = false))
    }

    @Test
    fun `a granted request turns the notice on without a warning`() {
        assertEquals(WifiNoticeModel(on = true, notificationsOff = false), off.answered(granted = true, notificationsAllowed = true))
    }
}
