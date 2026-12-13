package family.littlecolors

import android.content.Context
import android.content.res.Resources
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.io.IOException
import kotlin.random.Random

/** Call from the main thread, independently of the Sound setting. */
internal class MusicController(context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private val appContext = context.applicationContext
    private val tracks = intArrayOf(
        R.raw.lullaby, R.raw.lullaby_starlight, R.raw.lullaby_cradle,
        R.raw.lullaby_kalimba, R.raw.lullaby_meadow,
    )
    private val playback = MusicPlayback(
        trackCount = tracks.size,
        open = { index, failed -> openTrack(tracks[index], failed) },
        now = SystemClock::uptimeMillis,
        schedule = { delay, task ->
            val runnable = Runnable { task() }
            handler.postDelayed(runnable, delay)
            val cancel: () -> Unit = { handler.removeCallbacks(runnable) }
            cancel
        },
    )

    fun sync(playing: Boolean, resumed: Boolean, musicEnabled: Boolean) =
        playback.sync(playing, resumed, musicEnabled)

    fun setSpeaking(speaking: Boolean) = playback.setSpeaking(speaking)
    fun nextDrawing() = playback.nextDrawing()
    fun suspendForReveal() = playback.suspendForReveal()
    fun release() = playback.release()

    private fun openTrack(resource: Int, failed: () -> Unit): MusicVoice? {
        val player = MediaPlayer()
        try {
            player.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            appContext.resources.openRawResourceFd(resource).use { descriptor ->
                if (descriptor == null) {
                    Log.e(TAG, "Music resource $resource has no file descriptor")
                    player.release()
                    return null
                }
                player.setDataSource(descriptor.fileDescriptor, descriptor.startOffset, descriptor.length)
            }
            player.isLooping = true
            player.setVolume(0f, 0f)
            player.setOnErrorListener { _, what, extra ->
                Log.e(TAG, "Music resource $resource failed (what=$what, extra=$extra)")
                failed()
                true
            }
            player.prepare()
            player.start()
            return object : MusicVoice {
                override fun volume(value: Float) {
                    try {
                        player.setVolume(value, value)
                    } catch (error: IllegalStateException) {
                        Log.e(TAG, "Could not adjust music resource $resource", error)
                        failed()
                    }
                }

                override fun release() {
                    player.setOnErrorListener(null)
                    player.release()
                }
            }
        } catch (error: IOException) {
            Log.e(TAG, "Could not read music resource $resource", error)
        } catch (error: Resources.NotFoundException) {
            Log.e(TAG, "Missing music resource $resource", error)
        } catch (error: IllegalArgumentException) {
            Log.e(TAG, "Invalid music resource $resource", error)
        } catch (error: IllegalStateException) {
            Log.e(TAG, "Could not start music resource $resource", error)
        }
        player.release()
        return null
    }

    private companion object {
        const val TAG = "MusicController"
    }
}

internal fun pickRandomMusicTrackIndex(
    totalTracks: Int,
    currentIndex: Int,
    random: (Int) -> Int = { Random.nextInt(it) },
): Int {
    if (totalTracks <= 1) return 0
    if (currentIndex !in 0 until totalTracks) return random(totalTracks)
    return (currentIndex + 1 + random(totalTracks - 1)) % totalTracks
}

internal interface MusicVoice {
    fun volume(value: Float)
    fun release()
}

/**
 * Android-free playback coordinator. One cancellable clock drives every envelope,
 * including outgoing tracks, so pause cannot leave an older crossfade playing.
 */
internal class MusicPlayback(
    private val trackCount: Int,
    private val open: (Int, () -> Unit) -> MusicVoice?,
    private val now: () -> Long,
    private val schedule: (Long, () -> Unit) -> (() -> Unit),
    private val random: (Int) -> Int = { Random.nextInt(it) },
) {
    private class Track(val voice: MusicVoice, var started: Long) {
        var gain = 0f
        var startGain = 0f
        var fadingOut = false
        var duration = 850L
    }

    private val tracks = mutableListOf<Track>()
    private var current: Track? = null
    private var index = -1
    private var playing = false
    private var resumed = false
    private var musicEnabled = true
    private var suspended = false
    private var speaking = false
    private var released = false
    private var generation = 0L
    private var cancelTick: (() -> Unit)? = null

    private fun allowed() = !released && playing && resumed && musicEnabled && !suspended

    fun sync(playing: Boolean, resumed: Boolean, musicEnabled: Boolean) {
        if (released) return
        this.playing = playing
        this.resumed = resumed
        this.musicEnabled = musicEnabled
        if (!playing || !resumed || !musicEnabled) {
            stopAll()
        } else if (allowed() && current == null) {
            if (index < 0) index = pickRandomMusicTrackIndex(trackCount, -1, random)
            start(480)
        }
    }

    fun setSpeaking(speaking: Boolean) {
        if (released) return
        this.speaking = speaking
        update()
        queueTick()
    }

    fun nextDrawing() {
        if (released) return
        suspended = false
        index = pickRandomMusicTrackIndex(trackCount, index, random)
        update()
        current?.let { fadeOut(it, 650) }
        current = null
        if (allowed()) start(850) else stopAll()
    }

    fun suspendForReveal() {
        if (released) return
        suspended = true
        update()
        // Shorten existing outgoing fades too: no previous drawing may bleed into a reveal.
        tracks.forEach { fadeOut(it, 220) }
        current = null
        queueTick()
    }

    fun release() {
        if (released) return
        released = true
        stopAll()
    }

    private fun start(duration: Long) {
        var opened: Track? = null
        val voice = open(index) {
            opened?.let { failed ->
                if (tracks.remove(failed)) failed.voice.release()
                if (current === failed) current = null
                queueTick()
            }
        }
        if (voice != null) {
            val track = Track(voice, now()).also { it.duration = duration }
            opened = track
            tracks.add(track)
            current = track
        }
        queueTick()
    }

    private fun fadeOut(track: Track, duration: Long) {
        track.fadingOut = true
        track.startGain = track.gain
        track.started = now()
        track.duration = duration
    }

    private fun update() {
        val time = now()
        // A media error can remove a track while its volume is being set.
        tracks.toList().forEach { track ->
            if (track !in tracks) return@forEach
            val progress = ((time - track.started).toFloat() / track.duration).coerceIn(0f, 1f)
            track.gain = if (track.fadingOut) track.startGain * (1f - progress) else progress
            if (track.fadingOut && progress >= 1f) {
                tracks.remove(track)
                track.voice.release()
            } else {
                track.voice.volume(track.gain * if (speaking) .34f else .5f)
            }
        }
    }

    private fun queueTick() {
        cancelTick?.invoke()
        cancelTick = null
        val token = ++generation
        if (tracks.none { it.fadingOut || it.gain < 1f }) return
        cancelTick = schedule(30) {
            if (token == generation && !released) {
                cancelTick = null
                update()
                queueTick()
            }
        }
    }

    private fun stopAll() {
        ++generation
        cancelTick?.invoke()
        cancelTick = null
        val stopped = tracks.toList()
        tracks.clear()
        current = null
        stopped.forEach { it.voice.release() }
    }
}
