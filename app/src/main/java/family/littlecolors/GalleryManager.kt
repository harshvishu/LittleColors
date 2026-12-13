package family.littlecolors

import android.app.Activity
import android.app.ActivityManager
import android.content.ClipData
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteException
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.system.ErrnoException
import android.util.Log
import android.util.LruCache
import android.widget.ImageView
import android.widget.Toast
import java.io.File
import java.io.IOException
import java.lang.ref.WeakReference
import java.util.UUID

/**
 * UI-thread facade. save() takes ownership of an independent immutable snapshot immediately and
 * recycles it after rendering, even on failure/disposal. Never pass a board-owned bitmap.
 * dispose() detaches UI callbacks but lets accepted saves finish durably in queue order.
 * Parent code owns auto-save debounce/session cancellation and the external-action/unpin gate.
 */
internal class GalleryManager(private val activity: Activity) {
    private val app = activity.applicationContext
    private val store = GalleryStore(app)
    private val io = GalleryStore.IO
    private val main = Handler(Looper.getMainLooper())
    private var disposed = false
    private var dialog: GalleryDialog? = null
    private var pendingDocument: File? = null
    private var exportBusy = false
    private var itemCount = 0
    val count: Int get() = itemCount
    var onChanged: (() -> Unit)? = null
    private val thumbnails = object : LruCache<String, Bitmap>(8 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.allocationByteCount
    }

    init { refresh() }

    fun save(
        source: Bitmap,
        title: String,
        modeTag: String,
        modeLabel: String,
        darkMode: Boolean,
        autoSaved: Boolean,
        id: String? = null,
        onSaved: (GalleryItem) -> Unit = {},
    ) {
        if (disposed) {
            source.recycle()
            Log.w(TAG, "Ignoring save after Gallery disposal")
            return
        }
        val now = System.currentTimeMillis()
        val item = GalleryItem(id ?: UUID.randomUUID().toString(), title, modeTag, modeLabel, now, now, darkMode, autoSaved)
        io.execute {
            try {
                val rendered = try { KeepsakeRenderer.render(source, item) } finally { source.recycle() }
                val saved = try { store.save(rendered, item) } finally { rendered.recycle() }
                val items = try {
                    store.list()
                } catch (failure: IOException) {
                    report("Keepsake saved, but the Gallery could not refresh. Try reopening it.", failure)
                    null
                } catch (failure: SQLiteException) {
                    report("Keepsake saved, but the Gallery could not refresh. Try reopening it.", failure)
                    null
                } catch (failure: SecurityException) {
                    report("Keepsake saved, but the Gallery could not refresh. Try reopening it.", failure)
                    null
                }
                main.post {
                    if (!disposed) {
                        if (items != null) publish(items)
                        onSaved(saved)
                    }
                }
            } catch (failure: IOException) {
                report("Could not save keepsake. Check available device storage and try again.", failure)
            } catch (failure: SQLiteException) {
                report("Could not save keepsake. Check available device storage and try again.", failure)
            } catch (failure: ErrnoException) {
                report("Could not save keepsake. Check available device storage and try again.", failure)
            } catch (failure: SecurityException) {
                report("Could not save keepsake. Check available device storage and try again.", failure)
            } catch (failure: OutOfMemoryError) {
                report("Not enough memory to save this keepsake. Please try again.", failure)
            }
        }
    }

    fun show(
        darkMode: Boolean,
        autoSave: Boolean,
        onToggleAutoSave: () -> Unit,
        onExport: (GalleryItem, Boolean) -> Unit,
    ) {
        if (disposed || activity.isFinishing || activity.isDestroyed) return
        dialog?.dismiss()
        dialog = GalleryDialog(
            activity, darkMode, autoSave, onToggleAutoSave, onExport,
            onDelete = { item -> delete(item) },
            loadImage = ::loadImage,
            onClosed = { dialog = null },
        ).also { it.show() }
        refresh()
    }

    fun resize() { dialog?.resize() }

    /**
     * Call only after the parent's confirmed-unpin gate. The return value acknowledges only an
     * actual system Activity launch, not a completed share/export. PNG preparation stays off-main;
     * the provider and document-result writer queue behind it before accessing the export copy.
     */
    fun export(item: GalleryItem, share: Boolean): Boolean {
        if (disposed) {
            report("The Gallery is closed. Reopen it before exporting.", null)
            return false
        }
        val locks = activity.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        if (locks.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE) {
            report("Ask a parent to leave screen pinning before exporting.", null)
            return false
        }
        if (exportBusy) {
            report("Finish or cancel the current export first.", null)
            return false
        }
        if (activity.isFinishing || activity.isDestroyed) {
            report("Cannot export while this screen is closing. Please reopen the Gallery.", null)
            return false
        }
        val directory = File(app.noBackupFilesDir, "keepsake-exports")
        val generation = UUID.randomUUID().toString()
        val snapshot = File(directory, "$generation.png")
        val staging = File(directory, "$generation.pending")
        exportBusy = true
        io.execute {
            try {
                if (!directory.isDirectory && !directory.mkdirs()) throw IOException("Cannot create export storage")
                // These are expendable export copies, never the saved Gallery originals.
                directory.listFiles()?.filter {
                    Regex("[0-9a-f-]{36}\\.(png|pending)").matches(it.name) &&
                        System.currentTimeMillis() - it.lastModified() > 7L * 24 * 60 * 60 * 1000
                }?.forEach { if (!it.delete()) Log.w(TAG, "Cannot remove expired export copy") }
                store.copyTo(item, staging)
                if (!staging.renameTo(snapshot)) throw IOException("Cannot finish export copy")
            } catch (failure: IOException) {
                exportPreparationFailed(snapshot, failure)
            } catch (failure: SQLiteException) {
                exportPreparationFailed(snapshot, failure)
            } catch (failure: SecurityException) {
                exportPreparationFailed(snapshot, failure)
            } finally {
                if (staging.exists() && !staging.delete()) Log.w(TAG, "Cannot remove export staging image")
            }
        }
        return launchExport(item, snapshot, share)
    }

    private fun exportPreparationFailed(snapshot: File, failure: Exception) {
        snapshot.delete()
        main.post {
            if (pendingDocument == snapshot) {
                pendingDocument = null
                exportBusy = false
            }
        }
        report("Could not prepare this PNG for export.", failure)
    }

    private fun launchExport(item: GalleryItem, snapshot: File, share: Boolean): Boolean {
        var launched = false
        return try {
            if (share) {
                val uri = Uri.Builder().scheme("content").authority("${app.packageName}.keepsakes")
                    .appendPath("keepsakes").appendPath(snapshot.name).appendPath(item.filename).build()
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    putExtra(Intent.EXTRA_TITLE, "${item.title} — Little Colors")
                    clipData = ClipData.newRawUri("Keepsake PNG", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.startActivity(Intent.createChooser(send, "Share keepsake").apply {
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    clipData = send.clipData
                })
                // The recipient may open the URI after this Activity resumes or is destroyed.
                exportBusy = false
            } else {
                pendingDocument = snapshot
                @Suppress("DEPRECATION")
                activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/png"
                    putExtra(Intent.EXTRA_TITLE, item.filename)
                }, DOCUMENT_REQUEST)
            }
            launched = true
            true
        } catch (failure: ActivityNotFoundException) {
            report("Could not open an app to export this PNG.", failure)
            false
        } catch (failure: SecurityException) {
            report("Could not open an app to export this PNG.", failure)
            false
        } finally {
            if (!launched) {
                pendingDocument = null
                exportBusy = false
                io.execute { snapshot.delete() }
            }
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != DOCUMENT_REQUEST) return false
        val snapshot = pendingDocument
        pendingDocument = null
        if (snapshot == null || disposed) return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK) {
            exportBusy = false
            io.execute { snapshot.delete() }
            return true
        }
        if (uri == null) {
            exportBusy = false
            io.execute { snapshot.delete() }
            report("The document picker did not return a destination.", null)
            return true
        }
        io.execute {
            try {
                app.contentResolver.openOutputStream(uri, "wt")?.use { output ->
                    snapshot.inputStream().use { input -> input.copyTo(output) }
                    output.flush()
                } ?: throw IOException("The document destination could not be opened")
                main.post {
                    if (!disposed) Toast.makeText(activity, "PNG exported", Toast.LENGTH_SHORT).show()
                }
            } catch (failure: IOException) {
                report("Could not export PNG. The destination may contain an incomplete file; please retry.", failure)
            } catch (failure: SecurityException) {
                report("Could not export PNG. The destination may contain an incomplete file; please retry.", failure)
            } finally {
                snapshot.delete()
                main.post { exportBusy = false }
            }
        }
        return true
    }

    private fun delete(item: GalleryItem) {
        if (disposed) return
        io.execute {
            try {
                store.delete(item.id)
                val items = store.list()
                main.post {
                    if (!disposed) {
                        publish(items)
                        Toast.makeText(activity, "Keepsake deleted", Toast.LENGTH_SHORT).show()
                    }
                }
            } catch (failure: IOException) {
                report("Could not delete this keepsake. Please try again.", failure)
            } catch (failure: SQLiteException) {
                report("Could not delete this keepsake. Please try again.", failure)
            } catch (failure: SecurityException) {
                report("Could not delete this keepsake. Please try again.", failure)
            }
        }
    }

    private fun refresh() {
        io.execute {
            try {
                val items = store.list()
                main.post { if (!disposed) publish(items) }
            } catch (failure: IOException) {
                report("Could not open the Gallery. Check available device storage and try again.", failure)
            } catch (failure: SQLiteException) {
                report("Could not open the Gallery. Check available device storage and try again.", failure)
            } catch (failure: SecurityException) {
                report("Could not open the Gallery. Check available device storage and try again.", failure)
            }
        }
    }

    private fun publish(items: List<GalleryItem>) {
        itemCount = items.size
        dialog?.update(items)
        onChanged?.invoke()
    }

    private fun loadImage(item: GalleryItem, target: ImageView, dimension: Int) {
        val key = "${item.imageName}:$dimension"
        target.tag = key
        val view = WeakReference(target)
        val cached = thumbnails.get(key)
        if (cached != null) {
            target.setImageBitmap(cached)
            return
        }
        io.execute {
            try {
                val bitmap = store.decode(item, dimension)
                main.post {
                    if (disposed) {
                        bitmap.recycle()
                    } else {
                        thumbnails.put(key, bitmap)
                        view.get()?.takeIf { it.tag == key }?.setImageBitmap(bitmap)
                    }
                }
            } catch (failure: IOException) {
                report("Could not load a keepsake image.", failure)
            } catch (failure: SecurityException) {
                report("Could not load a keepsake image.", failure)
            } catch (failure: OutOfMemoryError) {
                report("Not enough memory to display this keepsake.", failure)
            }
        }
    }

    private fun report(message: String, failure: Throwable?) {
        Log.e(TAG, message, failure)
        main.post {
            if (!disposed && !activity.isFinishing && !activity.isDestroyed) {
                dialog?.showFailure(message)
                Toast.makeText(activity, message, Toast.LENGTH_LONG).show()
            }
        }
    }

    fun dispose() {
        if (disposed) return
        disposed = true
        dialog?.dismiss()
        dialog = null
        onChanged = null
        thumbnails.evictAll()
        val pending = pendingDocument
        pendingDocument = null
        // Do not interrupt accepted writes or recycle their snapshots before rendering finishes.
        io.execute {
            pending?.delete()
            store.close()
        }
    }

    companion object {
        private const val TAG = "KeepsakeGallery"
        private const val DOCUMENT_REQUEST = 0x4c43
    }
}
