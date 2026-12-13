package org.novrin.shield.wifi

/** Whether a joined Wi-Fi network is open. UNKNOWN never raises a notice: no false alarms. */
enum class WifiOpenness { OPEN, NOT_OPEN, UNKNOWN }

/**
 * The open-network decision, from WifiInfo.getCurrentSecurityType() (Android 12, API 31, and later).
 * Plain Kotlin so it is a JVM unit test; the values mirror WifiInfo's (pinned by OpenWifiTest).
 *
 * Only SECURITY_TYPE_OPEN is open. OWE ("Enhanced Open") has no password but encrypts the link, so it
 * is not open. Before API 31 there is no public way to read the type without location access, and a
 * negative value is Android's SECURITY_TYPE_UNKNOWN (or a type it hid): both are unknown.
 */
object OpenWifi {
    const val SECURITY_TYPE_OPEN = 0
    const val SECURITY_TYPE_OWE = 6
    const val FIRST_SDK = 31

    fun openness(sdkInt: Int, securityType: Int?): WifiOpenness = when {
        sdkInt < FIRST_SDK || securityType == null || securityType < 0 -> WifiOpenness.UNKNOWN
        securityType == SECURITY_TYPE_OPEN -> WifiOpenness.OPEN
        else -> WifiOpenness.NOT_OPEN
    }
}
