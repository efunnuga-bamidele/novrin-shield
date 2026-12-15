package org.novrin.shield.ui.look

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.novrin.shield.R
import org.novrin.shield.checkup.Band
import org.novrin.shield.checkup.ScoreRules
import kotlin.math.roundToInt

/** A result's colour (tokens section 1, status): teal when good, amber otherwise. Never red. */
fun scoreColor(good: Boolean): Color = if (good) NovrinColors.Ok else NovrinColors.Attention

/** The number shown [t] (0..1, linear time) into the count-up: cubic ease-out, 1-(1-t)^3. */
fun countUpNumber(score: Int, t: Float): Int {
    val k = 1f - (1f - t.coerceIn(0f, 1f)).let { it * it * it }
    return (score * k).roundToInt()
}

/**
 * The score ring (tokens section 9, score count-up): stroke 8 and radius 44 on a 100 box, white .14
 * track, from 12 o'clock. Good scores draw the ring gradient #7aa2ff > #2dd4bf, others amber. The
 * number and "of 100" sit inside; [label] (the grade, "Fair") is read out with the score and the
 * caller shows it beside the ring in [scoreColor].
 *
 * With [countUp] and motion on, 350 ms after it appears the ring fills over 1400 ms (ease) while the
 * number counts up; without motion it shows the final value at once.
 */
@Composable
fun ScoreRing(
    score: Int,
    label: String,
    modifier: Modifier = Modifier,
    size: Dp = 80.dp,
    good: Boolean = ScoreRules.band(score) == Band.GOOD,
    countUp: Boolean = true,
) {
    val animate = countUp && LocalMotion.current
    val t = remember(score) { Animatable(if (animate) 0f else 1f) }
    LaunchedEffect(score, animate) {
        if (animate) {
            delay(350)
            t.animateTo(1f, tween(1400, easing = LinearEasing))
        } else {
            t.snapTo(1f)
        }
    }
    val of = stringResource(R.string.score_ring_of)
    Box(
        modifier.size(size).clearAndSetSemantics { contentDescription = "$score $of, $label" },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val unit = this.size.minDimension / 100f
            val stroke = 8f * unit
            val r = 44f * unit
            val tl = Offset(center.x - r, center.y - r)
            val box = Size(r * 2, r * 2)
            drawCircle(NovrinColors.RingTrack, r, style = Stroke(stroke))
            val sweep = 360f * score.coerceIn(0, 100) / 100f * NovrinEasing.Ease.transform(t.value)
            if (sweep > 0f) {
                val brush = if (good) {
                    Brush.linearGradient(listOf(Color(0xFF7AA2FF), Color(0xFF2DD4BF)), tl, tl + Offset(box.width, box.height))
                } else {
                    Brush.linearGradient(listOf(NovrinColors.Attention, NovrinColors.Attention))
                }
                val glow = if (good) NovrinColors.Ok else NovrinColors.Attention
                drawArc(glow.copy(alpha = .2f), -90f, sweep, false, tl, box, style = Stroke(stroke + 5f * unit, cap = StrokeCap.Round))
                drawArc(brush, -90f, sweep, false, tl, box, style = Stroke(stroke, cap = StrokeCap.Round))
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(countUpNumber(score, t.value).toString(), style = NovrinType.ScoreNumber)
            Text(of, style = NovrinType.Caption.copy(fontSize = NovrinType.Overline.fontSize, lineHeight = NovrinType.Overline.lineHeight))
        }
    }
}
