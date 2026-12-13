package family.littlecolors

import android.content.Intent
import android.app.ActivityManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Rect
import android.graphics.PointF
import android.graphics.PathMeasure
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.widget.Button
import android.widget.FrameLayout
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class NativeParityTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private lateinit var activity: PlayActivity

    @Before fun launch() {
        instrumentation.uiAutomation.serviceInfo = instrumentation.uiAutomation.serviceInfo.apply {
            flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
        }
        activity = instrumentation.startActivitySync(
            Intent(instrumentation.targetContext, PlayActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        ) as PlayActivity
    }

    @After fun close() {
        instrumentation.runOnMainSync {
            activity.stopLockTask()
            activity.finish()
        }
    }

    private fun board(mode: DrawingBoard.Mode, completed: () -> Unit = {}): DrawingBoard {
        lateinit var board: DrawingBoard
        instrumentation.runOnMainSync {
            board = DrawingBoard(activity, { if (it == Cue.FINISH) completed() }, {}, {})
            board.open(0, mode)
            activity.setContentView(FrameLayout(activity).apply {
                addView(board, FrameLayout.LayoutParams(600, 600))
            })
        }
        instrumentation.waitForIdleSync()
        return board
    }

    private fun touch(view: View, action: Int, x: Float = 200f, y: Float = 200f) {
        instrumentation.runOnMainSync {
            val now = SystemClock.uptimeMillis()
            MotionEvent.obtain(now, now, action, x, y, 0).also {
                view.dispatchTouchEvent(it)
                it.recycle()
            }
        }
    }

    @Test fun completionCelebrationDrawsAbovePlayWithoutTakingTouch() {
        lateinit var confetti: Confetti
        instrumentation.runOnMainSync {
            confetti = Confetti(activity)
            activity.setContentView(FrameLayout(activity).apply {
                addView(confetti, FrameLayout.LayoutParams(600, 600))
            })
        }
        instrumentation.waitForIdleSync()
        instrumentation.runOnMainSync { confetti.burst(true) }
        SystemClock.sleep(300)
        instrumentation.runOnMainSync {
            val bitmap = Bitmap.createBitmap(600, 600, Bitmap.Config.ARGB_8888)
            confetti.draw(Canvas(bitmap))
            var visible = false
            for (x in 0 until 600 step 3) {
                for (y in 0 until 600 step 3) {
                    if (bitmap.getPixel(x, y) != 0) visible = true
                }
            }
            assertTrue("Completion should render visible confetti", visible)
            val event = MotionEvent.obtain(
                0, 0, MotionEvent.ACTION_DOWN, 300f, 300f, 0
            )
            try {
                assertFalse(confetti.dispatchTouchEvent(event))
            } finally {
                event.recycle()
            }
            bitmap.recycle()
        }
    }

    @Test fun freehandFinishLocksInkAndSurvivesThemeChange() {
        var completions = 0
        val board = board(DrawingBoard.Mode.FREEHAND) { completions++ }
        touch(board, MotionEvent.ACTION_DOWN)
        touch(board, MotionEvent.ACTION_MOVE, 250f, 230f)
        touch(board, MotionEvent.ACTION_UP, 250f, 230f)
        instrumentation.runOnMainSync {
            assertTrue(board.hasFreehandInk())
            board.darkMode = true
            assertTrue(board.hasFreehandInk())
            board.finishFreehand()
            board.finishFreehand()
            assertTrue(board.done)
            assertEquals(1, completions)
        }
        lateinit var before: Bitmap
        instrumentation.runOnMainSync { before = board.snapshotBitmap() }
        touch(board, MotionEvent.ACTION_DOWN, 300f, 300f)
        touch(board, MotionEvent.ACTION_MOVE, 400f, 400f)
        touch(board, MotionEvent.ACTION_UP, 400f, 400f)
        instrumentation.runOnMainSync {
            assertTrue(board.done)
            assertEquals(1, completions)
            assertEquals(600, before.width)
            before.recycle()
        }
    }

    @Test fun assistedCancelStopsProgress() {
        val board = board(DrawingBoard.Mode.ASSISTED)
        touch(board, MotionEvent.ACTION_DOWN)
        SystemClock.sleep(180)
        touch(board, MotionEvent.ACTION_CANCEL)
        lateinit var stopped: Bitmap
        instrumentation.runOnMainSync { stopped = board.snapshotBitmap() }
        SystemClock.sleep(180)
        instrumentation.runOnMainSync {
            val later = board.snapshotBitmap()
            assertTrue("A cancelled touch must not continue drawing", stopped.sameAs(later))
            stopped.recycle()
            later.recycle()
        }
    }

    @Test fun followRequiresMovementAndCancelStopsPendingMotion() {
        val board = board(DrawingBoard.Mode.FOLLOW)
        val target = PointF()
        instrumentation.runOnMainSync { board.guidePoint(0f, target) }
        touch(board, MotionEvent.ACTION_DOWN, target.x, target.y)
        lateinit var held: Bitmap
        instrumentation.runOnMainSync { held = board.snapshotBitmap() }
        SystemClock.sleep(180)
        instrumentation.runOnMainSync {
            val stationary = board.snapshotBitmap()
            assertTrue("A stationary Follow Along hold must not paint", held.sameAs(stationary))
            stationary.recycle()
        }
        repeat(12) {
            instrumentation.runOnMainSync { board.guidePoint(1f, target) }
            touch(board, MotionEvent.ACTION_MOVE, target.x + 2f, target.y)
            SystemClock.sleep(25)
        }
        touch(board, MotionEvent.ACTION_UP, target.x, target.y)
        SystemClock.sleep(180)
        instrumentation.runOnMainSync {
            val moved = board.snapshotBitmap()
            assertFalse("Near-guide movement must advance Follow Along", held.sameAs(moved))
            held.recycle()
            moved.recycle()
            board.guidePoint(0f, target)
        }
        touch(board, MotionEvent.ACTION_DOWN, target.x, target.y)
        instrumentation.runOnMainSync { board.guidePoint(1f, target) }
        touch(board, MotionEvent.ACTION_MOVE, target.x + 2f, target.y)
        touch(board, MotionEvent.ACTION_CANCEL, target.x, target.y)
        lateinit var cancelled: Bitmap
        instrumentation.runOnMainSync { cancelled = board.snapshotBitmap() }
        SystemClock.sleep(180)
        instrumentation.runOnMainSync {
            val later = board.snapshotBitmap()
            assertTrue("Cancel must discard pending Follow Along motion", cancelled.sameAs(later))
            cancelled.recycle()
            later.recycle()
        }
    }

    @Test fun followAcceptsFarOutlineEntryAndReverseScribblingWithoutGuideChasing() {
        val board = board(DrawingBoard.Mode.FOLLOW)
        val path = pictures[0].outlines.first()
        val measure = PathMeasure(path, false)
        val point = FloatArray(2)
        fun location(fraction: Float): PointF {
            measure.getPosTan(measure.length * fraction, point, null)
            return PointF(-20f + point[0] * 2f, point[1] * 2f)
        }
        lateinit var before: Bitmap
        instrumentation.runOnMainSync { before = board.snapshotBitmap() }
        val entry = location(.6f)
        touch(board, MotionEvent.ACTION_DOWN, entry.x, entry.y)
        for (step in 0..5) {
            val next = location(.6f - step * .01f)
            touch(board, MotionEvent.ACTION_MOVE, next.x, next.y)
        }
        touch(board, MotionEvent.ACTION_CANCEL)
        instrumentation.runOnMainSync {
            val after = board.snapshotBitmap()
            assertFalse("Reverse movement far from the initial guide must mark the outline", before.sameAs(after))
            assertFalse(board.choosing)
            assertEquals("Draw on the dotted outline", board.hint)
            before.recycle()
            after.recycle()
        }
    }

    @Test fun followPaintAppearsUnderFingerAndStaysInsideTarget() {
        val board = board(DrawingBoard.Mode.FOLLOW)
        val measure = PathMeasure(pictures[0].outlines.first(), false)
        val point = FloatArray(2)
        measure.getPosTan(measure.length, point, null)
        touch(board, MotionEvent.ACTION_DOWN, -20f + point[0] * 2f, point[1] * 2f)
        var distance = measure.length
        while (distance > 0f) {
            distance = (distance - 4f).coerceAtLeast(0f)
            measure.getPosTan(distance, point, null)
            touch(board, MotionEvent.ACTION_MOVE, -20f + point[0] * 2f, point[1] * 2f)
        }
        touch(board, MotionEvent.ACTION_UP)
        lateinit var before: Bitmap
        instrumentation.runOnMainSync {
            assertTrue(board.choosing)
            board.pick(0xfff02030.toInt())
            before = board.snapshotBitmap()
        }
        touch(board, MotionEvent.ACTION_DOWN, 240f, 260f)
        touch(board, MotionEvent.ACTION_MOVE, 360f, 260f)
        touch(board, MotionEvent.ACTION_CANCEL)
        instrumentation.runOnMainSync {
            val after = board.snapshotBitmap()
            assertEquals(0xfff02030.toInt(), after.getPixel(290, 260))
            assertEquals(before.getPixel(140, 260), after.getPixel(140, 260))
            assertEquals(before.getPixel(300, 100), after.getPixel(300, 100))
            assertFalse(board.done)
            before.recycle()
            after.recycle()
        }
    }

    @Test fun learningRevealTapsReplayWithoutResettingCountAssignments() {
        val lesson = loadLearningBooks(activity).getValue(LearningBook.NUMBERS)[2]
        var replay = 0
        val counted = mutableListOf<Int>()
        lateinit var illustration: LessonIllustration
        instrumentation.runOnMainSync {
            illustration = LessonIllustration(activity, lesson, { counted.add(it) }, { replay++ })
            activity.setContentView(FrameLayout(activity).apply {
                addView(illustration, FrameLayout.LayoutParams(600,600))
            })
        }
        instrumentation.waitForIdleSync()
        fun tap(x: Float, y: Float = 300f) {
            touch(illustration, MotionEvent.ACTION_DOWN, x, y)
            touch(illustration, MotionEvent.ACTION_UP, x, y)
        }
        tap(500f)
        tap(500f)
        tap(100f)
        tap(0f, 0f)
        instrumentation.runOnMainSync {
            assertEquals(1,replay)
            assertEquals(listOf(1,1,2), counted)
        }
        tap(300f)
        tap(100f)
        instrumentation.runOnMainSync { assertEquals(listOf(1,1,2,3,1), counted) }
    }

    @Test fun allGalleryFiltersRemainVisibleOnANarrowPhoneWindow() {
        lateinit var dialog: GalleryDialog
        instrumentation.runOnMainSync {
            dialog = GalleryDialog(activity, false, true, {}, { _, _ -> }, {},
                { _, _, _ -> }, {})
            dialog.show()
            val density = activity.resources.displayMetrics.density
            requireNotNull(dialog.window).setLayout((336 * density).toInt(), (580 * density).toInt())
            dialog.update(emptyList())
        }
        try {
            instrumentation.waitForIdleSync()
            instrumentation.runOnMainSync {
                for (text in listOf("All", "Coloring", "Freehand", "Learning")) {
                    val control = requireNotNull(find(requireNotNull(dialog.window).decorView) {
                        it is Button && it.text.toString() == text
                    })
                    val visible = Rect()
                    assertTrue("$text is inaccessible", control.getGlobalVisibleRect(visible))
                    assertEquals("$text is clipped", control.width, visible.width())
                }
            }
        } finally {
            instrumentation.runOnMainSync { dialog.dismiss() }
        }
    }

    private fun find(view: View, predicate: (View) -> Boolean): View? {
        if (predicate(view)) return view
        if (view is ViewGroup) for (i in 0 until view.childCount) {
            find(view.getChildAt(i), predicate)?.let { return it }
        }
        return null
    }

    private fun click(text: String) {
        instrumentation.runOnMainSync {
            val button = find(activity.window.decorView) { it is Button && it.text.toString() == text }
            assertNotNull("Missing button: $text", button)
            assertTrue(requireNotNull(button).performClick())
        }
        instrumentation.waitForIdleSync()
    }

    private fun waitFor(message: String, timeout: Long = 7000, condition: () -> Boolean) {
        val deadline = SystemClock.uptimeMillis() + timeout
        while (SystemClock.uptimeMillis() < deadline) {
            if (condition()) return
            SystemClock.sleep(50)
        }
        fail(message)
    }

    private fun enterFreehand(): DrawingBoard {
        click("Coloring")
        click("Freehand")
        click("Start play")
        var result: DrawingBoard? = null
        var approved = false
        waitFor("Confirm Android's screen-pinning prompt to run the interactive pin test", 60000) {
            if (!approved) approved = activeText("Got it")
                ?.performAction(AccessibilityNodeInfo.ACTION_CLICK) == true
            instrumentation.runOnMainSync {
                result = find(activity.window.decorView) { it is DrawingBoard && it.freehand } as? DrawingBoard
            }
            result != null
        }
        return requireNotNull(result)
    }

    private fun activeText(text: String): AccessibilityNodeInfo? {
        val roots = instrumentation.uiAutomation.windows.mapNotNull { it.root } +
            listOfNotNull(instrumentation.uiAutomation.rootInActiveWindow)
        return roots.asSequence().flatMap { it.findAccessibilityNodeInfosByText(text).asSequence() }
            .firstOrNull { it.text?.toString()?.equals(text, ignoreCase = true) == true }
    }

    private fun hold(view: View, duration: Long) {
        val start = SystemClock.uptimeMillis()
        fun event(action: Int) = instrumentation.runOnMainSync {
            MotionEvent.obtain(start, SystemClock.uptimeMillis(), action, view.width / 2f, view.height / 2f, 0)
                .also { view.dispatchTouchEvent(it); it.recycle() }
        }
        event(MotionEvent.ACTION_DOWN)
        SystemClock.sleep(duration)
        event(MotionEvent.ACTION_UP)
        instrumentation.waitForIdleSync()
    }

    @Test fun cancelledHoldsDoNothingAndThemeHoldKeepsTheCorrectIcon() {
        val board = enterFreehand()
        val initialTheme = activity.getSharedPreferences("play", 0).getBoolean("darkMode", false)
        lateinit var theme: View
        lateinit var home: View
        instrumentation.runOnMainSync {
            theme = requireNotNull(find(activity.window.decorView) { it.tag == "theme-control" })
            home = requireNotNull(find(activity.window.decorView) {
                it.contentDescription?.toString() == "Hold two seconds for home"
            })
        }
        hold(theme, 180)
        assertEquals(initialTheme, activity.getSharedPreferences("play", 0).getBoolean("darkMode", false))
        hold(home, 180)
        instrumentation.runOnMainSync { assertTrue(board.isShown) }
        hold(theme, 1350)
        instrumentation.runOnMainSync {
            val dark = activity.getSharedPreferences("play", 0).getBoolean("darkMode", false)
            assertNotEquals(initialTheme, dark)
            assertEquals(if (dark) "☀" else "☾", (theme as Button).text.toString())
            assertTrue(board.isShown)
        }
    }

    @Test fun confirmedExportWaitsForAsynchronousUnpinAndReturnsToTheSameDrawing() {
        val board = enterFreehand()
        val locks = activity.getSystemService(ActivityManager::class.java)
        assertEquals(ActivityManager.LOCK_TASK_MODE_PINNED, locks.lockTaskModeState)
        instrumentation.runOnMainSync { board.finishFreehand() }
        click("Share")
        waitFor("Parent export confirmation missing") { activeText("Unpin and continue") != null }
        assertEquals(ActivityManager.LOCK_TASK_MODE_PINNED, locks.lockTaskModeState)
        assertTrue(requireNotNull(activeText("Unpin and continue"))
            .performAction(AccessibilityNodeInfo.ACTION_CLICK))
        waitFor("Share chooser did not open after confirmed unpin") {
            locks.lockTaskModeState == ActivityManager.LOCK_TASK_MODE_NONE &&
                instrumentation.uiAutomation.rootInActiveWindow?.packageName?.toString() in
                    setOf("android", "com.android.intentresolver")
        }
        assertTrue(instrumentation.uiAutomation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
        waitFor("Missing explicit return-to-play choice") { activeText("Play without pinning") != null }
        assertTrue(requireNotNull(activeText("Play without pinning"))
            .performAction(AccessibilityNodeInfo.ACTION_CLICK))
        instrumentation.waitForIdleSync()
        instrumentation.runOnMainSync {
            assertTrue(board.isShown)
            assertTrue(board.done)
        }
    }
}
