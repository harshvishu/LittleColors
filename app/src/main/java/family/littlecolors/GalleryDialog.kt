package family.littlecolors

import android.app.Activity
import android.app.AlertDialog
import android.app.Dialog
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.widget.BaseAdapter
import android.widget.Button
import android.widget.CheckBox
import android.widget.GridView
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** GridView only binds visible thumbnails; a detail view requests one larger sampled image. */
internal class GalleryDialog(
    private val activity: Activity,
    darkMode: Boolean,
    autoSave: Boolean,
    private val onToggleAutoSave: () -> Unit,
    private val onExport: (GalleryItem, Boolean) -> Unit,
    private val onDelete: (GalleryItem) -> Unit,
    private val loadImage: (GalleryItem, ImageView, Int) -> Unit,
    private val onClosed: () -> Unit,
) : Dialog(activity) {
    private val theme = StudioTheme(darkMode)
    private var items: List<GalleryItem> = emptyList()
    private var filter = GalleryFilter.ALL
    private var selectedId: String? = null
    private var confirmation: AlertDialog? = null
    private var loaded = false
    private val root = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(16), dp(12), dp(16), dp(12))
        background = rounded(theme.paper)
    }
    private val summary = label("Loading keepsakes…", 13f, theme.muted)
    private val body = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL }
    private val filterButtons = mutableMapOf<GalleryFilter, Button>()

    init {
        requestWindowFeature(Window.FEATURE_NO_TITLE)
        setContentView(root)
        root.addView(label("Keepsake Gallery", 23f).apply { setTypeface(typeface, Typeface.BOLD) })
        root.addView(summary)
        root.addView(LinearLayout(activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            addView(CheckBox(activity).apply {
                text = "Auto-save"
                setTextColor(theme.ink)
                isChecked = autoSave
                contentDescription = "Automatically save completed drawings and lessons"
                setOnCheckedChangeListener { _, _ -> onToggleAutoSave() }
            }, LinearLayout.LayoutParams(0, dp(52), 1f))
            addView(button("Done") { dismiss() })
        })
        root.addView(LinearLayout(activity).apply {
            GalleryFilter.entries.forEach { tab ->
                val control = button(tab.label) { filter = tab; selectedId = null; render() }
                control.setPadding(dp(4), 0, dp(4), 0)
                filterButtons[tab] = control
                addView(control, LinearLayout.LayoutParams(0, dp(48), 1f))
            }
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        root.addView(body, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        setOnDismissListener {
            confirmation?.dismiss()
            body.removeAllViews()
            onClosed()
        }
        render()
    }

    override fun show() {
        super.show()
        resize()
    }

    fun resize() {
        val metrics = activity.resources.displayMetrics
        window?.apply {
            setBackgroundDrawableResource(android.R.color.transparent)
            setLayout(minOf(metrics.widthPixels - dp(24), dp(960)), (metrics.heightPixels * .91f).toInt())
            setDimAmount(.55f)
        }
        render()
    }

    fun update(newItems: List<GalleryItem>) {
        loaded = true
        items = newItems
        summary.text = if (items.isEmpty()) "Saved drawings stay privately on this device"
        else "${items.size} memorable ${if (items.size == 1) "moment" else "moments"} saved on this device"
        render()
    }

    fun showFailure(message: String) {
        summary.text = message
    }

    private fun render() {
        filterButtons.forEach { (tab, button) ->
            button.isSelected = tab == filter
            button.setTextColor(if (tab == filter) Color.WHITE else theme.ink)
            button.background = rounded(if (tab == filter) theme.accent else theme.soft)
        }
        body.removeAllViews()
        val selected = items.find { it.id == selectedId }
        if (selected != null) {
            body.addView(ScrollView(activity).apply {
                addView(LinearLayout(activity).apply {
                    orientation = LinearLayout.VERTICAL
                    addView(button("‹ All drawings") { selectedId = null; render() })
                    addView(ImageView(activity).apply {
                        scaleType = ImageView.ScaleType.FIT_CENTER
                        contentDescription = "${selected.title} keepsake, ${selected.timestampLabel}"
                        loadImage(selected, this, 1080)
                    }, LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        minOf(dp(470), (activity.resources.displayMetrics.heightPixels * .45f).toInt())
                    ))
                    addView(label(selected.title, 19f))
                    addView(label("${selected.modeLabel} · ${selected.timestampLabel}", 12f, theme.muted))
                    addView(actions(selected))
                })
            }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            return
        }
        selectedId = null
        val filtered = items.filter(filter::accepts)
        if (filtered.isEmpty()) {
            body.addView(label(
                if (!loaded) "Loading keepsakes…" else
                    "No keepsakes here yet\n\nTap the camera during play, finish a page or lesson, or draw in Freehand to save a moment.",
                17f
            ).apply {
                gravity = Gravity.CENTER
                setPadding(dp(16), dp(24), dp(16), dp(24))
            }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            return
        }
        body.addView(GridView(activity).apply {
            numColumns = GridView.AUTO_FIT
            columnWidth = dp(245)
            stretchMode = GridView.STRETCH_COLUMN_WIDTH
            horizontalSpacing = dp(10)
            verticalSpacing = dp(10)
            clipToPadding = false
            setPadding(0, dp(12), 0, dp(12))
            adapter = object : BaseAdapter() {
                override fun getCount() = filtered.size
                override fun getItem(position: Int) = filtered[position]
                override fun getItemId(position: Int) = position.toLong()
                override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
                    val item = getItem(position)
                    val card = convertView as? LinearLayout ?: LinearLayout(activity).apply {
                        orientation = LinearLayout.VERTICAL
                        setPadding(dp(10), dp(10), dp(10), dp(10))
                        background = rounded(theme.well)
                        addView(ImageView(activity).apply {
                            scaleType = ImageView.ScaleType.FIT_CENTER
                            setBackgroundColor(theme.canvas)
                        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(175)))
                        addView(label("", 17f).apply {
                            maxLines = 1
                            ellipsize = android.text.TextUtils.TruncateAt.END
                        })
                        addView(label("", 12f, theme.accent))
                        addView(label("", 11f, theme.muted))
                    }
                    (card.getChildAt(0) as ImageView).apply {
                        setImageDrawable(null)
                        contentDescription = "Preview ${item.title}, ${item.timestampLabel}"
                        setOnClickListener { selectedId = item.id; render() }
                        loadImage(item, this, 320)
                    }
                    (card.getChildAt(1) as TextView).text = item.title
                    (card.getChildAt(2) as TextView).text = item.modeLabel
                    (card.getChildAt(3) as TextView).text = item.timestampLabel
                    if (card.childCount > 4) card.removeViewAt(4)
                    card.addView(actions(item))
                    return card
                }
            }
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
    }

    private fun actions(item: GalleryItem): View = HorizontalScrollView(activity).apply {
        isHorizontalScrollBarEnabled = false
        addView(LinearLayout(activity).apply {
            addView(button("Share") { onExport(item, true) })
            addView(button("Save PNG") { onExport(item, false) })
            addView(button("Delete") {
                confirmation?.dismiss()
                confirmation = AlertDialog.Builder(activity, if (theme.dark)
                    android.R.style.Theme_Material_Dialog_Alert else android.R.style.Theme_Material_Light_Dialog_Alert)
                    .setTitle("Delete ${item.title}?")
                    .setMessage("This permanently removes this keepsake from this device.")
                    .setNegativeButton("Cancel", null)
                    .setPositiveButton("Delete") { _, _ -> onDelete(item) }
                    .show()
            })
        })
    }

    private fun label(value: String, size: Float, color: Int = theme.ink) = TextView(activity).apply {
        text = value
        textSize = size
        setTextColor(color)
        setPadding(dp(4), dp(5), dp(4), dp(5))
    }

    private fun button(value: String, action: () -> Unit) = Button(activity).apply {
        text = value
        textSize = 12f
        isAllCaps = false
        minHeight = dp(48)
        minimumHeight = dp(48)
        setTextColor(theme.ink)
        background = rounded(theme.soft)
        setOnClickListener { action() }
    }

    private fun rounded(color: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(18).toFloat()
        setStroke(dp(1), theme.border)
    }

    private fun dp(value: Int) = (value * activity.resources.displayMetrics.density + .5f).toInt()
}
