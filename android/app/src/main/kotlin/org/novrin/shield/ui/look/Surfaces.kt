package org.novrin.shield.ui.look

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp

/** The phone window backdrop: navy 175deg base, blue glow top-left, teal glow bottom-right. */
fun Modifier.novrinBackdrop(): Modifier = drawBehind {
    drawRect(cssLinear(175f, 0f to NovrinColors.Base0, .45f to NovrinColors.Base1, 1f to NovrinColors.Base2))
    // radial-gradient(520px 440px at 0% 0%, rgba(53,84,209,.55), transparent 65%) on a 390x844 phone.
    drawRect(EllipseRadial(Offset(0f, 0f), 520f / 390f, 440f / 844f, Color(0x8C3554D1), .65f))
    // radial-gradient(460px 420px at 100% 100%, rgba(20,184,166,.26), transparent 65%).
    drawRect(EllipseRadial(Offset(1f, 1f), 460f / 390f, 420f / 844f, Color(0x4214B8A6), .65f))
}

@Composable
fun Backdrop(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) {
    Box(modifier.novrinBackdrop(), content = content)
}

/**
 * The app frame: the backdrop under everything, edge to edge, with the content (and [topBar] and
 * [bottomBar]) kept inside the status bar, navigation bar and cutout insets.
 */
@Composable
fun NovrinScaffold(
    modifier: Modifier = Modifier,
    topBar: @Composable () -> Unit = {},
    bottomBar: @Composable () -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    Backdrop(modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            topBar()
            Column(Modifier.weight(1f), content = content)
            bottomBar()
        }
    }
}

/**
 * A glass tile: 160deg white .085 > .035 fill, 1 dp white .10 border, phone radius 16 and
 * padding 12. Clickable when [onClick] is set, read out as [role].
 */
@Composable
fun GlassCard(
    modifier: Modifier = Modifier,
    radius: Dp = NovrinRadii.Tile,
    contentPadding: PaddingValues = PaddingValues(12.dp),
    fill: Brush = NovrinBrushes.Glass,
    border: Color = NovrinColors.GlassBorder,
    role: Role? = null,
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    val shape = RoundedCornerShape(radius)
    Box(
        modifier
            .clip(shape)
            .background(fill, shape)
            .border(1.dp, border, shape)
            .then(if (onClick != null) Modifier.clickable(role = role, onClick = onClick) else Modifier)
            .padding(contentPadding),
        content = content,
    )
}

/** A status dot's state: a check's result, or not yet run (waiting) or running (checking). */
enum class DotStatus { Ok, Attention, Unknown, Waiting, Checking }

/**
 * An 8 dp status dot with its glow (tokens section 1, status). Waiting is an empty ring; checking is
 * a ring with a turning accent arc (a three-quarter arc, still, without motion). [pulse] blinks it (1 s).
 */
@Composable
fun StatusDot(status: DotStatus, modifier: Modifier = Modifier, size: Dp = 8.dp, pulse: Boolean = false) {
    val (fill, glow) = when (status) {
        DotStatus.Ok -> NovrinColors.Ok to NovrinColors.OkGlow
        DotStatus.Attention -> NovrinColors.Attention to NovrinColors.AttentionGlow
        DotStatus.Unknown -> NovrinColors.Unknown to Color.Transparent
        DotStatus.Waiting, DotStatus.Checking -> Color.Transparent to Color.Transparent
    }
    val blink = if (pulse) loopingFloat(1f, .3f, 1000, rest = 1f).value else 1f
    val turn = if (status == DotStatus.Checking) {
        loopingFloat(0f, 360f, 900, rest = 0f, reverse = false, easing = LinearEasing).value
    } else 0f
    Canvas(modifier.size(size)) {
        val r = this.size.minDimension / 2f
        if (glow.alpha > 0f) {
            drawCircle(
                Brush.radialGradient(listOf(glow.copy(alpha = glow.alpha * blink), Color.Transparent), center, r + 10.dp.toPx()),
                radius = r + 10.dp.toPx(),
            )
        }
        val w = 1.5.dp.toPx()
        when {
            fill.alpha > 0f -> drawCircle(fill.copy(alpha = blink), r)
            status == DotStatus.Checking -> {
                drawCircle(NovrinColors.RingTrack, r - w / 2f, style = Stroke(w))
                drawArc(
                    NovrinColors.Overline, turn - 90f, 270f, false,
                    topLeft = Offset(w / 2f, w / 2f), size = Size(this.size.width - w, this.size.height - w),
                    style = Stroke(w, cap = StrokeCap.Round),
                )
            }
            else -> drawCircle(NovrinColors.DotRim, r - w / 2f, style = Stroke(w))
        }
    }
}

/** The switch (.switch): 48x28, radius 14, gradient when on, 22 dp white knob with a shadow. */
@Composable
fun NovrinSwitch(checked: Boolean, onCheckedChange: ((Boolean) -> Unit)?, modifier: Modifier = Modifier) {
    val x by animateFloatAsState(if (checked) 1f else 0f, motionSpec(spring(.65f, 300f)), label = "knob")
    val shape = RoundedCornerShape(14.dp)
    Box(
        modifier
            .size(48.dp, 28.dp)
            .clip(shape)
            .background(NovrinColors.SwitchOff, shape)
            .then(
                if (onCheckedChange != null) {
                    Modifier.toggleable(checked, role = Role.Switch, onValueChange = onCheckedChange)
                } else Modifier,
            ),
    ) {
        Box(Modifier.matchParentSize().alpha(x.coerceIn(0f, 1f)).background(NovrinBrushes.SwitchOn, shape))
        Box(
            Modifier
                .align(Alignment.CenterStart)
                .offset { IntOffset((3.dp + 20.dp * x).roundToPx(), 0) }
                .size(22.dp)
                .shadow(3.dp, CircleShape, ambientColor = Color(0x4D000000), spotColor = Color(0x4D000000))
                .background(Color.White, CircleShape),
        )
    }
}
