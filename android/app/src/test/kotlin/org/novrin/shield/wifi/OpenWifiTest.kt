package org.novrin.shield.wifi

import android.net.wifi.WifiInfo
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class OpenWifiTest {
    private val s = 31 // Android 12, the first with WifiInfo.getCurrentSecurityType()

    @Test
    fun `a network with no security is open`() {
        assertEquals(WifiOpenness.OPEN, OpenWifi.openness(s, WifiInfo.SECURITY_TYPE_OPEN))
    }

    @Test
    fun `OWE (Enhanced Open) is encrypted, so not open`() {
        assertEquals(WifiOpenness.NOT_OPEN, OpenWifi.openness(s, WifiInfo.SECURITY_TYPE_OWE))
    }

    @Test
    fun `password and enterprise networks are not open`() {
        for (type in listOf(
            WifiInfo.SECURITY_TYPE_WEP, WifiInfo.SECURITY_TYPE_PSK, WifiInfo.SECURITY_TYPE_SAE,
            WifiInfo.SECURITY_TYPE_EAP, WifiInfo.SECURITY_TYPE_EAP_WPA3_ENTERPRISE, WifiInfo.SECURITY_TYPE_PASSPOINT_R3,
        )) {
            assertEquals(WifiOpenness.NOT_OPEN, OpenWifi.openness(s, type), "security type $type")
        }
    }

    @Test
    fun `an unknown or missing security type is unknown`() {
        assertEquals(WifiOpenness.UNKNOWN, OpenWifi.openness(s, WifiInfo.SECURITY_TYPE_UNKNOWN))
        assertEquals(WifiOpenness.UNKNOWN, OpenWifi.openness(s, null))
        assertEquals(WifiOpenness.UNKNOWN, OpenWifi.openness(35, -7))
    }

    @Test
    fun `before Android 12 the type is never read, so it is unknown`() {
        assertEquals(WifiOpenness.UNKNOWN, OpenWifi.openness(30, WifiInfo.SECURITY_TYPE_OPEN))
        assertEquals(WifiOpenness.UNKNOWN, OpenWifi.openness(29, WifiInfo.SECURITY_TYPE_OPEN))
    }

    @Test
    fun `the open and OWE values match Android's`() {
        assertEquals(WifiInfo.SECURITY_TYPE_OPEN, OpenWifi.SECURITY_TYPE_OPEN)
        assertEquals(WifiInfo.SECURITY_TYPE_OWE, OpenWifi.SECURITY_TYPE_OWE)
    }
}
