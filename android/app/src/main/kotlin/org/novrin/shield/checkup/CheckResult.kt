package org.novrin.shield.checkup

import java.time.LocalDate

/** The checks, in the order the check-up lists them. */
enum class CheckId { SCREEN_LOCK, SECURITY_PATCH, DEVELOPER_OPTIONS, INSTALL_APPS, ACCESSIBILITY, DEVICE_ADMIN, RISKY_PERMISSIONS, PRIVATE_DNS }

/** OK, needs attention, or unknown (Android hides the fact). */
enum class Status { OK, ATTENTION, UNKNOWN }

/** The Android settings page that fixes a check. The UI maps each to an Intent, with a fallback to Settings. */
enum class SettingsTarget { SECURITY, SYSTEM_UPDATE, DEVELOPER_OPTIONS, INSTALL_UNKNOWN_APPS, ACCESSIBILITY, DEVICE_ADMIN, APPS, PRIVATE_DNS }

/** An app a check lists; each opens its app-details page. [permissions] is filled for RISKY_PERMISSIONS only. */
data class AppFinding(val app: AppRef, val permissions: Set<RiskyPermission> = emptySet())

/** The facts behind a status, for the UI's wording. Unknown checks carry [None]. */
sealed interface Detail {
    data object None : Detail
    data class PatchAge(val patchDate: LocalDate, val ageDays: Long, val maxAgeDays: Long) : Detail
    data class DeveloperSettings(val developerOptions: Boolean?, val adbEnabled: Boolean?) : Detail
    data class PrivateDnsState(val mode: PrivateDnsMode, val host: String?) : Detail
}

data class CheckResult(
    val id: CheckId,
    val status: Status,
    val details: Detail,
    val apps: List<AppFinding>,
    val action: SettingsTarget,
)

enum class Band { GOOD, FAIR, NEEDS_ATTENTION }

/**
 * [value] is 0..100, or null when no check could be read. [attention] and [unknown] count the checks
 * with that status, for a line like "2 things need attention, 1 could not be checked".
 */
data class Score(val value: Int?, val band: Band?, val attention: Int, val unknown: Int)

data class Report(val results: List<CheckResult>, val score: Score)
