package org.novrin.shield.ui.look

import android.provider.Settings
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.StartOffset
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** Animations run unless the person set the animator duration scale to 0 (tokens section 9). */
fun motionEnabled(animatorDurationScale: Float): Boolean = animatorDurationScale != 0f

/** Reads Settings.Global.ANIMATOR_DURATION_SCALE once per composition entry. */
@Composable
fun rememberMotionEnabled(): Boolean {
    val resolver = LocalContext.current.contentResolver
    return remember(resolver) {
        motionEnabled(Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f))
    }
}

/** [spec] when motion is on, otherwise an instant change (tokens: durations become 1 ms). */
@Composable
fun <T> motionSpec(spec: FiniteAnimationSpec<T>): FiniteAnimationSpec<T> = motionSpec(LocalMotion.current, spec)

/** [spec] when [motion] is on, otherwise instant; for non-composable lambdas (transition specs). */
fun <T> motionSpec(motion: Boolean, spec: FiniteAnimationSpec<T>): FiniteAnimationSpec<T> = if (motion) spec else snap()

/**
 * A value looping between [from] and [to] over [periodMs] (reversing), starting [delayMs] in.
 * Without motion it stays at [rest].
 */
@Composable
fun loopingFloat(
    from: Float,
    to: Float,
    periodMs: Int,
    rest: Float = from,
    reverse: Boolean = true,
    delayMs: Int = 0,
    easing: androidx.compose.animation.core.Easing = FastOutSlowInEasing,
): State<Float> {
    if (!LocalMotion.current) return rememberUpdatedState(rest)
    val t = rememberInfiniteTransition(label = "loop")
    return t.animateFloat(
        initialValue = from,
        targetValue = to,
        animationSpec = infiniteRepeatable(
            animation = tween(if (reverse) periodMs / 2 else periodMs, easing = easing),
            repeatMode = if (reverse) RepeatMode.Reverse else RepeatMode.Restart,
            initialStartOffset = StartOffset(delayMs),
        ),
        label = "loop",
    )
}

/** Breathing (tokens: scale 1 > 1.06, opacity .85 > 1, 3.6-5 s). Static without motion. */
@Composable
fun Modifier.breathing(periodMs: Int = 3600, enabled: Boolean = true): Modifier {
    val k = loopingFloat(0f, 1f, periodMs, rest = 1f)
    return if (!enabled) this else graphicsLayer {
        val v = k.value
        scaleX = 1f + .06f * v
        scaleY = 1f + .06f * v
        alpha = .85f + .15f * v
    }
}

/**
 * Three rings growing out of the centre (tokens: 2.1 s, staggered .7 s, scale .95 > 1.9, opacity .9 >
 * 0). Ring diameter at scale 1 is [diameter]. Nothing is drawn without motion or when not [active].
 */
@Composable
fun Ripples(active: Boolean, diameter: Dp, modifier: Modifier = Modifier, color: Color = Color(0xBFA5D6FF)) {
    if (!active || !LocalMotion.current) {
        Box(modifier)
        return
    }
    val phases = (0 until 3).map { i ->
        loopingFloat(0f, 1f, 2100, reverse = false, delayMs = i * 700, easing = LinearEasing)
    }
    Canvas(modifier) {
        val r = diameter.toPx() / 2f
        for (p in phases) {
            val k = NovrinEasing.Ease.transform(p.value)
            drawCircle(
                color = color.copy(alpha = color.alpha * (.9f * (1f - k))),
                radius = r * (.95f + .95f * k),
                style = Stroke(1.5.dp.toPx()),
            )
        }
    }
}
