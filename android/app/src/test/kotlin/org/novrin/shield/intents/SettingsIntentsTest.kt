package org.novrin.shield.intents

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.novrin.shield.checkup.SettingsTarget

class SettingsIntentsTest {
    @Test
    fun `every settings target has a Settings action`() {
        assertEquals(SettingsTarget.entries.toSet(), SETTINGS_ACTIONS.keys)
        for ((target, action) in SETTINGS_ACTIONS) {
            assertTrue(action.startsWith("android.settings."), "$target -> $action")
        }
    }
}
