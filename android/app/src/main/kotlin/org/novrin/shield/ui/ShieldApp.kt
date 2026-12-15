package org.novrin.shield.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.LinearEasing
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.novrin.shield.R
import org.novrin.shield.checkup.Band
import org.novrin.shield.checkup.CheckId
import org.novrin.shield.checkup.CheckResult
import org.novrin.shield.checkup.Report
import org.novrin.shield.checkup.Status
import org.novrin.shield.ui.look.ActionMode
import org.novrin.shield.ui.look.DotStatus
import org.novrin.shield.ui.look.EllipseRadial
import org.novrin.shield.ui.look.Emblem
import org.novrin.shield.ui.look.GlassCard
import org.novrin.shield.ui.look.LocalMotion
import org.novrin.shield.ui.look.NovrinEasing
import org.novrin.shield.ui.look.NovrinColors
import org.novrin.shield.ui.look.NovrinRadii
import org.novrin.shield.ui.look.NovrinScaffold
import org.novrin.shield.ui.look.NovrinSpace
import org.novrin.shield.ui.look.NovrinType
import org.novrin.shield.ui.look.RoundActionButton
import org.novrin.shield.ui.look.ScoreRing
import org.novrin.shield.ui.look.ShieldEmblem
import org.novrin.shield.ui.look.StatusDot
import org.novrin.shield.ui.look.cssLinear
import org.novrin.shield.ui.look.loopingFloat
import org.novrin.shield.ui.look.motionSpec
import org.novrin.shield.ui.look.scoreColor

/** The selection key of the open Wi-Fi notice (it opens the settings sheet; checks use their CheckId name). */
const val WIFI_NOTICE = "wifi_notice"

/** Material's expanded width class starts at 840dp: rows and detail side by side from there. */
private val EXPANDED_WIDTH = 840.dp

/** The app with Android's state: the Wi-Fi notice and its notification permission flow. */
@Composable
fun ShieldApp(state: RunState, onCheck: () -> Unit, onStop: () -> Unit, initialSelection: String?) {
    val wifi = rememberWifiNoticeState()
    val setting = WifiSetting(wifi.on, wifi.notificationsOff, wifi.supported, wifi::toggle, wifi::openNotificationSettings)
    ShieldScreen(state, setting, onCheck, onStop, initialSelection)
}

/**
 * Idle (hero), running (one row per check, the active one a 280 dp card) or done (summary and rows).
 * A row opens its detail in a bottom sheet, or beside the rows from [EXPANDED_WIDTH]; the gear opens
 * the settings sheet. While a sheet is open the screen behind it is hidden from TalkBack.
 */
@Composable
fun ShieldScreen(state: RunState, wifi: WifiSetting, onCheck: () -> Unit, onStop: () -> Unit, initialSelection: String? = null) {
    var selected by rememberSaveable { mutableStateOf(initialSelection?.takeIf { it != WIFI_NOTICE }) }
    var settingsOpen by rememberSaveable { mutableStateOf(initialSelection == WIFI_NOTICE) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= EXPANDED_WIDTH
        val result = state.report?.results?.find { it.id.name == selected }?.takeIf { !state.running }
        val detailSheet = !wide && result != null
        // The sheet keeps showing the last result while it slides out, rather than emptying to its handle.
        var sheetResult by remember { mutableStateOf(result) }
        if (result != null) sheetResult = result
        val warnRow: @Composable () -> Unit = { WifiAttentionRow { settingsOpen = true } }
        val warn = if (wifi.on && wifi.notificationsOff) warnRow else null
        val behind = if (detailSheet || settingsOpen) Modifier.clearAndSetSemantics {} else Modifier
        NovrinScaffold(
            behind,
            topBar = { AppBar(onSettings = { settingsOpen = true }) },
            bottomBar = { ActionBar(state, onCheck, onStop) },
        ) {
            val body = Modifier.fillMaxSize().padding(horizontal = NovrinSpace.Gutter).padding(top = 8.dp)
            if (wide) {
                Row(body, horizontalArrangement = Arrangement.spacedBy(NovrinSpace.S16)) {
                    Body(state, selected, { selected = it }, warn, Modifier.weight(.46f).fillMaxHeight())
                    GlassCard(Modifier.weight(.54f).fillMaxHeight(), radius = NovrinRadii.Summary, contentPadding = PaddingValues(20.dp)) {
                        if (result != null) {
                            Column(Modifier.verticalScroll(rememberScrollState())) { DetailContent(result, onClose = null) }
                        } else {
                            Text(stringResource(R.string.choose_check), style = NovrinType.Body.copy(color = NovrinColors.Text2))
                        }
                    }
                }
            } else {
                Body(state, null, { selected = it }, warn, body)
            }
        }
        // Outside the scaffold, so an open sheet clearing the screen's semantics does not hide it.
        val announcement = liveAnnouncement(state)
        Box(Modifier.size(1.dp).semantics { liveRegion = LiveRegionMode.Polite; contentDescription = announcement })
        val sheetTitle = stringResource(sheetResult?.id?.let(::titleRes) ?: R.string.app_name)
        Sheet(detailSheet, sheetTitle, onDismiss = { selected = null }) {
            sheetResult?.let { DetailContent(it, onClose = { selected = null }) }
        }
        Sheet(settingsOpen, stringResource(R.string.settings_heading), onDismiss = { settingsOpen = false }) {
            SettingsContent(wifi, onClose = { settingsOpen = false })
        }
    }
}

/** What the polite live region says: the check running, or the finished check-up's grade; nothing when idle. */
@Composable
private fun liveAnnouncement(state: RunState): String {
    val report = state.report
    return when {
        state.running && state.active >= 0 -> {
            val id = state.activeResult?.id ?: CheckId.entries[state.active]
            val name = stringResource(titleRes(id)).replaceFirstChar { it.lowercase() }
            stringResource(R.string.live_checking, name, state.active + 1, CheckId.entries.size)
        }
        !state.running && report != null -> {
            val grade = report.score.band?.let { stringResource(bandRes(it)) } ?: stringResource(R.string.live_no_grade)
            stringResource(R.string.live_done, grade, report.score.attention)
        }
        else -> ""
    }
}

/** The attention row for the open Wi-Fi notice being on while notifications are off; it opens the settings. */
@Composable
private fun WifiAttentionRow(onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(NovrinRadii.Tile))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StatusDot(DotStatus.Attention)
        Spacer(Modifier.width(10.dp))
        Text(stringResource(R.string.wifi_attention_row), style = NovrinType.Caption.copy(color = NovrinColors.Text))
    }
}

@Composable
private fun Body(state: RunState, selected: String?, onSelect: (String) -> Unit, warn: (@Composable () -> Unit)?, modifier: Modifier) {
    val report = state.report
    when {
        state.running -> RunningRows(state, modifier)
        report != null -> DoneRows(report, selected, onSelect, warn, modifier)
        else -> Hero(warn, modifier)
    }
}

@Composable
private fun AppBar(onSettings: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = NovrinSpace.Gutter, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Emblem(ShieldEmblem.App, size = 28.dp)
        Spacer(Modifier.width(10.dp))
        Text(stringResource(R.string.app_name), Modifier.weight(1f).semantics { heading() }, style = NovrinType.AppBar)
        IconButton(stringResource(R.string.settings_open), onSettings) { Gear(Modifier.size(18.dp)) }
    }
}

@Composable
private fun ActionBar(state: RunState, onCheck: () -> Unit, onStop: () -> Unit) {
    Box(Modifier.fillMaxWidth().height(140.dp), contentAlignment = Alignment.Center) {
        when {
            state.running -> {
                val done = state.finished.size + if (state.activeResolved) 1 else 0
                RoundActionButton(stringResource(R.string.action_stop), ActionMode.Running, onStop, progress = done / CheckId.entries.size.toFloat())
            }
            state.report != null -> RoundActionButton(stringResource(R.string.action_check_again), ActionMode.Done, onCheck)
            else -> RoundActionButton(stringResource(R.string.action_check), ActionMode.Idle, onCheck)
        }
    }
}

@Composable
private fun Hero(warn: (@Composable () -> Unit)?, modifier: Modifier) {
    Column(
        modifier.verticalScroll(rememberScrollState()),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(Modifier.size(220.dp), contentAlignment = Alignment.Center) {
            OrbitRings(Modifier.size(180.dp))
            val float by loopingFloat(-4f, 4f, 6000, rest = 0f)
            Emblem(ShieldEmblem.App, Modifier.graphicsLayer { translationY = float * density }, size = 168.dp)
        }
        Text(stringResource(R.string.hero_title), Modifier.semantics { heading() }, style = NovrinType.Hero)
        Spacer(Modifier.height(8.dp))
        Text(
            stringResource(R.string.hero_line),
            Modifier.widthIn(max = 300.dp),
            style = NovrinType.Body.copy(fontSize = NovrinType.Body.fontSize * 1.07f, color = NovrinColors.Text2),
            textAlign = TextAlign.Center,
        )
        if (warn != null) {
            Spacer(Modifier.height(16.dp))
            warn()
        }
    }
}

/** Two rings around the hero emblem, turning once in 70 s (still without motion). */
@Composable
private fun OrbitRings(modifier: Modifier) {
    val turn by loopingFloat(0f, 360f, 70_000, reverse = false, easing = LinearEasing)
    Canvas(modifier.rotate(turn)) {
        val dash = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 5.dp.toPx()))
        drawCircle(Color(0x2EFFFFFF), size.minDimension / 2f, style = Stroke(1.dp.toPx(), pathEffect = dash))
        drawCircle(Color(0x14FFFFFF), size.minDimension * .4f, style = Stroke(1.dp.toPx()))
    }
}

/** The active card's height; the other rows share what is left (tokens section 9). */
private val ACTIVE_HEIGHT = 280.dp

/** Rows never shrink below this; on a short screen the column scrolls instead. */
private val MIN_ROW_HEIGHT = 44.dp

/**
 * One row per check, the active one a [ACTIVE_HEIGHT] card (no taller than the screen allows). Heights
 * spring as the card moves on (tokens: layout 750 ms spring), instantly without motion. On a short
 * screen the rows scroll, and each new active card is scrolled fully into view.
 */
@Composable
private fun RunningRows(state: RunState, modifier: Modifier) {
    val motion = LocalMotion.current
    BoxWithConstraints(modifier.padding(bottom = 8.dp)) {
        val n = CheckId.entries.size
        val gap = NovrinSpace.TileGap
        val activeHeight = ACTIVE_HEIGHT.coerceAtMost(maxHeight)
        val rowHeight = ((maxHeight - activeHeight - gap * (n - 1)) / (n - 1)).coerceAtLeast(MIN_ROW_HEIGHT)
        val scroll = rememberScrollState()
        val density = LocalDensity.current
        LaunchedEffect(state.active) {
            if (state.active < 0) return@LaunchedEffect
            // Where the card will be once the heights settle: the least scroll that shows all of it.
            val (top, bottom, viewport) = with(density) {
                val top = ((rowHeight + gap) * state.active).roundToPx()
                Triple(top, top + activeHeight.roundToPx(), maxHeight.roundToPx())
            }
            val target = scroll.value.coerceIn(bottom - viewport, top)
            if (motion) scroll.animateScrollTo(target, spring(stiffness = 300f)) else scroll.scrollTo(target)
        }
        Column(Modifier.fillMaxSize().verticalScroll(scroll), verticalArrangement = Arrangement.spacedBy(gap)) {
            CheckId.entries.forEachIndexed { i, id ->
                val active = i == state.active
                val height by animateDpAsState(
                    if (active) activeHeight else rowHeight,
                    motionSpec(motion, spring(dampingRatio = .65f, stiffness = 300f)),
                    label = "row height",
                )
                val row = Modifier.fillMaxWidth().height(height)
                val finished = state.finished.getOrNull(i)
                when {
                    active -> ActiveCard(state, row)
                    finished != null -> CheckRow(id, finished, row, twoLine = false)
                    else -> CheckRow(id, null, row.alpha(.55f), twoLine = false)
                }
            }
        }
    }
}

/** The check in progress: its palette's gradient, the big emblem floating, the step and its items. */
@Composable
private fun ActiveCard(state: RunState, modifier: Modifier) {
    val r = state.activeResult ?: return
    val emblem = emblemFor(r.id)
    val p = emblem.palette
    val shape = RoundedCornerShape(NovrinRadii.Tile)
    val float by loopingFloat(-4f, 4f, 3200, rest = 0f)
    Box(
        modifier
            .clip(shape)
            .background(cssLinear(150f, 0f to p.c2, .55f to lerp(p.c2, p.c3, .45f), 1f to p.c3), shape)
            .background(EllipseRadial(Offset(.78f, .58f), .8f, .7f, p.c1.copy(alpha = .7f), .62f), shape)
            .border(1.dp, NovrinColors.SheetBorder, shape)
            .padding(14.dp),
    ) {
        Emblem(emblem, Modifier.align(Alignment.TopEnd).graphicsLayer { translationY = float * density }, size = 108.dp)
        Column(Modifier.fillMaxSize()) {
            Text(
                stringResource(R.string.check_step, state.active + 1, CheckId.entries.size).uppercase(),
                style = NovrinType.Overline.copy(color = Color(0xFFDCE6FF)),
            )
            Spacer(Modifier.height(4.dp))
            val name = stringResource(titleRes(r.id)).replaceFirstChar { it.lowercase() }
            Text(stringResource(R.string.checking_name, name), Modifier.widthIn(max = 210.dp), style = NovrinType.TileHeadline)
            val lines = when {
                !state.activeResolved -> listOf(DotStatus.Checking to stringResource(titleRes(r.id)))
                r.apps.isNotEmpty() -> r.apps.take(3).map { dotFor(r.status) to it.app.label }
                else -> listOf(dotFor(r.status) to checkLine(r))
            }
            LinesThatFit(Modifier.weight(1f).fillMaxWidth()) {
                lines.forEachIndexed { k, (dot, text) ->
                    ItemLine(dot, text, Modifier.staggeredIn(k, state.active to state.activeResolved))
                }
            }
        }
    }
}

/**
 * The active card's item lines, 5 dp apart at the bottom of the room left: on a short card (a phone in
 * landscape) only the lines that fit whole are shown, never one cut in half.
 */
@Composable
private fun LinesThatFit(modifier: Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        val gap = 5.dp.roundToPx()
        val placeables = measurables.map { it.measure(constraints.copy(minHeight = 0)) }
        var used = 0
        val shown = placeables.takeWhile { p ->
            val next = used + (if (used > 0) gap else 0) + p.height
            (next <= constraints.maxHeight).also { if (it) used = next }
        }
        layout(constraints.maxWidth, constraints.maxHeight) {
            var y = constraints.maxHeight - used
            for (p in shown) {
                p.place(0, y)
                y += p.height + gap
            }
        }
    }
}

/**
 * Item [index] fades and rises 8 dp into place, 90 ms after the one before (tokens: 350 ms), each
 * time [key] changes. Without motion it is simply there.
 */
@Composable
private fun Modifier.staggeredIn(index: Int, key: Any): Modifier {
    val motion = LocalMotion.current
    val k = remember(key) { Animatable(if (motion) 0f else 1f) }
    LaunchedEffect(key, motion) {
        if (!motion) return@LaunchedEffect k.snapTo(1f)
        delay(index * 90L)
        k.animateTo(1f, tween(350, easing = NovrinEasing.Ease))
    }
    return graphicsLayer {
        alpha = k.value
        translationY = (1f - k.value) * 8.dp.toPx()
    }
}

@Composable
private fun ItemLine(dot: DotStatus, text: String, modifier: Modifier = Modifier) {
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(Color(0x1FFFFFFF)).padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StatusDot(dot, size = 10.dp)
        Spacer(Modifier.width(10.dp))
        Text(text, Modifier.weight(1f), style = NovrinType.Caption.copy(color = NovrinColors.Text), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun DoneRows(report: Report, selected: String?, onSelect: (String) -> Unit, warn: (@Composable () -> Unit)?, modifier: Modifier) {
    Column(
        modifier.verticalScroll(rememberScrollState()).padding(bottom = 8.dp),
        verticalArrangement = Arrangement.spacedBy(NovrinSpace.TileGap),
    ) {
        Summary(report)
        warn?.invoke()
        Spacer(Modifier.height(2.dp))
        for (r in report.results) {
            CheckRow(
                r.id, r, Modifier.fillMaxWidth().heightIn(min = 56.dp), twoLine = true,
                selected = selected == r.id.name, onClick = { onSelect(r.id.name) },
            )
        }
    }
}

@Composable
private fun Summary(report: Report) {
    val score = report.score
    GlassCard(Modifier.fillMaxWidth().heightIn(min = 120.dp), radius = NovrinRadii.Summary, contentPadding = PaddingValues(16.dp)) {
        Row(Modifier.align(Alignment.CenterStart), verticalAlignment = Alignment.CenterVertically) {
            val value = score.value
            val band = score.band
            if (value != null && band != null) {
                val word = stringResource(bandRes(band))
                val good = band == Band.GOOD
                ScoreRing(value, word, size = 80.dp, good = good)
                Spacer(Modifier.width(16.dp))
                Column {
                    Text(stringResource(R.string.done_label), style = NovrinType.TileLabel)
                    Text(word, style = NovrinType.Grade.copy(color = scoreColor(good)))
                    SummaryCounts(score.attention, score.unknown)
                }
            } else {
                Column {
                    Text(stringResource(R.string.done_label), style = NovrinType.TileLabel)
                    Text(stringResource(R.string.score_none), style = NovrinType.Body)
                }
            }
        }
    }
}

@Composable
private fun SummaryCounts(attention: Int, unknown: Int) {
    if (attention > 0) {
        CountLine(DotStatus.Attention, pluralStringResource(R.plurals.summary_attention, attention, attention))
    } else {
        CountLine(DotStatus.Ok, stringResource(R.string.summary_none))
    }
    if (unknown > 0) CountLine(DotStatus.Unknown, pluralStringResource(R.plurals.summary_unknown, unknown, unknown))
}

@Composable
private fun CountLine(dot: DotStatus, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        StatusDot(dot, size = 6.dp)
        Spacer(Modifier.width(8.dp))
        Text(text, style = NovrinType.Caption.copy(color = NovrinColors.Text2))
    }
}

/**
 * One check's row: emblem, title, its one-line result (or "Waiting") and the dot. Attention rows are
 * amber-tinted and unknown ones grey (tokens section 1), never red. Done rows put the result under
 * the title ([twoLine]): Android's result lines are longer than the mockup's.
 */
@Composable
private fun CheckRow(
    id: CheckId,
    r: CheckResult?,
    modifier: Modifier,
    twoLine: Boolean,
    selected: Boolean = false,
    onClick: (() -> Unit)? = null,
) {
    val (tint, border) = when {
        selected -> Color(0x593554D1) to NovrinColors.Focus
        r?.status == Status.ATTENTION -> Color(0x4DF59E0B) to Color(0x61FBBF24)
        r?.status == Status.UNKNOWN -> Color(0x2E94A3B8) to NovrinColors.GlassBorder
        else -> Color.Transparent to NovrinColors.GlassBorder
    }
    val shape = RoundedCornerShape(NovrinRadii.Tile)
    val title = stringResource(titleRes(id))
    val line = if (r == null) stringResource(R.string.waiting) else checkLine(r)
    val dot = if (r == null) DotStatus.Waiting else dotFor(r.status)
    GlassCard(
        modifier.fillMaxWidth().clip(shape).background(EllipseRadial(Offset(1f, 0f), .7f, .9f, tint, .7f), shape)
            .then(if (onClick != null) Modifier.semantics { this.selected = selected } else Modifier),
        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 8.dp),
        border = border,
        role = Role.Button,
        onClick = onClick,
    ) {
        Row(Modifier.align(Alignment.CenterStart), verticalAlignment = Alignment.CenterVertically) {
            Emblem(emblemFor(id), size = 28.dp, saturation = if (r == null) .45f else 1f)
            Spacer(Modifier.width(12.dp))
            if (twoLine) {
                Column(Modifier.weight(1f)) {
                    Text(title, style = NovrinType.TileLabel.copy(color = NovrinColors.Text))
                    Text(line, style = NovrinType.Caption.copy(color = NovrinColors.Text2), maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            } else {
                // The title keeps its room (the longest is about 205 dp); the result takes what is left.
                Text(title, Modifier.widthIn(max = 210.dp), style = NovrinType.TileLabel.copy(color = NovrinColors.Text), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.width(8.dp))
                Text(
                    line, Modifier.weight(1f), style = NovrinType.Caption.copy(color = NovrinColors.Text2),
                    textAlign = TextAlign.End, maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.width(10.dp))
            StatusDot(dot)
            Spacer(Modifier.width(4.dp))
        }
    }
}

internal fun emblemFor(id: CheckId): ShieldEmblem = when (id) {
    CheckId.SCREEN_LOCK -> ShieldEmblem.ScreenLock
    CheckId.SECURITY_PATCH -> ShieldEmblem.SecurityUpdates
    CheckId.DEVELOPER_OPTIONS -> ShieldEmblem.DeveloperOptions
    CheckId.INSTALL_APPS -> ShieldEmblem.AppInstallers
    CheckId.ACCESSIBILITY, CheckId.DEVICE_ADMIN -> ShieldEmblem.AccessibilityAdmin
    CheckId.RISKY_PERMISSIONS -> ShieldEmblem.SensitivePermissions
    CheckId.PRIVATE_DNS -> ShieldEmblem.PrivateDns
}

internal fun dotFor(status: Status): DotStatus = when (status) {
    Status.OK -> DotStatus.Ok
    Status.ATTENTION -> DotStatus.Attention
    Status.UNKNOWN -> DotStatus.Unknown
}

internal fun statusColor(status: Status): Color = when (status) {
    Status.OK -> NovrinColors.Ok
    Status.ATTENTION -> NovrinColors.Attention
    Status.UNKNOWN -> NovrinColors.Unknown
}
