package org.novrin.shield.ui

import androidx.annotation.PluralsRes
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import org.novrin.shield.R
import org.novrin.shield.checkup.Band
import org.novrin.shield.checkup.CheckId
import org.novrin.shield.checkup.CheckResult
import org.novrin.shield.checkup.Detail
import org.novrin.shield.checkup.PrivateDnsMode
import org.novrin.shield.checkup.RiskyPermission
import org.novrin.shield.checkup.Score
import org.novrin.shield.checkup.ScoreRules
import org.novrin.shield.checkup.SettingsTarget
import org.novrin.shield.checkup.Status

// The check engine has no text; this maps its results to strings.xml.

@StringRes
fun titleRes(id: CheckId): Int = when (id) {
    CheckId.SCREEN_LOCK -> R.string.lock_title
    CheckId.SECURITY_PATCH -> R.string.patch_title
    CheckId.DEVELOPER_OPTIONS -> R.string.dev_title
    CheckId.INSTALL_APPS -> R.string.install_title
    CheckId.ACCESSIBILITY -> R.string.a11y_title
    CheckId.DEVICE_ADMIN -> R.string.admin_title
    CheckId.RISKY_PERMISSIONS -> R.string.risky_title
    CheckId.PRIVATE_DNS -> R.string.dns_title
}

@StringRes
fun todoRes(id: CheckId): Int = when (id) {
    CheckId.SCREEN_LOCK -> R.string.lock_todo
    CheckId.SECURITY_PATCH -> R.string.patch_todo
    CheckId.DEVELOPER_OPTIONS -> R.string.dev_todo
    CheckId.INSTALL_APPS -> R.string.install_todo
    CheckId.ACCESSIBILITY -> R.string.a11y_todo
    CheckId.DEVICE_ADMIN -> R.string.admin_todo
    CheckId.RISKY_PERMISSIONS -> R.string.risky_todo
    CheckId.PRIVATE_DNS -> R.string.dns_todo
}

@Composable
fun whyText(id: CheckId): String = when (id) {
    CheckId.SCREEN_LOCK -> stringResource(R.string.lock_why)
    CheckId.SECURITY_PATCH -> ScoreRules.PATCH_MAX_AGE_DAYS.toInt().let { pluralStringResource(R.plurals.patch_why, it, it) }
    CheckId.DEVELOPER_OPTIONS -> stringResource(R.string.dev_why)
    CheckId.INSTALL_APPS -> stringResource(R.string.install_why)
    CheckId.ACCESSIBILITY -> stringResource(R.string.a11y_why)
    CheckId.DEVICE_ADMIN -> stringResource(R.string.admin_why)
    CheckId.RISKY_PERMISSIONS -> stringResource(R.string.risky_why)
    CheckId.PRIVATE_DNS -> stringResource(R.string.dns_why)
}

@StringRes
fun actionRes(target: SettingsTarget): Int = when (target) {
    SettingsTarget.SECURITY -> R.string.action_security
    SettingsTarget.SYSTEM_UPDATE -> R.string.action_system_update
    SettingsTarget.DEVELOPER_OPTIONS -> R.string.action_developer
    SettingsTarget.INSTALL_UNKNOWN_APPS -> R.string.action_install_apps
    SettingsTarget.ACCESSIBILITY -> R.string.action_accessibility
    SettingsTarget.DEVICE_ADMIN -> R.string.action_device_admin
    SettingsTarget.APPS -> R.string.action_apps
    SettingsTarget.PRIVATE_DNS -> R.string.action_private_dns
}

@StringRes
fun statusRes(status: Status): Int = when (status) {
    Status.OK -> R.string.status_ok
    Status.ATTENTION -> R.string.status_attention
    Status.UNKNOWN -> R.string.status_unknown
}

@StringRes
fun bandRes(band: Band): Int = when (band) {
    Band.GOOD -> R.string.band_good
    Band.FAIR -> R.string.band_fair
    Band.NEEDS_ATTENTION -> R.string.band_attention
}

@StringRes
fun permissionRes(permission: RiskyPermission): Int = when (permission) {
    RiskyPermission.READ_SMS -> R.string.perm_read_sms
    RiskyPermission.RECEIVE_SMS -> R.string.perm_receive_sms
    RiskyPermission.SEND_SMS -> R.string.perm_send_sms
    RiskyPermission.READ_CALL_LOG -> R.string.perm_call_log
    RiskyPermission.ACCESS_BACKGROUND_LOCATION -> R.string.perm_background_location
    RiskyPermission.CAMERA -> R.string.perm_camera
    RiskyPermission.RECORD_AUDIO -> R.string.perm_microphone
}

@StringRes
fun onOffRes(value: Boolean?): Int = when (value) {
    true -> R.string.setting_on
    false -> R.string.setting_off
    null -> R.string.setting_unknown
}

fun formatDate(date: LocalDate): String = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))

/** "3 things need attention, 1 could not be checked". */
@Composable
fun summaryLine(score: Score): String {
    val first = if (score.attention > 0) {
        pluralStringResource(R.plurals.summary_attention, score.attention, score.attention)
    } else {
        stringResource(R.string.summary_none)
    }
    if (score.unknown == 0) return first
    return stringResource(R.string.summary_join, first, pluralStringResource(R.plurals.summary_unknown, score.unknown, score.unknown))
}

/** The one line under a check's title. */
@Composable
fun checkLine(r: CheckResult): String {
    if (r.status == Status.UNKNOWN) return stringResource(R.string.line_unknown)
    val ok = r.status == Status.OK
    return when (r.id) {
        CheckId.SCREEN_LOCK -> stringResource(if (ok) R.string.lock_ok else R.string.lock_attention)
        CheckId.SECURITY_PATCH -> (r.details as? Detail.PatchAge)?.let {
            pluralStringResource(R.plurals.patch_line, it.ageDays.toInt(), formatDate(it.patchDate), it.ageDays)
        } ?: stringResource(R.string.line_unknown)
        CheckId.DEVELOPER_OPTIONS -> stringResource(
            when {
                ok -> R.string.dev_ok
                (r.details as? Detail.DeveloperSettings)?.adbEnabled == true -> R.string.dev_adb_on
                else -> R.string.dev_options_on
            },
        )
        CheckId.INSTALL_APPS -> appsLine(r, R.string.install_ok, R.plurals.install_attention)
        CheckId.ACCESSIBILITY -> appsLine(r, R.string.a11y_ok, R.plurals.a11y_attention)
        CheckId.DEVICE_ADMIN -> appsLine(r, R.string.admin_ok, R.plurals.admin_attention)
        CheckId.RISKY_PERMISSIONS -> {
            val attention = r.apps.count { f -> f.permissions.any { it in ScoreRules.ATTENTION_PERMISSIONS } }
            when {
                attention > 0 -> pluralStringResource(R.plurals.risky_attention, attention, attention)
                r.apps.isNotEmpty() -> pluralStringResource(R.plurals.risky_review, r.apps.size, r.apps.size)
                else -> stringResource(R.string.risky_ok)
            }
        }
        CheckId.PRIVATE_DNS -> {
            val d = r.details as? Detail.PrivateDnsState
            when {
                d?.mode == PrivateDnsMode.HOSTNAME && !d.host.isNullOrBlank() -> stringResource(R.string.dns_line_host, d.host)
                d?.mode == PrivateDnsMode.HOSTNAME -> stringResource(R.string.dns_line_host_unset)
                d?.mode == PrivateDnsMode.AUTOMATIC -> stringResource(R.string.dns_line_automatic)
                else -> stringResource(R.string.dns_line_off)
            }
        }
    }
}

@Composable
private fun appsLine(r: CheckResult, @StringRes none: Int, @PluralsRes some: Int): String =
    if (r.apps.isEmpty()) stringResource(none) else pluralStringResource(some, r.apps.size, r.apps.size)

/** Private DNS as Settings names it, for "Current setting: …". */
@Composable
fun dnsModeText(d: Detail.PrivateDnsState): String = when (d.mode) {
    PrivateDnsMode.OFF -> stringResource(R.string.dns_mode_off)
    PrivateDnsMode.AUTOMATIC -> stringResource(R.string.dns_mode_automatic)
    PrivateDnsMode.HOSTNAME ->
        if (d.host.isNullOrBlank()) stringResource(R.string.dns_line_host_unset) else stringResource(R.string.dns_mode_host, d.host)
}
