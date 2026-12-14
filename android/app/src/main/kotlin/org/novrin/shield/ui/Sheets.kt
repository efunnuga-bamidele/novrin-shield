package org.novrin.shield.ui

import android.content.ClipData
import android.content.ClipboardManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import org.novrin.shield.R
import org.novrin.shield.checkup.CheckId
import org.novrin.shield.checkup.CheckResult
import org.novrin.shield.checkup.Detail
import org.novrin.shield.intents.openAppDetails
import org.novrin.shield.intents.openSettings
import org.novrin.shield.ui.look.Emblem
import org.novrin.shield.ui.look.LocalMotion
import org.novrin.shield.ui.look.NovrinBrushes
import org.novrin.shield.ui.look.NovrinColors
import org.novrin.shield.ui.look.NovrinRadii
import org.novrin.shield.ui.look.NovrinSwitch
import org.novrin.shield.ui.look.NovrinType
import org.novrin.shield.ui.look.ShieldEmblem
import org.novrin.shield.ui.look.StatusDot
import org.novrin.shield.ui.look.motionSpec

/** The open Wi-Fi notice switch as the settings sheet shows it. */
data class WifiSetting(
    val on: Boolean,
    val notificationsOff: Boolean,
    val supported: Boolean,
    val onToggle: (Boolean) -> Unit,
    val onOpenNotificationSettings: () -> Unit,
)

/**
 * A modal bottom sheet (tokens: 550 ms spring in, scrim 300 ms): the scrim and back close it. The
 * caller hides the screen behind from TalkBack while it is open.
 */
@Composable
internal fun Sheet(visible: Boolean, title: String, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val motion = LocalMotion.current
    AnimatedVisibility(visible, enter = fadeIn(motionSpec(motion, tween(300))), exit = fadeOut(motionSpec(motion, tween(300)))) {
        Box(
            Modifier.fillMaxSize().background(NovrinColors.Scrim)
                .clickable(remember { MutableInteractionSource() }, indication = null, onClick = onDismiss)
                .clearAndSetSemantics {},
        )
    }
    AnimatedVisibility(
        visible,
        Modifier.fillMaxSize(),
        enter = slideInVertically(motionSpec(motion, spring(.65f, 300f))) { it },
        exit = slideOutVertically(motionSpec(motion, tween(300))) { it },
    ) {
        BackHandler(onBack = onDismiss)
        val shape = RoundedCornerShape(topStart = NovrinRadii.Sheet, topEnd = NovrinRadii.Sheet)
        val maxHeight = LocalConfiguration.current.screenHeightDp.dp * .85f
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier.widthIn(max = 640.dp).fillMaxWidth().heightIn(max = maxHeight)
                    // The tokens' sheet is 94% opaque over a 30 px blur; without the blur, a solid base
                    // under it keeps the screen behind from showing through the text.
                    .clip(shape).background(NovrinColors.Base1, shape).background(NovrinBrushes.Sheet, shape).border(1.dp, NovrinColors.SheetBorder, shape)
                    .semantics { paneTitle = title; isTraversalGroup = true }
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .verticalScroll(rememberScrollState())
                    .padding(start = 20.dp, end = 20.dp, bottom = 20.dp),
            ) {
                Box(Modifier.fillMaxWidth().padding(vertical = 8.dp), contentAlignment = Alignment.Center) {
                    Box(Modifier.size(36.dp, 4.dp).clip(RoundedCornerShape(2.dp)).background(NovrinColors.Text3))
                }
                content()
            }
        }
    }
}

/** A check's detail: what was found, why it matters, what to do, and the button to Android's settings. */
@Composable
internal fun DetailContent(r: CheckResult, onClose: (() -> Unit)?) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Emblem(emblemFor(r.id), size = 64.dp)
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(statusRes(r.status)).uppercase(), style = NovrinType.Overline.copy(color = statusColor(r.status)))
                Text(stringResource(titleRes(r.id)), Modifier.semantics { heading() }, style = NovrinType.SheetTitle)
            }
            if (onClose != null) IconButton(stringResource(R.string.close), onClose) { Cross(Modifier.size(14.dp)) }
        }
        Text(checkLine(r), style = NovrinType.Body.copy(color = NovrinColors.Text2))
        val details = r.details
        if (details is Detail.DeveloperSettings) {
            Group {
                GroupLine(stringResource(R.string.dev_state_options, stringResource(onOffRes(details.developerOptions))))
                GroupLine(stringResource(R.string.dev_state_adb, stringResource(onOffRes(details.adbEnabled))))
            }
        }
        SubHeading(stringResource(R.string.why_heading))
        Text(whyText(r.id), style = NovrinType.Body.copy(color = NovrinColors.Text2))
        SubHeading(stringResource(R.string.todo_heading))
        Text(stringResource(todoRes(r.id)), style = NovrinType.Body.copy(color = NovrinColors.Text2))
        if (r.id == CheckId.PRIVATE_DNS) PrivateDnsOffer(details as? Detail.PrivateDnsState)
        if (r.apps.isNotEmpty()) {
            SubHeading(stringResource(R.string.apps_heading))
            Text(stringResource(R.string.apps_hint), style = NovrinType.Caption)
            Group {
                for (f in r.apps) {
                    val permissions = f.permissions.sortedBy { it.ordinal }.map { stringResource(permissionRes(it)) }
                    Column(
                        Modifier.fillMaxWidth().heightIn(min = 48.dp)
                            .clickable(role = Role.Button) { openAppDetails(context, f.app.packageName) }
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                    ) {
                        Text(f.app.label, style = NovrinType.BodyStrong)
                        if (permissions.isNotEmpty()) Text(permissions.joinToString(", "), style = NovrinType.Caption.copy(color = NovrinColors.Text2))
                        Text(f.app.packageName, style = NovrinType.Caption)
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.End)) {
            if (onClose != null) PillButton(stringResource(R.string.not_now), accent = false, onClick = onClose)
            PillButton(stringResource(actionRes(r.action)), accent = true) { openSettings(context, r.action) }
        }
    }
}

/** Private DNS: the current mode, Quad9's hostname with a Copy button, and why the app cannot set it. */
@Composable
private fun PrivateDnsOffer(state: Detail.PrivateDnsState?) {
    val context = LocalContext.current
    val host = stringResource(R.string.dns_quad9_host)
    val label = stringResource(R.string.dns_quad9_label)
    var copied by remember { mutableStateOf(false) }
    if (state != null) Text(stringResource(R.string.dns_current, dnsModeText(state)), style = NovrinType.Body)
    Group {
        Row(Modifier.padding(start = 14.dp, end = 8.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(label, style = NovrinType.Caption)
                Text(host, style = NovrinType.BodyStrong.copy(fontFamily = FontFamily.Monospace))
            }
            PillButton(stringResource(if (copied) R.string.copied else R.string.copy), accent = false) {
                context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText(label, host))
                copied = true
            }
        }
    }
    Text(stringResource(R.string.dns_cannot_set), style = NovrinType.Caption.copy(color = NovrinColors.Text2))
}

/** Settings: the open Wi-Fi notice (switch, the notifications-off warning with its way out) and what it does. */
@Composable
internal fun SettingsContent(wifi: WifiSetting, onClose: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.settings_heading), Modifier.weight(1f).semantics { heading() }, style = NovrinType.SheetTitle)
            IconButton(stringResource(R.string.close), onClose) { Cross(Modifier.size(14.dp)) }
        }
        Group {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 56.dp)
                    .toggleable(wifi.on, enabled = wifi.supported || wifi.on, role = Role.Switch, onValueChange = wifi.onToggle)
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Emblem(ShieldEmblem.OpenWifiNotice, size = 28.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.wifi_title), style = NovrinType.BodyStrong)
                    Text(stringResource(if (wifi.supported) R.string.wifi_summary else R.string.wifi_old_android), style = NovrinType.Caption)
                }
                Spacer(Modifier.width(12.dp))
                NovrinSwitch(wifi.on, onCheckedChange = null)
            }
            if (wifi.notificationsOff) {
                Box(Modifier.fillMaxWidth().height(1.dp).background(NovrinColors.ListDivider))
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.Top) {
                        StatusDot(org.novrin.shield.ui.look.DotStatus.Attention, Modifier.padding(top = 6.dp))
                        Spacer(Modifier.width(10.dp))
                        Text(stringResource(R.string.wifi_denied), style = NovrinType.Caption.copy(color = NovrinColors.Text))
                    }
                    PillButton(stringResource(R.string.wifi_open_notification_settings), accent = false, onClick = wifi.onOpenNotificationSettings)
                }
            }
        }
        SubHeading(stringResource(R.string.wifi_learn_more))
        Text(stringResource(R.string.wifi_why), style = NovrinType.Body.copy(color = NovrinColors.Text2))
        Text(stringResource(R.string.wifi_limits), style = NovrinType.Caption)
    }
}

@Composable
private fun Group(content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(NovrinRadii.ListGroup)
    Column(Modifier.fillMaxWidth().clip(shape).background(NovrinColors.ListGroup, shape).border(1.dp, NovrinColors.Hairline, shape), content = content)
}

@Composable
private fun GroupLine(text: String) {
    Text(text, Modifier.padding(horizontal = 14.dp, vertical = 10.dp), style = NovrinType.Body)
}

@Composable
private fun SubHeading(text: String) {
    Text(text, Modifier.padding(top = 4.dp).semantics { heading() }, style = NovrinType.BodyStrong)
}

/** A 48 dp button: the accent gradient for the main action, quiet glass otherwise. */
@Composable
internal fun PillButton(label: String, accent: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(NovrinRadii.Button)
    Box(
        Modifier.heightIn(min = 48.dp).widthIn(min = 48.dp).clip(shape)
            .then(if (accent) Modifier.background(NovrinBrushes.Accent, shape) else Modifier.background(NovrinColors.IconButton, shape))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center,
    ) { Text(label, style = NovrinType.Button) }
}

/** A 48 dp touch target around a 36 dp glass square, read out as [label]. */
@Composable
internal fun IconButton(label: String, onClick: () -> Unit, icon: @Composable BoxScope.() -> Unit) {
    Box(
        Modifier.size(48.dp).clip(RoundedCornerShape(12.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(NovrinColors.IconButton).border(1.dp, NovrinColors.Hairline, RoundedCornerShape(12.dp)),
            contentAlignment = Alignment.Center,
            content = icon,
        )
    }
}

@Composable
internal fun Gear(modifier: Modifier) {
    Canvas(modifier) {
        val r = size.minDimension / 2f
        val w = 1.6.dp.toPx()
        drawCircle(NovrinColors.Text, r * .6f, style = Stroke(w))
        drawCircle(NovrinColors.Text, r * .22f, style = Stroke(w))
        for (k in 0 until 8) {
            rotate(45f * k) { drawLine(NovrinColors.Text, Offset(center.x, center.y - r * .62f), Offset(center.x, center.y - r * .95f), 2.6.dp.toPx(), StrokeCap.Round) }
        }
    }
}

@Composable
internal fun Cross(modifier: Modifier) {
    Canvas(modifier) {
        val w = 1.8.dp.toPx()
        drawLine(NovrinColors.Text, Offset(0f, 0f), Offset(size.width, size.height), w, StrokeCap.Round)
        drawLine(NovrinColors.Text, Offset(size.width, 0f), Offset(0f, size.height), w, StrokeCap.Round)
    }
}
