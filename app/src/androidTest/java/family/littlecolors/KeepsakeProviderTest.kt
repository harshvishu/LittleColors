package family.littlecolors

import android.content.ContextWrapper
import android.content.pm.ProviderInfo
import android.net.Uri
import android.provider.OpenableColumns
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class KeepsakeProviderTest {
    @Test fun testProviderExposesOnlyReadOnlyExportCopies() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val directory = File(instrumentation.targetContext.noBackupFilesDir, "provider-test-${UUID.randomUUID()}")
        val exports = File(directory, "keepsake-exports")
        check(exports.mkdirs())
        val context = object : ContextWrapper(instrumentation.targetContext) {
            override fun getNoBackupFilesDir(): File = directory
        }
        val authority = "${context.packageName}.keepsakes"
        val provider = KeepsakeProvider()
        provider.attachInfo(context, ProviderInfo().apply {
            this.authority = authority
            exported = false
            grantUriPermissions = true
        })
        val file = File(exports, "${UUID.randomUUID()}.png")
        file.writeBytes(byteArrayOf(1, 2, 3))
        val uri = Uri.parse("content://$authority/keepsakes/${file.name}/little-colors-sun.png")
        try {
            assertEquals("image/png", provider.getType(uri))
            provider.query(uri, null, null, null, null).use {
                assertTrue(it.moveToFirst())
                assertEquals("little-colors-sun.png", it.getString(it.getColumnIndexOrThrow(OpenableColumns.DISPLAY_NAME)))
                assertEquals(3L, it.getLong(it.getColumnIndexOrThrow(OpenableColumns.SIZE)))
            }
            provider.openFile(uri, "r").close()
            var writeRejected = false
            try { provider.openFile(uri, "rw").close() } catch (_: SecurityException) { writeRejected = true }
            assertTrue(writeRejected)
            for (bad in listOf(
                "content://$authority/keepsakes/..%2Fkeepsakes.sqlite/title.png",
                "content://$authority/keepsakes/${file.name}/..%2Fprivate.png",
                "content://wrong.authority/keepsakes/${file.name}/title.png",
                "content://$authority/keepsakes.sqlite",
            )) {
                var rejected = false
                try { provider.openFile(Uri.parse(bad), "r").close() } catch (_: FileNotFoundException) { rejected = true }
                assertTrue("Unexpectedly accepted $bad", rejected)
            }
        } finally {
            provider.shutdown()
            directory.deleteRecursively()
        }
    }
}
