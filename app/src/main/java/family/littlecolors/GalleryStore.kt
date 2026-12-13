package family.littlecolors

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.system.Os
import android.system.OsConstants
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.Executors

internal data class GalleryItem(
    val id: String,
    val title: String,
    val modeTag: String,
    val modeLabel: String,
    val createdAt: Long,
    val updatedAt: Long,
    val darkMode: Boolean,
    val autoSaved: Boolean,
    internal val imageName: String = "",
) {
    val timestampLabel: String
        get() = SimpleDateFormat("MMM d, yyyy · h:mm a", Locale.US).format(Date(updatedAt))

    val filename: String
        get() {
            val slug = title.trim().lowercase(Locale.US).replace(Regex("[^a-z0-9]+"), "-")
                .trim('-').take(80).ifEmpty { "drawing" }
            val date = SimpleDateFormat("yyyyMMdd-HHmm", Locale.US).format(Date(createdAt))
            return "little-colors-$slug-$date.png"
        }
}

internal enum class GalleryFilter(val label: String) {
    ALL("All"), COLORING("Coloring"), FREEHAND("Freehand"), LEARNING("Learning");

    fun accepts(item: GalleryItem): Boolean = when (this) {
        ALL -> true
        COLORING -> item.modeTag == "assisted" || item.modeTag == "follow"
        FREEHAND -> item.modeTag == "freehand"
        LEARNING -> item.modeTag == "abc" || item.modeTag == "numbers"
    }
}

/**
 * Synchronous repository: the manager confines every call, including close(), to one I/O executor.
 * A committed row points at an immutable generation. Until the SQL transaction commits, the old
 * generation remains untouched; interrupted writes are reclaimed when the store next opens.
 */
internal class GalleryStore(context: Context) : AutoCloseable {
    private val root = File(context.noBackupFilesDir, "keepsakes")
    private val helper = object : SQLiteOpenHelper(
        context, File(context.noBackupFilesDir, "keepsakes.sqlite").absolutePath, null, 1
    ) {
        override fun onConfigure(db: SQLiteDatabase) {
            db.execSQL("PRAGMA synchronous=FULL")
        }

        override fun onCreate(db: SQLiteDatabase) {
            db.execSQL(
                """CREATE TABLE keepsakes (
                    id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, mode_tag TEXT NOT NULL,
                    mode_label TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
                    dark_mode INTEGER NOT NULL, auto_saved INTEGER NOT NULL, image_name TEXT NOT NULL
                )"""
            )
            db.execSQL("CREATE INDEX keepsakes_newest ON keepsakes(updated_at DESC, created_at DESC)")
        }

        override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
            throw IllegalStateException("Unsupported keepsake database upgrade: $oldVersion → $newVersion")
        }
    }
    private var recovered = false

    private fun database(): SQLiteDatabase {
        if (!root.isDirectory && !root.mkdirs()) throw IOException("Cannot create keepsake storage")
        val db = helper.writableDatabase
        if (!recovered) {
            val referenced = mutableSetOf<String>()
            db.rawQuery("SELECT image_name FROM keepsakes", null).use { cursor ->
                while (cursor.moveToNext()) referenced.add(cursor.getString(0))
            }
            root.listFiles()?.forEach { file ->
                if ((IMAGE_NAME.matches(file.name) || PENDING_NAME.matches(file.name)) &&
                    file.name !in referenced && !file.delete()
                ) Log.w(TAG, "Cannot remove orphan ${file.name}")
            }
            recovered = true
        }
        return db
    }

    fun list(): List<GalleryItem> = database().query(
        "keepsakes", null, null, null, null, null, "updated_at DESC, created_at DESC, id ASC"
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(read(cursor)) } }

    private fun find(id: String): GalleryItem? = database().query(
        "keepsakes", null, "id=?", arrayOf(id), null, null, null
    ).use { if (it.moveToFirst()) read(it) else null }

    fun save(bitmap: Bitmap, metadata: GalleryItem): GalleryItem {
        require(metadata.modeTag in setOf("assisted", "follow", "freehand", "abc", "numbers"))
        val db = database()
        val previous = find(metadata.id)
        val generation = UUID.randomUUID().toString()
        val staging = File(root, "$generation.pending")
        val image = File(root, "$generation.png")
        val item = metadata.copy(createdAt = previous?.createdAt ?: metadata.createdAt, imageName = image.name)
        var committed = false
        try {
            FileOutputStream(staging).use { stream ->
                if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)) {
                    throw IOException("PNG encoding failed")
                }
                stream.flush()
                stream.fd.sync()
            }
            if (!staging.renameTo(image)) throw IOException("Cannot commit keepsake image")
            syncDirectory(root)
            db.beginTransaction()
            try {
                val values = ContentValues().apply {
                    put("id", item.id)
                    put("title", item.title)
                    put("mode_tag", item.modeTag)
                    put("mode_label", item.modeLabel)
                    put("created_at", item.createdAt)
                    put("updated_at", item.updatedAt)
                    put("dark_mode", if (item.darkMode) 1 else 0)
                    put("auto_saved", if (item.autoSaved) 1 else 0)
                    put("image_name", item.imageName)
                }
                db.insertWithOnConflict("keepsakes", null, values, SQLiteDatabase.CONFLICT_REPLACE)
                    .also { if (it == -1L) throw IOException("Cannot save keepsake metadata") }
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
            committed = true
        } finally {
            if (staging.exists() && !staging.delete()) Log.w(TAG, "Cannot remove staging image")
            if (!committed && image.exists() && !image.delete()) Log.w(TAG, "Cannot remove failed image")
        }
        previous?.let { removeGeneration(it.imageName) }
        return item
    }

    fun delete(id: String) {
        val previous = find(id) ?: return
        database().delete("keepsakes", "id=?", arrayOf(id))
        // SQL deletion is durable first. A crash can leave an orphan, never a dangling live row.
        removeGeneration(previous.imageName)
    }

    fun decode(item: GalleryItem, maxDimension: Int): Bitmap {
        val file = imageFile(item)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IOException("Keepsake image is unreadable")
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxDimension) sample *= 2
        return BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: throw IOException("Keepsake image is unreadable")
    }

    fun copyTo(item: GalleryItem, destination: File) {
        // Resolve by ID, so a caller cannot substitute an arbitrary private file path.
        val current = find(item.id) ?: throw IOException("This keepsake was deleted")
        imageFile(current).inputStream().use { input ->
            FileOutputStream(destination).use { output ->
                input.copyTo(output)
                output.flush()
                output.fd.sync()
            }
        }
    }

    private fun imageFile(item: GalleryItem): File {
        if (!IMAGE_NAME.matches(item.imageName)) throw IOException("Invalid keepsake image")
        return File(root, item.imageName).also {
            if (!it.isFile) throw IOException("Keepsake image is missing")
        }
    }

    private fun removeGeneration(name: String) {
        if (IMAGE_NAME.matches(name)) {
            val file = File(root, name)
            if (file.exists() && !file.delete()) Log.w(TAG, "Cannot remove unused image $name")
        }
    }

    override fun close() = helper.close()

    private fun read(cursor: Cursor): GalleryItem {
        fun text(name: String) = cursor.getString(cursor.getColumnIndexOrThrow(name))
        fun number(name: String) = cursor.getLong(cursor.getColumnIndexOrThrow(name))
        return GalleryItem(
            text("id"), text("title"), text("mode_tag"), text("mode_label"), number("created_at"),
            number("updated_at"), number("dark_mode") != 0L, number("auto_saved") != 0L, text("image_name")
        )
    }

    companion object {
        // Also orders provider reads after queued export preparation, including across Activities.
        internal val IO = Executors.newSingleThreadExecutor { task ->
            Thread(task, "KeepsakeGallery-IO").apply { isDaemon = true }
        }
        private const val TAG = "KeepsakeGallery"
        private val IMAGE_NAME = Regex("[0-9a-f-]{36}\\.png")
        private val PENDING_NAME = Regex("[0-9a-f-]{36}\\.pending")

        private fun syncDirectory(directory: File) {
            val descriptor = Os.open(directory.path, OsConstants.O_RDONLY, 0)
            try { Os.fsync(descriptor) } finally { Os.close(descriptor) }
        }
    }
}
