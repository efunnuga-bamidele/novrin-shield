package org.novrin.shield.intents

import android.provider.Settings
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.novrin.shield.checkup.SettingsTarget

class SettingsIntentsTest {
    private val expected: Map<SettingsTarget, String> = mapOf(
        SettingsTarget.SECURITY to Settings.ACTION_SECURITY_SETTINGS,
        SettingsTarget.SYSTEM_UPDATE to Settings.ACTION_DEVICE_INFO_SETTINGS,
        SettingsTarget.DEVELOPER_OPTIONS to Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS,
        SettingsTarget.INSTALL_UNKNOWN_APPS to Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
        SettingsTarget.ACCESSIBILITY to Settings.ACTION_ACCESSIBILITY_SETTINGS,
        SettingsTarget.DEVICE_ADMIN to Settings.ACTION_SECURITY_SETTINGS,
        SettingsTarget.APPS to Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS,
        SettingsTarget.PRIVATE_DNS to Settings.ACTION_WIRELESS_SETTINGS,
    )

    @Test
    fun `every settings target opens its exact Settings action`() {
        assertEquals(SettingsTarget.entries.toSet(), expected.keys)
        assertEquals(expected, SETTINGS_ACTIONS)
    }
}
