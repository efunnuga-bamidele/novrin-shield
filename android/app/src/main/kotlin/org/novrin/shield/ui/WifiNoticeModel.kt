package org.novrin.shield.ui

/**
 * What the open Wi-Fi notice's switch and warning show, apart from Android: [on] is the saved
 * switch, [notificationsOff] means Android will not show the notice (refused, or turned off while
 * the notice is on), and the warning then offers the notification settings.
 */
data class WifiNoticeModel(val on: Boolean, val notificationsOff: Boolean) {
    /** The notice is set to [value]; the warning shows if it is on and notifications are not allowed. */
    fun applied(value: Boolean, notificationsAllowed: Boolean) =
        WifiNoticeModel(on = value, notificationsOff = value && !notificationsAllowed)

    /** The notification request was answered. A refusal keeps the switch as it is and shows the warning. */
    fun answered(granted: Boolean, notificationsAllowed: Boolean) =
        if (granted) applied(true, notificationsAllowed) else copy(notificationsOff = true)

    /**
     * The app is back in front, perhaps from the notification settings. Allowed clears the warning; not
     * allowed keeps it if it was shown, and shows it if the notice is on.
     */
    fun resumed(notificationsAllowed: Boolean) =
        copy(notificationsOff = !notificationsAllowed && (notificationsOff || on))
}
