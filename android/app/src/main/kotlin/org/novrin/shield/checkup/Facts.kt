package org.novrin.shield.checkup

import java.time.LocalDate

// What the Android readers (org.novrin.shield.facts) found on the phone. Plain Kotlin, no Android
// types, so every rule is a JVM unit test. A null fact means Android would not tell us: its check
// shows as unknown and never lowers the score.
data class DeviceFacts(
    /** A PIN, pattern or password is set (KeyguardManager.isDeviceSecure). */
    val screenLockSecure: Boolean?,
    /** The installed security patch level (Build.VERSION.SECURITY_PATCH). */
    val patchDate: LocalDate?,
    /** The day the check-up runs; the patch age is counted up to it. */
    val today: LocalDate,
    val developerOptions: Boolean?,
    val adbEnabled: Boolean?,
    /** Apps (not part of the system) allowed to install other apps. */
    val installerApps: List<AppRef>?,
    /** Apps (not part of the system) with an accessibility service turned on. */
    val accessibilityApps: List<AppRef>?,
    /** Apps (not part of the system) that are an active device admin. */
    val deviceAdminApps: List<AppRef>?,
    /** Apps (not part of the system) granted at least one risky permission, with which ones. */
    val riskyPermissionApps: List<RiskyApp>?,
    val privateDns: PrivateDns?,
)

/** An installed app: its package name (for its app-details page) and its label. */
data class AppRef(val packageName: String, val label: String)

data class RiskyApp(val app: AppRef, val permissions: Set<RiskyPermission>)

/** The runtime permissions the check-up looks at (the readers map them to Android's names). */
enum class RiskyPermission { READ_SMS, RECEIVE_SMS, SEND_SMS, READ_CALL_LOG, ACCESS_BACKGROUND_LOCATION, CAMERA, RECORD_AUDIO }

/** Private DNS as Settings shows it: Off, Automatic, or a provider hostname. */
data class PrivateDns(val mode: PrivateDnsMode, val host: String?)

enum class PrivateDnsMode { OFF, AUTOMATIC, HOSTNAME }
