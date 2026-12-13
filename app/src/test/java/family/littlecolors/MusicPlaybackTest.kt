package family.littlecolors

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MusicPlaybackTest {
    @Test fun randomSelectionNeverImmediatelyRepeats() {
        for (current in 0 until 5) {
            val choices = (0 until 4).map { offset ->
                pickRandomMusicTrackIndex(5, current) { bound ->
                    assertEquals(4, bound)
                    offset
                }
            }
            assertEquals((0 until 5).filter { it != current }.toSet(), choices.toSet())
        }
        assertEquals(4, pickRandomMusicTrackIndex(5, -1) { 4 })
        assertEquals(0, pickRandomMusicTrackIndex(1, 0) { error("No random choice needed") })
        assertEquals(0, pickRandomMusicTrackIndex(0, -1) { error("No random choice needed") })
    }

    @Test fun musicHasNoSoundGateAndDucksDuringNarration() {
        val fixture = Fixture()
        fixture.music.sync(playing = true, resumed = true, musicEnabled = true)
        fixture.advance(480)
        val voice = fixture.voices.single()
        assertEquals(.5f, voice.level, .0001f)
        fixture.music.setSpeaking(true)
        assertEquals(.34f, voice.level, .0001f)
        fixture.music.setSpeaking(false)
        assertEquals(.5f, voice.level, .0001f)
    }

    @Test fun nextDrawingCrossfadesDifferentTracksWithIndependentDurations() {
        val fixture = Fixture()
        fixture.music.sync(true, true, true)
        fixture.advance(480)
        val old = fixture.voices.single()
        fixture.music.nextDrawing()
        val next = fixture.voices.last()
        assertTrue(old.index != next.index)
        assertEquals(0f, next.level, .0001f)
        fixture.advance(330)
        assertEquals(.5f * (1f - 330f / 650), old.level, .0001f)
        assertEquals(.5f * 330 / 850, next.level, .0001f)
        fixture.advance(330)
        assertEquals(1, old.releases)
        assertEquals(0, next.releases)
        fixture.advance(210)
        assertEquals(.5f, next.level, .0001f)
        assertFalse(fixture.pending())
    }

    @Test fun revealQuicklyStopsEveryTrackAndStaysSuspendedUntilNextDrawing() {
        val fixture = Fixture()
        fixture.music.sync(true, true, true)
        fixture.advance(480)
        fixture.music.nextDrawing()
        fixture.advance(120)
        fixture.music.suspendForReveal()
        fixture.advance(240)
        assertTrue(fixture.voices.all { it.releases == 1 })
        fixture.music.setSpeaking(false)
        fixture.music.sync(true, false, false)
        fixture.music.sync(false, true, true)
        fixture.music.sync(true, true, true)
        assertEquals(2, fixture.voices.size)
        assertFalse(fixture.pending())
        fixture.music.nextDrawing()
        assertEquals(3, fixture.voices.size)
        fixture.advance(870)
        assertEquals(.5f, fixture.voices.last().level, .0001f)
    }

    @Test fun pauseCancelsIncomingAndOutgoingFadesIncludingStaleCallbacks() {
        val fixture = Fixture()
        fixture.music.sync(true, true, true)
        fixture.advance(480)
        fixture.music.nextDrawing()
        fixture.advance(120)
        val staleTick = fixture.tasks.last().action
        val indexBeforePause = fixture.voices.last().index
        fixture.music.sync(true, false, true)
        assertTrue(fixture.voices.all { it.releases == 1 })
        assertFalse(fixture.pending())
        staleTick()
        fixture.advance(1000)
        assertEquals(2, fixture.voices.size)
        fixture.music.sync(true, true, true)
        staleTick()
        assertEquals(indexBeforePause, fixture.voices.last().index)
        fixture.advance(480)
        assertEquals(.5f, fixture.voices.last().level, .0001f)
    }

    @Test fun togglesAndReleaseImmediatelyStopAllPlayersWithoutRestartingStaleFades() {
        val fixture = Fixture()
        fixture.music.nextDrawing()
        assertTrue(fixture.voices.isEmpty())
        fixture.music.sync(true, true, false)
        assertTrue(fixture.voices.isEmpty())
        fixture.music.sync(true, true, true)
        fixture.advance(480)
        fixture.music.nextDrawing()
        fixture.music.sync(true, true, false)
        assertTrue(fixture.voices.all { it.releases == 1 })
        assertFalse(fixture.pending())
        fixture.music.sync(true, true, true)
        fixture.music.sync(false, true, true)
        assertTrue(fixture.voices.all { it.releases == 1 })
        fixture.music.sync(true, true, true)
        val staleTick = fixture.tasks.last().action
        fixture.music.release()
        fixture.music.release()
        staleTick()
        fixture.music.sync(true, true, true)
        fixture.music.nextDrawing()
        fixture.music.setSpeaking(true)
        fixture.music.suspendForReveal()
        assertEquals(4, fixture.voices.size)
        assertTrue(fixture.voices.all { it.releases == 1 })
        assertFalse(fixture.pending())
    }

    @Test fun failedMediaDoesNotLeaveAFadeRunningAndCanRetryOnSync() {
        val fixture = Fixture()
        fixture.music.sync(true, true, true)
        fixture.voices.single().fail()
        assertEquals(1, fixture.voices.single().releases)
        assertFalse(fixture.pending())
        fixture.music.sync(true, true, true)
        fixture.advance(480)
        assertEquals(.5f, fixture.voices.last().level, .0001f)
    }

    private class Voice(val index: Int, val fail: () -> Unit) : MusicVoice {
        var level = 0f
        var releases = 0
        override fun volume(value: Float) {
            check(releases == 0) { "A cancelled fade touched a released player" }
            level = value
        }
        override fun release() {
            releases++
        }
    }

    private class Task(val at: Long, val action: () -> Unit) {
        var cancelled = false
    }

    private class Fixture {
        var time = 0L
        val voices = mutableListOf<Voice>()
        val tasks = mutableListOf<Task>()
        val music = MusicPlayback(
            trackCount = 5,
            open = { index, fail -> Voice(index, fail).also { voices.add(it) } },
            now = { time },
            schedule = { delay, action ->
                val task = Task(time + delay, action)
                tasks.add(task)
                val cancel: () -> Unit = { task.cancelled = true }
                cancel
            },
            random = { 0 },
        )

        fun pending() = tasks.any { !it.cancelled }

        fun advance(milliseconds: Long) {
            val end = time + milliseconds
            while (true) {
                val task = tasks.filter { !it.cancelled && it.at <= end }.minByOrNull { it.at }
                    ?: break
                time = task.at
                task.cancelled = true
                task.action()
            }
            time = end
        }
    }
}
