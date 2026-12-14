package org.novrin.shield.checkup

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.EnumSource

class CheckRulesTest {
    private fun status(id: CheckId, facts: DeviceFacts) = Checkup.check(id, facts).status

    @ParameterizedTest
    @EnumSource(CheckId::class)
    fun `every check is OK on a phone with nothing to fix`(id: CheckId) {
        val result = Checkup.check(id, allOk())
        assertEquals(Status.OK, result.status)
        assertEquals(id, result.id)
    }

    @ParameterizedTest
    @EnumSource(CheckId::class)
    fun `every check needs attention when its fact says so`(id: CheckId) {
        assertEquals(Status.ATTENTION, status(id, attentionFor(id)))
    }

    @ParameterizedTest
    @EnumSource(CheckId::class)
    fun `every check is unknown when Android hides its fact`(id: CheckId) {
        val result = Checkup.check(id, unknownFor(id))
        assertEquals(Status.UNKNOWN, result.status)
        assertEquals(Detail.None, result.details)
        assertEquals(emptyList<AppFinding>(), result.apps)
    }

    @Test
    fun `each check opens the settings page that fixes it`() {
        val expected = mapOf(
            CheckId.SCREEN_LOCK to SettingsTarget.SECURITY,
            CheckId.SECURITY_PATCH to SettingsTarget.SYSTEM_UPDATE,
            CheckId.DEVELOPER_OPTIONS to SettingsTarget.DEVELOPER_OPTIONS,
            CheckId.INSTALL_APPS to SettingsTarget.INSTALL_UNKNOWN_APPS,
            CheckId.ACCESSIBILITY to SettingsTarget.ACCESSIBILITY,
            CheckId.DEVICE_ADMIN to SettingsTarget.DEVICE_ADMIN,
            CheckId.RISKY_PERMISSIONS to SettingsTarget.APPS,
            CheckId.PRIVATE_DNS to SettingsTarget.PRIVATE_DNS,
        )
        for ((id, target) in expected) {
            assertEquals(target, Checkup.check(id, allOk()).action, "$id")
            assertEquals(target, Checkup.check(id, unknownFor(id)).action, "$id when unknown")
        }
    }

    @Test
    fun `run lists every check once, in order`() {
        assertEquals(CheckId.entries.toList(), Checkup.run(allOk()).results.map { it.id })
    }

    // Security patch age: up to PATCH_MAX_AGE_DAYS days is OK, one day more needs attention.
    @Test
    fun `a patch exactly the maximum age is OK`() {
        val result = Checkup.check(CheckId.SECURITY_PATCH, allOk().copy(patchDate = TODAY.minusDays(ScoreRules.PATCH_MAX_AGE_DAYS)))
        assertEquals(Status.OK, result.status)
        assertEquals(Detail.PatchAge(TODAY.minusDays(90), 90, 90), result.details)
    }

    @Test
    fun `a patch one day past the maximum age needs attention`() {
        val result = Checkup.check(CheckId.SECURITY_PATCH, allOk().copy(patchDate = TODAY.minusDays(ScoreRules.PATCH_MAX_AGE_DAYS + 1)))
        assertEquals(Status.ATTENTION, result.status)
        assertEquals(Detail.PatchAge(TODAY.minusDays(91), 91, 90), result.details)
    }

    @Test
    fun `a patch dated today is OK`() {
        assertEquals(Status.OK, status(CheckId.SECURITY_PATCH, allOk().copy(patchDate = TODAY)))
    }

    @Test
    fun `a patch dated after today (clock behind) is OK with age zero`() {
        val result = Checkup.check(CheckId.SECURITY_PATCH, allOk().copy(patchDate = TODAY.plusDays(10)))
        assertEquals(Status.OK, result.status)
        assertEquals(0L, (result.details as Detail.PatchAge).ageDays)
    }

    @Test
    fun `the maximum patch age is 90 days`() {
        assertEquals(90L, ScoreRules.PATCH_MAX_AGE_DAYS)
    }

    // Developer options and USB debugging.
    @Test
    fun `developer options on with USB debugging off still needs attention`() {
        assertEquals(Status.ATTENTION, status(CheckId.DEVELOPER_OPTIONS, allOk().copy(developerOptions = true, adbEnabled = false)))
    }

    @Test
    fun `USB debugging on needs attention even when developer options cannot be read`() {
        val result = Checkup.check(CheckId.DEVELOPER_OPTIONS, allOk().copy(developerOptions = null, adbEnabled = true))
        assertEquals(Status.ATTENTION, result.status)
        assertEquals(Detail.DeveloperSettings(null, true), result.details)
    }

    @Test
    fun `developer options off but USB debugging hidden is unknown`() {
        assertEquals(Status.UNKNOWN, status(CheckId.DEVELOPER_OPTIONS, allOk().copy(developerOptions = false, adbEnabled = null)))
    }

    @Test
    fun `developer settings both off carry their state`() {
        assertEquals(Detail.DeveloperSettings(false, false), Checkup.check(CheckId.DEVELOPER_OPTIONS, allOk()).details)
    }

    // App lists.
    @Test
    fun `app findings are listed by label`() {
        val result = Checkup.check(CheckId.INSTALL_APPS, allOk().copy(installerApps = listOf(SOME_APP, OTHER_APP)))
        assertEquals(listOf(AppFinding(OTHER_APP), AppFinding(SOME_APP)), result.apps)
    }

    @Test
    fun `accessibility and device admin list their apps`() {
        assertEquals(listOf(AppFinding(SOME_APP)), Checkup.check(CheckId.ACCESSIBILITY, attentionFor(CheckId.ACCESSIBILITY)).apps)
        assertEquals(listOf(AppFinding(SOME_APP)), Checkup.check(CheckId.DEVICE_ADMIN, attentionFor(CheckId.DEVICE_ADMIN)).apps)
    }

    // Risky permissions.
    @Test
    fun `each SMS, call log or background location permission needs attention`() {
        for (p in listOf(RiskyPermission.READ_SMS, RiskyPermission.RECEIVE_SMS, RiskyPermission.SEND_SMS,
            RiskyPermission.READ_CALL_LOG, RiskyPermission.ACCESS_BACKGROUND_LOCATION)) {
            val facts = allOk().copy(riskyPermissionApps = listOf(RiskyApp(SOME_APP, setOf(p))))
            assertEquals(Status.ATTENTION, status(CheckId.RISKY_PERMISSIONS, facts), "$p")
        }
    }

    @Test
    fun `camera and microphone holders are listed but alone stay OK`() {
        val facts = allOk().copy(riskyPermissionApps = listOf(RiskyApp(SOME_APP, setOf(RiskyPermission.CAMERA, RiskyPermission.RECORD_AUDIO))))
        val result = Checkup.check(CheckId.RISKY_PERMISSIONS, facts)
        assertEquals(Status.OK, result.status)
        assertEquals(listOf(AppFinding(SOME_APP, setOf(RiskyPermission.CAMERA, RiskyPermission.RECORD_AUDIO))), result.apps)
    }

    @Test
    fun `apps holding no risky permission are not listed`() {
        val facts = allOk().copy(riskyPermissionApps = listOf(RiskyApp(SOME_APP, emptySet()), RiskyApp(OTHER_APP, setOf(RiskyPermission.SEND_SMS))))
        val result = Checkup.check(CheckId.RISKY_PERMISSIONS, facts)
        assertEquals(listOf(AppFinding(OTHER_APP, setOf(RiskyPermission.SEND_SMS))), result.apps)
    }

    // Private DNS.
    @Test
    fun `private DNS automatic needs attention`() {
        val result = Checkup.check(CheckId.PRIVATE_DNS, allOk().copy(privateDns = PrivateDns(PrivateDnsMode.AUTOMATIC, null)))
        assertEquals(Status.ATTENTION, result.status)
        assertEquals(Detail.PrivateDnsState(PrivateDnsMode.AUTOMATIC, null), result.details)
    }

    @Test
    fun `private DNS hostname without a host needs attention`() {
        assertEquals(Status.ATTENTION, status(CheckId.PRIVATE_DNS, allOk().copy(privateDns = PrivateDns(PrivateDnsMode.HOSTNAME, " "))))
    }

    @Test
    fun `private DNS with a provider hostname carries the host`() {
        assertEquals(Detail.PrivateDnsState(PrivateDnsMode.HOSTNAME, "dns.quad9.net"), Checkup.check(CheckId.PRIVATE_DNS, allOk()).details)
    }
}
