package family.littlecolors

import android.content.Context
import android.content.ContextWrapper
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.Color
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class GalleryStoreTest {
    private lateinit var directory: File
    private lateinit var context: Context
    private lateinit var store: GalleryStore

    @Before fun setUp() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        directory = File(instrumentation.targetContext.noBackupFilesDir, "gallery-test-${UUID.randomUUID()}")
        check(directory.mkdirs())
        context = object : ContextWrapper(instrumentation.targetContext) {
            override fun getNoBackupFilesDir(): File = directory
        }
        store = GalleryStore(context)
    }

    @After fun tearDown() {
        store.close()
        directory.deleteRecursively()
    }

    @Test fun testSessionUpsertSurvivesReopenAndMovesNewestFirst() {
        val bitmap = Bitmap.createBitmap(12, 12, Bitmap.Config.ARGB_8888)
        try {
            val first = store.save(bitmap, metadata("session", 100))
            store.save(bitmap, metadata("other", 200))
            val replacement = store.save(bitmap, metadata("session", 300))
            assertEquals(100L, replacement.createdAt)
            assertFalse(first.imageName == replacement.imageName)
            assertFalse(File(directory, "keepsakes/${first.imageName}").exists())
            store.close()
            store = GalleryStore(context)
            assertEquals(listOf("session", "other"), store.list().map { it.id })
            assertEquals(2, store.list().size)
            store.delete("session")
            assertEquals(listOf("other"), store.list().map { it.id })
            assertFalse(File(directory, "keepsakes/${replacement.imageName}").exists())
        } finally { bitmap.recycle() }
    }

    @Test fun testDatabaseFailurePreservesPriorImageAndDoesNotInventSuccess() {
        val bitmap = Bitmap.createBitmap(12, 12, Bitmap.Config.ARGB_8888)
        try {
            bitmap.eraseColor(Color.RED)
            val original = store.save(bitmap, metadata("session", 100))
            val originalFile = File(directory, "keepsakes/${original.imageName}")
            val bytes = originalFile.readBytes()
            SQLiteDatabase.openDatabase(
                File(directory, "keepsakes.sqlite").path, null, SQLiteDatabase.OPEN_READWRITE
            ).use { db ->
                db.execSQL("""CREATE TRIGGER reject_save BEFORE INSERT ON keepsakes
                    BEGIN SELECT RAISE(ABORT, 'simulated storage failure'); END""")
            }
            bitmap.eraseColor(Color.BLUE)
            var failed = false
            try { store.save(bitmap, metadata("session", 200)) } catch (_: Exception) { failed = true }
            assertTrue("A failed durable write must throw", failed)
            assertEquals(listOf(original), store.list())
            assertTrue(bytes.contentEquals(originalFile.readBytes()))
            assertEquals(1, File(directory, "keepsakes").listFiles()!!.size)
        } finally { bitmap.recycle() }
    }

    @Test fun testFileFailureLeavesMetadataUntouched() {
        val bitmap = Bitmap.createBitmap(12, 12, Bitmap.Config.ARGB_8888)
        try {
            val original = store.save(bitmap, metadata("session", 100))
            val root = File(directory, "keepsakes")
            val moved = File(directory, "preserved")
            check(root.renameTo(moved))
            check(root.createNewFile())
            try {
                var failed = false
                try { store.save(bitmap, metadata("session", 200)) } catch (_: Exception) { failed = true }
                assertTrue(failed)
            } finally {
                check(root.delete())
                check(moved.renameTo(root))
            }
            assertEquals(listOf(original), store.list())
        } finally { bitmap.recycle() }
    }

    @Test fun testRendererCreatesThemed1080By960CardWithoutRecyclingInput() {
        val bitmap = Bitmap.createBitmap(32, 30, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.RED)
        try {
            for (dark in listOf(false, true)) {
                val result = KeepsakeRenderer.render(bitmap, metadata("render", 100).copy(darkMode = dark))
                try {
                    assertEquals(1080, result.width)
                    assertEquals(960, result.height)
                    assertEquals(Color.RED, result.getPixel(540, 424))
                    assertFalse(bitmap.isRecycled)
                } finally { result.recycle() }
            }
        } finally { bitmap.recycle() }
    }

    private fun metadata(id: String, now: Long) =
        GalleryItem(id, "Sun", "freehand", "Freehand", now, now, false, true)
}
