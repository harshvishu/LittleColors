package family.littlecolors

import android.media.MediaPlayer
import android.os.SystemClock
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

@RunWith(AndroidJUnit4::class)
class AudioDeviceTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    @Test fun allFiveBundledMusicTracksDecodeAndAdvanceOnDevice() {
        for (resource in listOf(R.raw.lullaby, R.raw.lullaby_starlight, R.raw.lullaby_cradle,
            R.raw.lullaby_kalimba, R.raw.lullaby_meadow)) {
            lateinit var player: MediaPlayer
            var error: String? = null
            instrumentation.runOnMainSync {
                player = requireNotNull(MediaPlayer.create(instrumentation.targetContext, resource))
                player.setOnErrorListener { _, what, extra -> error = "$what/$extra"; true }
                player.isLooping = true
                player.setVolume(.5f, .5f)
                player.start()
            }
            try {
                SystemClock.sleep(250)
                instrumentation.runOnMainSync {
                    assertNull("Playback error for $resource", error)
                    assertTrue(player.isPlaying)
                    assertTrue("Track did not advance: $resource", player.currentPosition > 0)
                }
            } finally {
                instrumentation.runOnMainSync { player.release() }
            }
        }
    }

    @Test fun bundledNarrationCompletesAndClearsSpeakingState() {
        val completed = CountDownLatch(1)
        val speaking = mutableListOf<Boolean>()
        lateinit var narration: LessonNarration
        instrumentation.runOnMainSync {
            narration = LessonNarration(instrumentation.targetContext) {
                speaking.add(it)
                if (!it && true in speaking) completed.countDown()
            }
            narration.play("learning/speech/count_1.wav")
        }
        try {
            assertTrue("Narration did not complete", completed.await(10, TimeUnit.SECONDS))
            instrumentation.runOnMainSync {
                assertTrue(true in speaking)
                assertFalse(speaking.last())
            }
        } finally {
            instrumentation.runOnMainSync { narration.stop() }
        }
    }
}
