package app.tiviate

import android.view.KeyEvent
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import app.tiviate.data.GuideStyle
import app.tiviate.data.sync.SyncProgress
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The "Classic cable box" guide style: it shows, marks favorites, opens the description on Info and switches off. */
@RunWith(AndroidJUnit4::class)
class CableGuideTest {

    @get:Rule
    val rule = createEmptyComposeRule()

    private lateinit var fixtures: FixtureServer
    private lateinit var scenario: ActivityScenario<MainActivity>
    private val graph get() = ApplicationProvider.getApplicationContext<TiviateApp>().graph

    @Before
    fun setUp() {
        fixtures = FixtureServer().start()
        runBlocking {
            val id = graph.playlists.addM3uUrl("Fixture", fixtures.url("/list.m3u"), null, null)
            graph.playlists.sync(id).first { it is SyncProgress.Done || it is SyncProgress.Failed }
            graph.settings.update { it.copy(activePlaylistId = id, startFullscreen = true, guideStyle = GuideStyle.CABLE) }
        }
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitUntil(15_000) { graph.player.engine.state.value.isPlaying }
        rule.waitForIdle()
        Remote.right()
        rule.waitUntil(5_000) { rule.onAllNodesWithTagExists("guide_screen") }
        rule.waitUntil(5_000) { rule.textExists("Aurora News Show 3") }
    }

    @After
    fun tearDown() {
        scenario.close()
        fixtures.shutdown()
    }

    @Test
    fun theStyleShowsAFavoriteHeartAndSwitchesBack() {
        rule.waitUntil(5_000) { rule.onAllNodesWithTagExists("guide_cable_top") && rule.onAllNodesWithTagExists("guide_now_time") }
        org.junit.Assert.assertFalse("no hearts yet", rule.onAllNodesWithTagExists("guide_favorite"))
        val channel = graph.player.current.value!!
        runBlocking { graph.channels.toggleFavorite(channel.playlistId, channel.stableKey) }
        rule.waitUntil(5_000) { rule.onAllNodesWithTagExists("guide_favorite") }
        // A picture of the guide for a person to look at; the CI workflow copies it into its log.
        Thread.sleep(1_500)
        InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("screencap -p /sdcard/cable-guide.png").close()
        Thread.sleep(1_500)
        runBlocking { graph.settings.update { it.copy(guideStyle = GuideStyle.TIVIATE) } }
        rule.waitUntil(5_000) { !rule.onAllNodesWithTagExists("guide_cable_top") && rule.onAllNodesWithTagExists("guide_screen") }
    }

    @Test
    fun infoOpensTheDescription() {
        rule.waitForIdle()
        Remote.press(KeyEvent.KEYCODE_INFO)
        rule.waitUntil(5_000) { rule.onAllNodesWithTagExists("programme_details") }
        Remote.back()
        rule.waitUntil(5_000) { !rule.onAllNodesWithTagExists("programme_details") && rule.onAllNodesWithTagExists("guide_screen") }
    }

    @Test
    fun theGroupColumnStillOpensWithLeft() {
        rule.waitForIdle()
        Remote.left()
        rule.waitUntil(5_000) { rule.onAllNodesWithTagExists("guide_groups") }
        Thread.sleep(800)
        InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("screencap -p /sdcard/cable-groups.png").close()
        Thread.sleep(1_500)
    }
}
