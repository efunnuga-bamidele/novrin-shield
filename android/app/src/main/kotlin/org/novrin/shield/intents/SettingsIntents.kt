package org.novrin.shield.intents

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import org.novrin.shield.checkup.SettingsTarget

/**
 * The Settings page each check's action opens. Pages Android gives no public action for use the
 * closest documented one:
 * - SYSTEM_UPDATE: About phone (ACTION_DEVICE_INFO_SETTINGS), which shows the Android version and
 *   security update; the update screen's own action is a hidden system API.
 * - DEVICE_ADMIN: Security (ACTION_SECURITY_SETTINGS), which holds "Device admin apps" (on some
 *   phones under "More security settings"); DevicePolicyManager only offers adding an admin.
 * - PRIVATE_DNS: Network & internet (ACTION_WIRELESS_SETTINGS), where Private DNS lives; no panel or
 *   action opens it directly.
 * - APPS: the app list (ACTION_MANAGE_APPLICATIONS_SETTINGS); the permission manager's action needs a
 *   system permission. Each listed app also opens its own app-details page.
 */
val SETTINGS_ACTIONS: Map<SettingsTarget, String> = mapOf(
    SettingsTarget.SECURITY to Settings.ACTION_SECURITY_SETTINGS,
    SettingsTarget.SYSTEM_UPDATE to Settings.ACTION_DEVICE_INFO_SETTINGS,
    SettingsTarget.DEVELOPER_OPTIONS to Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS,
    SettingsTarget.INSTALL_UNKNOWN_APPS to Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
    SettingsTarget.ACCESSIBILITY to Settings.ACTION_ACCESSIBILITY_SETTINGS,
    SettingsTarget.DEVICE_ADMIN to Settings.ACTION_SECURITY_SETTINGS,
    SettingsTarget.APPS to Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS,
    SettingsTarget.PRIVATE_DNS to Settings.ACTION_WIRELESS_SETTINGS,
)

fun openSettings(context: Context, target: SettingsTarget) =
    startOrSettings(context, Intent(SETTINGS_ACTIONS.getValue(target)))

/** An app's app-details page (permissions, uninstall, "Install unknown apps" for that app). */
fun openAppDetails(context: Context, packageName: String) =
    startOrSettings(context, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))

/** This app's notification settings; the app-details page, then general Settings, where a maker has none. */
fun openAppNotificationSettings(context: Context) {
    val packageName = context.packageName
    startOrSettings(
        context,
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
    )
}

// A maker may drop a page: then the next one opens, and at last the general Settings page.
private fun startOrSettings(context: Context, vararg intents: Intent) {
    val target = intents.firstOrNull { it.resolveActivity(context.packageManager) != null } ?: Intent(Settings.ACTION_SETTINGS)
    context.startActivity(target)
}
