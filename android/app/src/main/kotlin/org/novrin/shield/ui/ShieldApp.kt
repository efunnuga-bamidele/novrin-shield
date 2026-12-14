package org.novrin.shield.ui

import android.content.ClipData
import android.content.ClipboardManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.novrin.shield.R
import org.novrin.shield.checkup.CheckId
import org.novrin.shield.checkup.CheckResult
import org.novrin.shield.checkup.Detail
import org.novrin.shield.checkup.Report
import org.novrin.shield.checkup.Status
import org.novrin.shield.intents.openAppDetails
import org.novrin.shield.intents.openSettings

/** The selection key of the open Wi-Fi notice's page (checks use their CheckId name). */
const val WIFI_NOTICE = "wifi_notice"

/** Material's expanded width class starts at 840dp: list and detail side by side from there. */
private val EXPANDED_WIDTH = 840.dp

/**
 * The app: the score and the checks, and a check's detail. Compact widths show one at a time
 * (back returns to the list); expanded widths (tablets, unfolded phones) show both side by side.
 */
@Composable
fun ShieldApp(report: Report?, checking: Boolean, onRecheck: () -> Unit, initialSelection: String?) {
    var selected by rememberSaveable { mutableStateOf(initialSelection) }
    val wifi = rememberWifiNoticeState()
    Scaffold { padding ->
        BoxWithConstraints(Modifier.fillMaxSize().padding(padding)) {
            if (maxWidth >= EXPANDED_WIDTH) {
                Row(Modifier.fillMaxSize()) {
                    ListPane(report, checking, onRecheck, wifi, selected, { selected = it }, Modifier.weight(0.42f).fillMaxHeight())
                    VerticalDivider()
                    Box(Modifier.weight(0.58f).fillMaxHeight()) {
                        if (selected == null) {
                            Text(stringResource(R.string.choose_check), Modifier.padding(24.dp), style = MaterialTheme.typography.bodyLarge)
                        } else {
                            DetailPane(selected!!, report, wifi, onBack = null)
                        }
                    }
                }
            } else if (selected == null) {
                ListPane(report, checking, onRecheck, wifi, null, { selected = it }, Modifier.fillMaxSize())
            } else {
                BackHandler { selected = null }
                DetailPane(selected!!, report, wifi, onBack = { selected = null })
            }
        }
    }
}

@Composable
private fun ListPane(
    report: Report?,
    checking: Boolean,
    onRecheck: () -> Unit,
    wifi: WifiNoticeState,
    selected: String?,
    onSelect: (String) -> Unit,
    modifier: Modifier,
) {
    LazyColumn(modifier, contentPadding = PaddingValues(bottom = 24.dp)) {
        item { ScoreHeader(report, checking, onRecheck) }
        if (report != null) {
            items(report.results, key = { it.id.name }) { r ->
                CheckRow(r, selected == r.id.name) { onSelect(r.id.name) }
            }
        }
        item {
            SectionHeading(stringResource(R.string.settings_heading))
            WifiNoticeSwitch(wifi, selected == WIFI_NOTICE, onOpen = { onSelect(WIFI_NOTICE) })
        }
    }
}

@Composable
private fun ScoreHeader(report: Report?, checking: Boolean, onRecheck: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.score_label), style = MaterialTheme.typography.titleMedium)
        val score = report?.score
        when {
            score == null -> Text(stringResource(R.string.checking), style = MaterialTheme.typography.bodyLarge)
            score.value == null || score.band == null -> Text(stringResource(R.string.score_none), style = MaterialTheme.typography.bodyLarge)
            else -> {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(score.value.toString(), style = MaterialTheme.typography.displayMedium, fontWeight = FontWeight.SemiBold, color = bandColor(score.band))
                    Column {
                        Text(stringResource(R.string.score_out_of), style = MaterialTheme.typography.bodyMedium)
                        Text(stringResource(bandRes(score.band)), style = MaterialTheme.typography.titleMedium, color = bandColor(score.band))
                    }
                }
                Text(summaryLine(score), style = MaterialTheme.typography.bodyLarge)
            }
        }
        OutlinedButton(onClick = onRecheck, enabled = !checking) {
            Text(stringResource(if (checking) R.string.checking else R.string.recheck))
        }
    }
    HorizontalDivider()
}

@Composable
private fun CheckRow(r: CheckResult, selected: Boolean, onClick: () -> Unit) {
    ListItem(
        headlineContent = { Text(stringResource(titleRes(r.id))) },
        supportingContent = { Text(checkLine(r), maxLines = 1) },
        trailingContent = { StatusChip(r.status) },
        colors = if (selected) ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.secondaryContainer) else ListItemDefaults.colors(),
        modifier = Modifier.clickable(onClick = onClick),
    )
}

@Composable
private fun StatusChip(status: Status) {
    val color = statusColor(status)
    Surface(shape = RoundedCornerShape(8.dp), color = color.copy(alpha = 0.14f), contentColor = color) {
        Text(stringResource(statusRes(status)), Modifier.padding(horizontal = 10.dp, vertical = 4.dp), style = MaterialTheme.typography.labelMedium)
    }
}

@Composable
private fun SectionHeading(text: String) {
    Text(
        text,
        Modifier.padding(start = 16.dp, end = 16.dp, top = 24.dp, bottom = 4.dp),
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.primary,
    )
}

@Composable
private fun WifiNoticeSwitch(wifi: WifiNoticeState, selected: Boolean, onOpen: (() -> Unit)?) {
    ListItem(
        headlineContent = { Text(stringResource(R.string.wifi_title)) },
        supportingContent = {
            Column {
                Text(stringResource(if (wifi.supported) R.string.wifi_summary else R.string.wifi_old_android))
                if (wifi.notificationsOff) {
                    Text(stringResource(R.string.wifi_denied), color = statusColor(Status.ATTENTION))
                    TextButton(onClick = wifi::openNotificationSettings, contentPadding = PaddingValues(0.dp)) {
                        Text(stringResource(R.string.wifi_open_notification_settings))
                    }
                }
                if (onOpen != null) {
                    TextButton(onClick = onOpen, contentPadding = PaddingValues(0.dp)) { Text(stringResource(R.string.wifi_learn_more)) }
                }
            }
        },
        trailingContent = { Switch(checked = wifi.on, onCheckedChange = wifi::toggle, enabled = wifi.supported || wifi.on) },
        colors = if (selected) ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.secondaryContainer) else ListItemDefaults.colors(),
    )
}

@Composable
private fun DetailPane(selection: String, report: Report?, wifi: WifiNoticeState, onBack: (() -> Unit)?) {
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 24.dp)) {
        if (onBack != null) {
            item {
                IconButton(onClick = onBack, modifier = Modifier.padding(4.dp)) {
                    Icon(painterResource(R.drawable.ic_arrow_back), contentDescription = stringResource(R.string.back))
                }
            }
        }
        if (selection == WIFI_NOTICE) {
            wifiNoticeDetail(wifi)
            return@LazyColumn
        }
        val result = report?.results?.find { it.id.name == selection }
        if (result == null) {
            item { Paragraph(stringResource(R.string.checking)) }
        } else {
            checkDetail(result)
        }
    }
}

private fun LazyListScope.wifiNoticeDetail(wifi: WifiNoticeState) {
    item { Title(stringResource(R.string.wifi_title)) }
    item { WifiNoticeSwitch(wifi, selected = false, onOpen = null) }
    item { Paragraph(stringResource(R.string.wifi_why)) }
    item { Paragraph(stringResource(R.string.wifi_limits)) }
}

private fun LazyListScope.checkDetail(r: CheckResult) {
    item {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(titleRes(r.id)), Modifier.padding(top = 8.dp), style = MaterialTheme.typography.headlineSmall)
            StatusChip(r.status)
            Text(checkLine(r), style = MaterialTheme.typography.bodyLarge)
        }
    }
    val details = r.details
    if (details is Detail.DeveloperSettings) {
        item {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                Text(stringResource(R.string.dev_state_options, stringResource(onOffRes(details.developerOptions))))
                Text(stringResource(R.string.dev_state_adb, stringResource(onOffRes(details.adbEnabled))))
            }
        }
    }
    item { SubHeading(stringResource(R.string.why_heading)) }
    item { Paragraph(whyText(r.id)) }
    item { SubHeading(stringResource(R.string.todo_heading)) }
    item { Paragraph(stringResource(todoRes(r.id))) }
    if (r.id == CheckId.PRIVATE_DNS) item { PrivateDnsOffer(details as? Detail.PrivateDnsState) }
    item {
        val context = LocalContext.current
        Button(onClick = { openSettings(context, r.action) }, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            Text(stringResource(actionRes(r.action)))
        }
    }
    if (r.apps.isNotEmpty()) {
        item { SubHeading(stringResource(R.string.apps_heading)) }
        item { Paragraph(stringResource(R.string.apps_hint)) }
        items(r.apps, key = { it.app.packageName }) { f ->
            val context = LocalContext.current
            val permissions = f.permissions.sortedBy { it.ordinal }.map { stringResource(permissionRes(it)) }
            ListItem(
                headlineContent = { Text(f.app.label) },
                supportingContent = {
                    Column {
                        if (permissions.isNotEmpty()) Text(permissions.joinToString(", "))
                        Text(f.app.packageName, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                },
                modifier = Modifier.clickable { openAppDetails(context, f.app.packageName) },
            )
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
    Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (state != null) Text(stringResource(R.string.dns_current, dnsModeText(state)), style = MaterialTheme.typography.bodyLarge)
        Card(Modifier.fillMaxWidth()) {
            Row(Modifier.padding(start = 16.dp, end = 8.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(label, style = MaterialTheme.typography.labelMedium)
                    Text(host, style = MaterialTheme.typography.titleMedium, fontFamily = FontFamily.Monospace)
                }
                Spacer(Modifier.width(8.dp))
                TextButton(onClick = {
                    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText(label, host))
                    copied = true
                }) { Text(stringResource(if (copied) R.string.copied else R.string.copy)) }
            }
        }
        Text(stringResource(R.string.dns_cannot_set), style = MaterialTheme.typography.bodyMedium)
    }
}

@Composable
private fun Title(text: String) {
    Text(text, Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp), style = MaterialTheme.typography.headlineSmall)
}

@Composable
private fun SubHeading(text: String) {
    Text(text, Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp), style = MaterialTheme.typography.titleSmall)
}

@Composable
private fun Paragraph(text: String) {
    Text(text, Modifier.padding(horizontal = 16.dp, vertical = 4.dp), style = MaterialTheme.typography.bodyLarge)
}
