package family.littlecolors

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.graphics.Bitmap
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

@Suppress("DEPRECATION")
@RunWith(AndroidJUnit4::class)
class GalleryExportTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @Test fun testLaunchResultAndPickerCancellationPreserveLocalKeepsake() {
        withGallery { activity, manager, item ->
            var launched = false
            var handled = false
            instrumentation.runOnMainSync {
                launched = manager.export(item, false)
                handled = manager.handleActivityResult(activity.requestCode, Activity.RESULT_CANCELED, null)
            }
            assertTrue(launched)
            assertTrue(handled)
            assertEquals(Intent.ACTION_CREATE_DOCUMENT, activity.lastAction)
            instrumentation.runOnMainSync { launched = manager.export(item, true) }
            assertTrue(launched)
            assertEquals(Intent.ACTION_CHOOSER, activity.lastAction)
        }
    }

    @Test fun testMissingHandlerReturnsFalseAndDoesNotLeaveExportBusy() {
        withGallery { activity, manager, item ->
            var firstLaunch = true
            var retryLaunch = false
            instrumentation.runOnMainSync {
                activity.failLaunch = true
                firstLaunch = manager.export(item, false)
                activity.failLaunch = false
                retryLaunch = manager.export(item, false)
                manager.handleActivityResult(activity.requestCode, Activity.RESULT_CANCELED, null)
            }
            assertFalse(firstLaunch)
            assertTrue(retryLaunch)
        }
    }

    @Test fun testUnexpectedLaunchFailurePropagatesAndReleasesExportBusy() {
        withGallery { activity, manager, item ->
            val expected = IllegalStateException("Simulated programming error")
            var observed: IllegalStateException? = null
            var retryLaunch = false
            instrumentation.runOnMainSync {
                activity.programmerFailure = expected
                try {
                    manager.export(item, false)
                } catch (failure: IllegalStateException) {
                    observed = failure
                }
                activity.programmerFailure = null
                retryLaunch = manager.export(item, false)
                manager.handleActivityResult(activity.requestCode, Activity.RESULT_CANCELED, null)
            }
            assertSame(expected, observed)
            assertTrue(retryLaunch)
        }
    }

    private fun withGallery(test: (ExportActivity, GalleryManager, GalleryItem) -> Unit) {
        val directory = File(instrumentation.targetContext.noBackupFilesDir, "export-test-${UUID.randomUUID()}")
        check(directory.mkdirs())
        val context = object : ContextWrapper(instrumentation.targetContext) {
            override fun getNoBackupFilesDir(): File = directory
        }
        val bitmap = Bitmap.createBitmap(12, 12, Bitmap.Config.ARGB_8888)
        val item = try {
            GalleryStore(context).use {
                it.save(bitmap, GalleryItem("session", "Sun", "freehand", "Freehand", 100, 100, false, false))
            }
        } finally { bitmap.recycle() }
        lateinit var activity: ExportActivity
        lateinit var manager: GalleryManager
        instrumentation.runOnMainSync {
            activity = ExportActivity(context)
            manager = GalleryManager(activity)
        }
        try {
            test(activity, manager, item)
        } finally {
            instrumentation.runOnMainSync { manager.dispose() }
            GalleryStore.IO.submit {}.get()
            GalleryStore(context).use { assertEquals(listOf(item), it.list()) }
            directory.deleteRecursively()
        }
    }

    private class ExportActivity(private val galleryContext: Context) : Activity() {
        var failLaunch = false
        var programmerFailure: IllegalStateException? = null
        var lastAction: String? = null
        var requestCode = -1

        init { attachBaseContext(galleryContext) }

        override fun getApplicationContext(): Context = galleryContext

        override fun startActivity(intent: Intent) {
            programmerFailure?.let { throw it }
            if (failLaunch) throw ActivityNotFoundException("Simulated missing export handler")
            lastAction = intent.action
        }

        @Deprecated("Platform callback exercised by the gallery")
        override fun startActivityForResult(intent: Intent, requestCode: Int) {
            programmerFailure?.let { throw it }
            if (failLaunch) throw ActivityNotFoundException("Simulated missing document handler")
            lastAction = intent.action
            this.requestCode = requestCode
        }
    }
}
