package org.novrin.shield.checkup

import java.time.temporal.ChronoUnit

/** The check-up: facts in, one result per check and a score out. The UI only renders the [Report]. */
object Checkup {
    fun run(facts: DeviceFacts): Report {
        val results = CheckId.entries.map { check(it, facts) }
        return Report(results, score(results))
    }

    fun check(id: CheckId, facts: DeviceFacts): CheckResult = when (id) {
        CheckId.SCREEN_LOCK -> flag(id, SettingsTarget.SECURITY, facts.screenLockSecure?.not())
        CheckId.SECURITY_PATCH -> patch(facts)
        CheckId.DEVELOPER_OPTIONS -> developer(facts)
        CheckId.INSTALL_APPS -> appList(id, SettingsTarget.INSTALL_UNKNOWN_APPS, facts.installerApps)
        CheckId.ACCESSIBILITY -> appList(id, SettingsTarget.ACCESSIBILITY, facts.accessibilityApps)
        CheckId.DEVICE_ADMIN -> appList(id, SettingsTarget.DEVICE_ADMIN, facts.deviceAdminApps)
        CheckId.RISKY_PERMISSIONS -> risky(facts)
        CheckId.PRIVATE_DNS -> privateDns(facts)
    }

    /** 100 minus the weights of the checks needing attention; unknown checks keep their points (ScoreRules). */
    fun score(results: List<CheckResult>): Score {
        val attention = results.filter { it.status == Status.ATTENTION }
        val unknown = results.count { it.status == Status.UNKNOWN }
        if (unknown == results.size) return Score(null, null, 0, unknown)
        val value = (100 - attention.sumOf { ScoreRules.WEIGHTS.getValue(it.id) }).coerceIn(0, 100)
        return Score(value, ScoreRules.band(value), attention.size, unknown)
    }

    private fun unknown(id: CheckId, action: SettingsTarget) = CheckResult(id, Status.UNKNOWN, Detail.None, emptyList(), action)

    private fun status(needsAttention: Boolean) = if (needsAttention) Status.ATTENTION else Status.OK

    private fun flag(id: CheckId, action: SettingsTarget, needsAttention: Boolean?): CheckResult =
        if (needsAttention == null) unknown(id, action) else CheckResult(id, status(needsAttention), Detail.None, emptyList(), action)

    private fun patch(facts: DeviceFacts): CheckResult {
        val action = SettingsTarget.SYSTEM_UPDATE
        val date = facts.patchDate ?: return unknown(CheckId.SECURITY_PATCH, action)
        val age = ChronoUnit.DAYS.between(date, facts.today).coerceAtLeast(0)
        val max = ScoreRules.PATCH_MAX_AGE_DAYS
        return CheckResult(CheckId.SECURITY_PATCH, status(age > max), Detail.PatchAge(date, age, max), emptyList(), action)
    }

    // Either setting on needs attention, even if the other is hidden; both off is OK; otherwise unknown.
    private fun developer(facts: DeviceFacts): CheckResult {
        val action = SettingsTarget.DEVELOPER_OPTIONS
        val dev = facts.developerOptions
        val adb = facts.adbEnabled
        val needsAttention = when {
            dev == true || adb == true -> true
            dev == false && adb == false -> false
            else -> return unknown(CheckId.DEVELOPER_OPTIONS, action)
        }
        return CheckResult(CheckId.DEVELOPER_OPTIONS, status(needsAttention), Detail.DeveloperSettings(dev, adb), emptyList(), action)
    }

    private fun appList(id: CheckId, action: SettingsTarget, apps: List<AppRef>?): CheckResult {
        if (apps == null) return unknown(id, action)
        return CheckResult(id, status(apps.isNotEmpty()), Detail.None, sorted(apps.map { AppFinding(it) }), action)
    }

    private fun risky(facts: DeviceFacts): CheckResult {
        val action = SettingsTarget.APPS
        val apps = facts.riskyPermissionApps ?: return unknown(CheckId.RISKY_PERMISSIONS, action)
        val findings = sorted(apps.filter { it.permissions.isNotEmpty() }.map { AppFinding(it.app, it.permissions) })
        val needsAttention = findings.any { f -> f.permissions.any { it in ScoreRules.ATTENTION_PERMISSIONS } }
        return CheckResult(CheckId.RISKY_PERMISSIONS, status(needsAttention), Detail.None, findings, action)
    }

    // OK only with a provider hostname (Settings' "Private DNS provider hostname"); Automatic encrypts
    // only where the network's own DNS supports it.
    private fun privateDns(facts: DeviceFacts): CheckResult {
        val action = SettingsTarget.PRIVATE_DNS
        val dns = facts.privateDns ?: return unknown(CheckId.PRIVATE_DNS, action)
        val ok = dns.mode == PrivateDnsMode.HOSTNAME && !dns.host.isNullOrBlank()
        return CheckResult(CheckId.PRIVATE_DNS, status(!ok), Detail.PrivateDnsState(dns.mode, dns.host), emptyList(), action)
    }

    private fun sorted(findings: List<AppFinding>) =
        findings.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER, { f: AppFinding -> f.app.label }).thenBy { it.app.packageName })
}
