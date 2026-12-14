package org.novrin.shield.ui.look

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.RadialGradientShader
import androidx.compose.ui.graphics.Shader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

private fun svg(d: String): Path = PathParser().parsePathString(d).toPath()

private fun rr(x: Float, y: Float, w: Float, h: Float, r: Float) =
    "M${x + r} ${y}H${x + w - r}A$r $r 0 0 1 ${x + w} ${y + r}V${y + h - r}A$r $r 0 0 1 ${x + w - r} ${y + h}" +
        "H${x + r}A$r $r 0 0 1 $x ${y + h - r}V${y + r}A$r $r 0 0 1 ${x + r} ${y}Z"

private fun rr(x: Int, y: Int, w: Int, h: Int, r: Int) = rr(x.toFloat(), y.toFloat(), w.toFloat(), h.toFloat(), r.toFloat())

private fun circle(cx: Float, cy: Float, r: Float) = "M${cx - r} ${cy}A$r $r 0 1 0 ${cx + r} ${cy}A$r $r 0 1 0 ${cx - r} ${cy}Z"

/**
 * Emblem bodies on the 120 grid (tokens section 8, mockup `SHAPES`): path, rotation, glyph centre,
 * highlight centre, and the lock's shackle, the chip's pins or the cube's three faces.
 */
enum class EmblemShape(
    val d: String,
    val rotation: Float = 0f,
    val glyphY: Float = 60f,
    val highlightY: Float = 20f,
    val shackle: Boolean = false,
    val pins: Boolean = false,
    val cube: Boolean = false,
) {
    Shield("M60 8C74 16 88 20 104 20V56C104 84 86 104 60 113C34 104 16 84 16 56V20C32 20 46 16 60 8Z", glyphY = 58f),
    Squircle(rr(16, 16, 88, 88, 30), -8f),
    SquircleR(rr(16, 16, 88, 88, 30), 8f),
    Disc(circle(60f, 60f, 46f)),
    Lozenge(rr(10, 28, 100, 64, 32), -10f),
    Chip(rr(24, 24, 72, 72, 18), pins = true),
    Lock(rr(20, 50, 80, 60, 18), glyphY = 80f, highlightY = 50f, shackle = true),

    /** The cube's outline; its faces are drawn separately. */
    Cube("M60 22L100 43V85L60 106L20 85V43Z", glyphY = 10f, cube = true),
}

/** White glyphs centred on 0,0 (mockup `GLYPHS`): round-capped strokes with their widths, and fills. */
enum class EmblemGlyph(val strokes: List<Pair<String, Float>>, val fills: List<String> = emptyList()) {
    Check(listOf("M-16 0L-5 11L17 -12" to 9f)),
    Keyhole(emptyList(), listOf(circle(0f, -5f, 7.5f), rr(-3.5f, -2f, 7f, 17f, 3.5f))),
    Refresh(listOf("M15 -7A17 17 0 1 0 16 7" to 6.5f), listOf("M6 -18L21 -12L12 0Z")),
    Braces(
        listOf(
            ("M-9 -19C-16 -19 -17 -16 -17 -11V-5C-17 -1 -19 0 -23 0C-19 0 -17 1 -17 5V11C-17 16 -16 19 -9 19" +
                "M9 -19C16 -19 17 -16 17 -11V-5C17 -1 19 0 23 0C19 0 17 1 17 5V11C17 16 16 19 9 19") to 5.5f,
        ),
    ),
    ArrowIn(listOf("M0 -2V22M-10 12L0 22L10 12" to 6f)),
    Person(listOf("M-18 -4H18M0 -4V8M0 8L-9 22M0 8L9 22" to 5.5f), listOf(circle(0f, -16f, 6.5f))),
    Eye(listOf("M-25 0Q0 -26 25 0Q0 26 -25 0Z" to 5.5f), listOf(circle(0f, 0f, 7.5f))),
    Nodes(
        listOf("M0 -14L-16 12M0 -14L16 12M-16 12H16" to 4.5f),
        listOf(circle(0f, -14f, 7f), circle(-16f, 12f, 7f), circle(16f, 12f, 7f)),
    ),
    Wifi(listOf("M-24 -4A34 34 0 0 1 24 -4M-14 6A20 20 0 0 1 14 6" to 6f), listOf(circle(0f, 16f, 5f))),
}

/**
 * Shield's emblems (mockup check list): the app's shield for the idle hero, then one per Android
 * check, in the check-up's order.
 */
enum class ShieldEmblem(val shape: EmblemShape, val glyph: EmblemGlyph, val palette: Palette) {
    App(EmblemShape.Shield, EmblemGlyph.Check, Palette.Brand),
    ScreenLock(EmblemShape.Lock, EmblemGlyph.Keyhole, Palette.Teal),
    SecurityUpdates(EmblemShape.Chip, EmblemGlyph.Refresh, Palette.Blue),
    DeveloperOptions(EmblemShape.Squircle, EmblemGlyph.Braces, Palette.Violet),
    AppInstallers(EmblemShape.Cube, EmblemGlyph.ArrowIn, Palette.Sky),
    AccessibilityAdmin(EmblemShape.SquircleR, EmblemGlyph.Person, Palette.Indigo),
    SensitivePermissions(EmblemShape.Lozenge, EmblemGlyph.Eye, Palette.Aqua),
    PrivateDns(EmblemShape.Disc, EmblemGlyph.Nodes, Palette.Teal),
    OpenWifiNotice(EmblemShape.Disc, EmblemGlyph.Wifi, Palette.Blue),
}

private class EmblemPaths(emblem: ShieldEmblem) {
    val body = svg(emblem.shape.d)
    val strokes = emblem.glyph.strokes.map { svg(it.first) to it.second }
    val fills = emblem.glyph.fills.map(::svg)
}

/**
 * A glossy emblem (tokens section 8 recipe) on a [size] square. [saturation] 1 = full, .45 = waiting
 * (tokens: waiting emblem saturation .45).
 */
@Composable
fun Emblem(emblem: ShieldEmblem, modifier: Modifier = Modifier, size: Dp = 40.dp, saturation: Float = 1f) {
    val paths = remember(emblem) { EmblemPaths(emblem) }
    Canvas(modifier.size(size)) {
        withSaturation(saturation, 1f) {
            scale(this.size.width / 120f, this.size.height / 120f, Offset.Zero) {
                drawEmblem(emblem.shape, emblem.palette, paths)
            }
        }
    }
}

private val Shackle = svg("M38 54V40A22 22 0 0 1 82 40V54")
private val ShackleShine = svg("M36 50V40A24 24 0 0 1 60 16")
private val CubeTop = svg("M60 22L100 43L60 64L20 43Z")
private val CubeLeft = svg("M20 43L60 64V106L20 85Z")
private val CubeRight = svg("M100 43V85L60 106V64Z")
private val CubeEdges = svg("M60 22L100 43V85L60 106L20 85V43ZM20 43L60 64L100 43M60 64V106")
private val Pins = listOf(42, 60, 78).flatMap { k ->
    listOf(
        svg(rr(k - 4, 12, 8, 16, 3)) to true, svg(rr(k - 4, 92, 8, 16, 3)) to false,
        svg(rr(12, k - 4, 16, 8, 3)) to true, svg(rr(92, k - 4, 16, 8, 3)) to false,
    )
}

private fun DrawScope.drawEmblem(shape: EmblemShape, p: Palette, paths: EmblemPaths) {
    val body = paths.body
    val pivot = Offset(60f, 60f)
    // Resting drop shadow 0 6 12, c3 at .85.
    translate(0f, 6f) {
        rotate(shape.rotation, pivot) {
            drawPath(body, Brush.radialGradient(listOf(p.c3.copy(alpha = .5f), Color.Transparent), pivot, 64f))
        }
    }
    if (shape.cube) {
        drawCube(p)
    } else {
        if (shape.shackle) {
            drawPath(Shackle, p.c2, style = Stroke(11f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            drawPath(ShackleShine, Color.White.copy(alpha = .45f), style = Stroke(2.5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
        if (shape.pins) for ((pin, light) in Pins) drawPath(pin, if (light) p.c1 else p.c2)
        val b = body.getBounds()
        rotate(shape.rotation, pivot) {
            // (1) body: linear over the body's box (.15,0) > (.85,1), c1 0, c2 .48, c3 1.
            drawPath(
                body,
                Brush.linearGradient(
                    0f to p.c1, .48f to p.c2, 1f to p.c3,
                    start = Offset(b.left + .15f * b.width, b.top), end = Offset(b.left + .85f * b.width, b.bottom),
                ),
            )
            // (2) bottom shade: radial at 50% 105% of the box, radius .7, c3 .9 > 0.
            drawPath(
                body,
                BoxRadial(Offset(b.center.x, b.top + 1.05f * b.height), .7f * b.width, .7f * b.height, p.c3.copy(alpha = .9f)),
            )
        }
        // (3) top highlight: ellipse 46,hy rx 62 ry 34, white .78 > 0 downwards, clipped to the body.
        rotate(shape.rotation, pivot) {
            clipPath(body) {
                rotate(-shape.rotation, pivot) { drawHighlight(shape.highlightY, 1f) }
            }
            // Rim.
            drawPath(body, Color.White.copy(alpha = .32f), style = Stroke(1.5f))
        }
    }
    // (5) glyph: a c3 copy 3 below at .42, then white > #d4e0ff.
    val white = Brush.verticalGradient(listOf(Color.White, Color(0xFFD4E0FF)), -26f, 26f)
    for ((dy, brush, alpha) in listOf(Triple(3f, Brush.linearGradient(listOf(p.c3, p.c3)), .42f), Triple(0f, white, 1f))) {
        translate(60f, shape.glyphY + dy) {
            for ((path, w) in paths.strokes) {
                drawPath(path, brush, alpha, Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            for (path in paths.fills) drawPath(path, brush, alpha)
        }
    }
}

private fun DrawScope.drawHighlight(cy: Float, alpha: Float) {
    drawOval(
        Brush.verticalGradient(listOf(Color.White.copy(alpha = .78f), Color.Transparent), cy - 34f, cy + 34f),
        topLeft = Offset(46f - 62f, cy - 34f), size = Size(124f, 68f), alpha = alpha,
    )
}

private fun DrawScope.drawCube(p: Palette) {
    drawPath(CubeTop, Brush.linearGradient(listOf(p.c1, p.c2), Offset(20f, 22f), Offset(100f, 64f)))
    drawPath(CubeLeft, Brush.verticalGradient(listOf(p.c2, p.c3), 43f, 106f))
    drawPath(CubeRight, p.c3)
    drawPath(CubeRight, p.c2, alpha = .35f)
    drawPath(CubeTop, Brush.verticalGradient(listOf(Color.White.copy(alpha = .78f), Color.Transparent), 22f, 64f), alpha = .6f)
    drawPath(CubeEdges, Color.White.copy(alpha = .3f), style = Stroke(1.5f, join = StrokeJoin.Round))
}

/** An SVG objectBoundingBox radial: an ellipse at [centre] with radii [rx], [ry], [color] > transparent. */
private class BoxRadial(val centre: Offset, val rx: Float, val ry: Float, val color: Color) : ShaderBrush() {
    override fun createShader(size: Size): Shader {
        val shader = RadialGradientShader(Offset(centre.x, centre.y * rx / ry), rx, listOf(color, color.copy(alpha = 0f)))
        shader.setLocalMatrix(android.graphics.Matrix().apply { setScale(1f, ry / rx) })
        return shader
    }

    override fun equals(other: Any?) =
        other is BoxRadial && other.centre == centre && other.rx == rx && other.ry == ry && other.color == color

    override fun hashCode() = listOf(centre, rx, ry, color).hashCode()
}

/** Draws [block] through a saturate/brightness filter when either is not 1 (CSS filter). */
internal fun DrawScope.withSaturation(saturation: Float, brightness: Float, block: DrawScope.() -> Unit) {
    if (saturation == 1f && brightness == 1f) {
        block()
        return
    }
    val m = ColorMatrix().apply { setToSaturation(saturation) }
    if (brightness != 1f) m.timesAssign(ColorMatrix(floatArrayOf(brightness, 0f, 0f, 0f, 0f, 0f, brightness, 0f, 0f, 0f, 0f, 0f, brightness, 0f, 0f, 0f, 0f, 0f, 1f, 0f)))
    drawIntoCanvas { c ->
        c.saveLayer(Rect(Offset.Zero, size), Paint().apply { colorFilter = ColorFilter.colorMatrix(m) })
        block()
        c.restore()
    }
}
