package org.novrin.shield.ui

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.novrin.shield.checkup.CheckId
import org.novrin.shield.ui.look.NovrinTheme
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** What the Shield screen does, not how it looks: rows open their detail, the settings switch, sheets, touch targets. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w390dp-h844dp-xxhdpi")
class ShieldScreenBehaviourTest {
    @get:Rule val rule = createComposeRule()

    private val done = RunState(report = Samples.mixed)
    private val toggled = mutableListOf<Boolean>()
    private val wifi = Samples.wifi.copy(onToggle = { toggled += it })

    private fun show(state: RunState, selection: String? = null) =
        rule.setContent { NovrinTheme(motion = false) { ShieldScreen(state, wifi, {}, {}, selection) } }

    @Test
    fun `tapping a done row opens the detail sheet for that check`() {
        show(done)
        rule.onAllNodesWithText("Why it matters").assertCountEquals(0)
        rule.onNodeWithText("Developer options are on.").performClick()
        rule.onNodeWithText("Why it matters").assertExists()
        rule.onNodeWithText("Open Developer options").assertExists()
        rule.onAllNodesWithText("Open Install unknown apps").assertCountEquals(0)
    }

    @Test
    fun `the settings switch row is one toggleable switch, read with its label`() {
        show(RunState(), WIFI_NOTICE)
        val row = rule.onNode(isToggleable() and hasText("Open Wi-Fi notice", substring = true))
        row.assertIsOn()
        row.assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Switch))
        row.performClick()
        assertEquals(listOf(false), toggled)
        rule.onAllNodes(isToggleable()).assertCountEquals(1)
    }

    @Test
    fun `an open sheet hides the screen behind it from TalkBack`() {
        show(RunState(), WIFI_NOTICE)
        rule.onAllNodesWithText("Check-up").assertCountEquals(0)
        rule.onAllNodesWithContentDescription("Settings").assertCountEquals(0)
        rule.onNodeWithText("What this does").assertExists()
    }

    @Test
    fun `an open detail sheet hides the rows behind it`() {
        show(done, CheckId.DEVELOPER_OPTIONS.name)
        rule.onAllNodesWithText("Check-up done").assertCountEquals(0)
        rule.onAllNodesWithText("A PIN, pattern or password is set.").assertCountEquals(0)
        rule.onNodeWithText("Why it matters").assertExists()
    }

    @Test
    fun `a closing detail sheet keeps its content while it slides out`() {
        rule.mainClock.autoAdvance = false
        rule.setContent { NovrinTheme(motion = true) { ShieldScreen(done, wifi, {}, {}, CheckId.DEVELOPER_OPTIONS.name) } }
        rule.mainClock.advanceTimeBy(2_000)
        rule.onNodeWithText("Not now").performClick()
        rule.mainClock.advanceTimeBy(100)
        rule.onNodeWithText("Why it matters").assertExists()
        rule.mainClock.advanceTimeBy(2_000)
        rule.onAllNodesWithText("Why it matters").assertCountEquals(0)
    }

    /** The active card, from its overline to its last item line, lies inside the scrolling rows. */
    private fun assertActiveCardVisible(overline: String, lastLine: String) {
        val rows = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)).fetchSemanticsNode()
        val top = rule.onNodeWithText(overline).fetchSemanticsNode()
        val bottom = rule.onNodeWithText(lastLine).fetchSemanticsNode()
        val viewTop = rows.positionInRoot.y
        val viewBottom = viewTop + rows.size.height
        assertTrue("card top ${top.positionInRoot.y} above the rows' top $viewTop", top.positionInRoot.y >= viewTop - 1)
        val cardBottom = bottom.positionInRoot.y + bottom.size.height
        assertTrue("card bottom $cardBottom below the rows' bottom $viewBottom", cardBottom <= viewBottom + 1)
    }

    @Test
    @Config(qualifiers = "w390dp-h700dp-xxhdpi")
    fun `on a short phone the last check's active card is scrolled fully into view`() {
        show(Samples.running(Samples.mixed, 7, resolved = true))
        assertActiveCardVisible("CHECK 8 OF 8", "Android did not let the check-up read this.")
    }

    @Test
    @Config(qualifiers = "w800dp-h360dp-land-xxhdpi")
    fun `in landscape the last check's active card fits and is fully in view`() {
        show(Samples.running(Samples.mixed, 7, resolved = true))
        assertActiveCardVisible("CHECK 8 OF 8", "Android did not let the check-up read this.")
    }

    private fun assertTouchTargets(min: Int) {
        val clickable = SemanticsMatcher.keyIsDefined(SemanticsActions.OnClick)
        val nodes = rule.onAllNodes(clickable).fetchSemanticsNodes()
        assertTrue("expected at least $min clickable nodes, found ${nodes.size}", nodes.size >= min)
        val small = nodes.filter { n ->
            with(rule.density) { n.boundsInRoot.width < 48.dp.toPx() - 1 || n.boundsInRoot.height < 48.dp.toPx() - 1 }
        }
        assertEquals(emptyList<String>(), small.map { it.config.toString() })
    }

    @Test
    fun `every clickable on the done screen is at least 48 dp`() {
        show(done)
        assertTouchTargets(min = 10)
    }

    @Test
    fun `every clickable in the detail sheet is at least 48 dp`() {
        show(done, CheckId.PRIVATE_DNS.name)
        assertTouchTargets(min = 4)
    }

    @Test
    fun `every clickable in the settings sheet is at least 48 dp`() {
        show(RunState(), WIFI_NOTICE)
        assertTouchTargets(min = 3)
    }
}
