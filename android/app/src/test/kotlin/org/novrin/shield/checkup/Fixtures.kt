package org.novrin.shield.checkup

import java.time.LocalDate

val TODAY: LocalDate = LocalDate.of(2026, 12, 13)

val SOME_APP = AppRef("com.example.tool", "Example Tool")
val OTHER_APP = AppRef("com.example.alpha", "Alpha")

/** A phone where every check is OK. */
fun allOk() = DeviceFacts(
    screenLockSecure = true,
    patchDate = TODAY.minusDays(30),
    today = TODAY,
    developerOptions = false,
    adbEnabled = false,
    installerApps = emptyList(),
    accessibilityApps = emptyList(),
    deviceAdminApps = emptyList(),
    riskyPermissionApps = emptyList(),
    privateDns = PrivateDns(PrivateDnsMode.HOSTNAME, "dns.quad9.net"),
)

/** A phone where every fact is hidden. */
fun allUnknown() = DeviceFacts(null, null, TODAY, null, null, null, null, null, null, null)

/** Facts that make [id] need attention, every other check OK. */
fun attentionFor(id: CheckId): DeviceFacts = when (id) {
    CheckId.SCREEN_LOCK -> allOk().copy(screenLockSecure = false)
    CheckId.SECURITY_PATCH -> allOk().copy(patchDate = TODAY.minusDays(400))
    CheckId.DEVELOPER_OPTIONS -> allOk().copy(developerOptions = true, adbEnabled = true)
    CheckId.INSTALL_APPS -> allOk().copy(installerApps = listOf(SOME_APP))
    CheckId.ACCESSIBILITY -> allOk().copy(accessibilityApps = listOf(SOME_APP))
    CheckId.DEVICE_ADMIN -> allOk().copy(deviceAdminApps = listOf(SOME_APP))
    CheckId.RISKY_PERMISSIONS -> allOk().copy(riskyPermissionApps = listOf(RiskyApp(SOME_APP, setOf(RiskyPermission.READ_SMS))))
    CheckId.PRIVATE_DNS -> allOk().copy(privateDns = PrivateDns(PrivateDnsMode.OFF, null))
}

/** Facts that hide [id], every other check OK. */
fun unknownFor(id: CheckId): DeviceFacts = when (id) {
    CheckId.SCREEN_LOCK -> allOk().copy(screenLockSecure = null)
    CheckId.SECURITY_PATCH -> allOk().copy(patchDate = null)
    CheckId.DEVELOPER_OPTIONS -> allOk().copy(developerOptions = null, adbEnabled = null)
    CheckId.INSTALL_APPS -> allOk().copy(installerApps = null)
    CheckId.ACCESSIBILITY -> allOk().copy(accessibilityApps = null)
    CheckId.DEVICE_ADMIN -> allOk().copy(deviceAdminApps = null)
    CheckId.RISKY_PERMISSIONS -> allOk().copy(riskyPermissionApps = null)
    CheckId.PRIVATE_DNS -> allOk().copy(privateDns = null)
}
