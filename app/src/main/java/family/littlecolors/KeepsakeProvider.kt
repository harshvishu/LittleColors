package family.littlecolors

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.ExecutionException

/** Only immutable export copies are visible here; the Gallery database and originals are not. */
class KeepsakeProvider : ContentProvider() {
    override fun onCreate() = true

    override fun getType(uri: Uri): String {
        resolve(uri)
        return "image/png"
    }

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?
    ): Cursor {
        val file = resolve(uri)
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return MatrixCursor(columns).apply {
            addRow(columns.map {
                when (it) {
                    OpenableColumns.DISPLAY_NAME -> uri.lastPathSegment
                    OpenableColumns.SIZE -> file.length()
                    else -> null
                }
            })
        }
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("Keepsake exports are read-only")
        return ParcelFileDescriptor.open(resolve(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    private fun resolve(uri: Uri): File = try {
        // export() can launch the chooser immediately. A receiver must wait for the already
        // queued immutable copy, never observe a partial PNG or block the app's UI for disk I/O.
        GalleryStore.IO.submit<File> { resolveOnIo(uri) }.get()
    } catch (failure: ExecutionException) {
        throw (failure.cause as? FileNotFoundException
            ?: FileNotFoundException("Cannot read keepsake export").apply { initCause(failure.cause) })
    } catch (failure: InterruptedException) {
        Thread.currentThread().interrupt()
        throw FileNotFoundException("Keepsake read interrupted").apply { initCause(failure) }
    }

    private fun resolveOnIo(uri: Uri): File {
        val ctx = context ?: throw FileNotFoundException("Provider unavailable")
        val parts = uri.pathSegments
        if (uri.scheme != "content" || uri.authority != "${ctx.packageName}.keepsakes" ||
            parts.size != 3 || parts[0] != "keepsakes" ||
            !Regex("[0-9a-f-]{36}\\.png").matches(parts[1]) ||
            !Regex("[a-zA-Z0-9.-]+\\.png").matches(parts[2])
        ) throw FileNotFoundException("Invalid keepsake URI")
        val root = File(ctx.noBackupFilesDir, "keepsake-exports").canonicalFile
        val file = File(root, parts[1]).canonicalFile
        if (file.parentFile != root || !file.isFile) throw FileNotFoundException("Keepsake export missing")
        return file
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw SecurityException("Read-only")
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int =
        throw SecurityException("Read-only")
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int =
        throw SecurityException("Read-only")
}
