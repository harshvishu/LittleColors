package family.littlecolors

import android.app.Activity
import android.app.ActivityManager
import android.app.AlertDialog
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.ValueAnimator
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.*
import android.media.AudioManager
import android.net.Uri
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.util.Log
import family.littlecolors.DrawingBoard.Mode
import android.graphics.*
import android.graphics.drawable.GradientDrawable
import android.view.*
import android.widget.*
import java.util.Locale
import kotlin.math.min

class PlayActivity : Activity() {
    private var darkMode = false
    private var autoSaveGallery = true
    private val studio get() = StudioTheme(darkMode)
    private val cream get() = studio.background
    private val paper get() = studio.paper
    private val primary get() = studio.accent
    private val musicController by lazy { MusicController(this) }
    private val gallery by lazy { GalleryManager(this) }
    private var freehandSessionId = java.util.UUID.randomUUID().toString()
    private var lastCameraTime = -1000L
    private var cancelActiveHold: (() -> Unit)? = null
    private var awaitingExportReturn = false
    private var exportPaused = false
    private var exportShield: View? = null
    private var resumePrompt: AlertDialog? = null
    private var galleryButton: Button? = null
    private var revealIllustration: LessonIllustration? = null
    private val saveFreehand = Runnable {
        if (autoSaveGallery && playing && !learningSelected && board.freehand && board.hasFreehandInk()) {
            captureKeepsake(true, freehandSessionId)
        }
    }
    private lateinit var sounds: PlaySounds
    private lateinit var board: DrawingBoard
    private lateinit var root: LinearLayout
    private lateinit var stage: FrameLayout
    private lateinit var confetti: Confetti
    private lateinit var guide: FingerGuide
    private var picker: FrameLayout? = null
    private var guideTarget: View? = null
    private var touching = false
    private val screenPos = IntArray(2)
    private val stagePos = IntArray(2)
    private lateinit var footer: LinearLayout
    private var playing = false
    private var resumed = false
    private var musicEnabled = true
    private var shelf = 0
    private var catalogWidthDp = 320
    private val lessons by lazy { loadLearningBooks(this) }
    private val preferences by lazy { getSharedPreferences("play", MODE_PRIVATE) }
    private var learningSelected = false
    private var learningBook = LearningBook.ABC
    private var learningIndex = 0
    private var learningMode = Mode.ASSISTED
    private val lesson get() = lessons.getValue(learningBook)[learningIndex]
    private var revealVisible = false
    private var lessonCard: FrameLayout? = null
    private val lessonBoard: DrawingBoard by lazy {
        DrawingBoard(this, sounds::play, sounds::pencil) {
            if (playing && learningSelected && lessonBoard.traceComplete) handler.post(::revealLesson)
        }
    }
    private val activeBoard get() = if (learningSelected) lessonBoard else board
    private val narration by lazy {
        LessonNarration(this) { speaking ->
            musicController.setSpeaking(speaking)
        }
    }
    private val speakPictureName = Runnable {
        if (playing && resumed && !learningSelected && board.done && sounds.enabled) {
            val name = pictures[board.page].name.lowercase(Locale.ROOT).replace(' ', '_')
            narration.play("coloring/speech/$name.wav")
        }
    }
    private val endIntroduction = Runnable {
        if (playing && learningSelected && lessonBoard.showingSymbol) {
            lessonBoard.showingSymbol = false
            lessonBoard.contentDescription = "Trace ${lesson.symbol}"
            guide.visibility = View.VISIBLE
            guide.step()
        }
    }

    private fun syncMusic() {
        musicController.sync(playing && !exportPaused, resumed, musicEnabled)
    }
    private var session = false
    private var waitingPin = false
    private var pinAttempt = false
    private val handler = Handler(Looper.getMainLooper())
    private val pinned get() = getSystemService(ActivityManager::class.java).lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false)
        val prefs = preferences
        darkMode = prefs.getBoolean("darkMode", false)
        autoSaveGallery = prefs.getBoolean("autoSaveGallery", true)
        volumeControlStream = AudioManager.STREAM_MUSIC
        sounds = PlaySounds(this).apply { enabled = prefs.getBoolean("sounds", true) }
        board = DrawingBoard(this, { cue ->
            sounds.play(cue)
            if (playing && !learningSelected && cue == Cue.FINISH) {
                confetti.burst(true)
                handler.removeCallbacks(saveFreehand)
                if (autoSaveGallery) captureKeepsake(true, if (board.freehand) freehandSessionId else null)
                // Let the chime fade before saying the name.
                if (cue == Cue.FINISH && sounds.enabled) handler.postDelayed(speakPictureName, 650L)
            }
        }, sounds::pencil) { if (playing) refreshPlay() }
        board.darkMode = darkMode
        board.onFreehandStrokeEnd = {
            handler.removeCallbacks(saveFreehand)
            if (autoSaveGallery) handler.postDelayed(saveFreehand, 900L)
        }
        board.onCompletedTap = {
            handler.removeCallbacks(speakPictureName)
            speakPictureName.run()
        }
        gallery.onChanged = { galleryButton?.text = "Gallery (${gallery.count})" }
        musicEnabled = prefs.getBoolean("music",true)
        val oldMode = if (prefs.getBoolean("free",false)) Mode.FREEHAND else Mode.ASSISTED
        val mode = Mode.values().firstOrNull { it.name == prefs.getString("mode",null) } ?: oldMode
        board.open(prefs.getInt("page", 0).coerceIn(pictures.indices), mode)
        shelf = board.page/10
        learningSelected = prefs.getBoolean("learning.selected", false)
        learningBook = if (prefs.getString("learning.book", null) == LearningBook.NUMBERS.key) LearningBook.NUMBERS else LearningBook.ABC
        learningIndex = lastLesson(learningBook)
        if (prefs.getBoolean("learning.follow", false)) learningMode = Mode.FOLLOW
        parentScreen()
    }

    @Suppress("DEPRECATION")
    private fun fullscreen() {
        if (Build.VERSION.SDK_INT >= 30) {
            window.insetsController?.apply {
                systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                hide(WindowInsets.Type.systemBars())
            }
        } else {
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        }
    }

    private fun setScreen(screen: View) {
        if (Build.VERSION.SDK_INT < 30) {
            setContentView(screen)
            return
        }
        val host = FrameLayout(this).apply {
            setBackgroundColor(cream)
            addView(screen, FrameLayout.LayoutParams(-1, -1))
            setOnApplyWindowInsetsListener { view, insets ->
                val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(safe.left, safe.top, safe.right, safe.bottom)
                insets
            }
        }
        setContentView(host)
        host.requestApplyInsets()
    }

    override fun onWindowFocusChanged(focus: Boolean) {
        super.onWindowFocusChanged(focus)
        if (focus) {
            fullscreen()
            checkPin()
            if(exportPaused && waitingPin && !pinned) {
                waitingPin=false
                handler.removeCallbacks(pollPin)
                offerExportResume()
            }
        } else if (::board.isInitialized) {
            cancelActiveHold?.invoke()
            activeBoard.cancelTouch()
            touching = false
            if (playing) guide.touch(false)
        }
    }

    // Some Android pin confirmations overlay the activity without changing its focus.
    private val pollPin = object : Runnable {
        override fun run() {
            checkPin()
            if (waitingPin) handler.postDelayed(this, 350)
        }
    }

    override fun onStart() {
        super.onStart()
        if (waitingPin) handler.post(pollPin)
    }

    override fun onStop() {
        handler.removeCallbacks(pollPin)
        super.onStop()
    }

    private fun checkPin() {
        if (waitingPin && pinned) {
            waitingPin = false
            if (exportPaused) resumeExportPlay() else play()
        }
    }

    private fun requestPin() {
        if (pinned) { play(); return }
        pinAttempt = true
        waitingPin = true
        parentScreen()
        if (!startPinOrReport()) waitingPin = false
        handler.removeCallbacks(pollPin)
        if (waitingPin) handler.postDelayed(pollPin, 350)
    }

    private fun startPinOrReport(): Boolean {
        try {
            startLockTask()
            return true
        } catch (error: IllegalStateException) {
            Log.e("LittleColors","Screen pinning request failed",error)
        } catch (error: SecurityException) {
            Log.e("LittleColors","Screen pinning request denied",error)
        }
        Toast.makeText(this,"Screen pinning is unavailable. You can play without pinning.",Toast.LENGTH_LONG).show()
        return false
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density + .5f).toInt()
    private fun rounded(color: Int, radius: Int, border: Int? = null) = GradientDrawable().apply {
        setColor(color); cornerRadius = dp(radius).toFloat()
        if (border != null) setStroke(dp(1), border)
    }

    private fun label(value: String, size: Int, bold: Boolean = false) = TextView(this).apply {
        text = value; textSize = size.toFloat(); setTextColor(studio.ink)
        tag = "ink"
        gravity = Gravity.CENTER
        typeface = Typeface.create(if (bold) "sans-serif-rounded" else "sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
    }

    private fun button(value: String, primary: Boolean = false, action: () -> Unit) = Button(this).apply {
        text = value; isAllCaps = false; textSize = 16f
        setTextColor(if (primary) studio.primaryInk else studio.ink)
        tag = if (primary) "primary" else "soft"
        backgroundTintList = null
        background = rounded(if (primary) this@PlayActivity.primary else studio.soft, StudioMetrics.CONTROL_RADIUS_DP)
        minimumWidth = dp(StudioMetrics.CONTROL_TARGET_DP)
        minimumHeight = dp(StudioMetrics.CONTROL_TARGET_DP)
        val target=this
        elevation=dp(if(primary) 2 else 1).toFloat()
        val animationDuration = if (ValueAnimator.areAnimatorsEnabled()) 110L else 0L
        stateListAnimator = StateListAnimator().apply {
            addState(intArrayOf(android.R.attr.state_pressed),
                ObjectAnimator.ofFloat(target,"translationY",dp(1).toFloat()).apply { duration=animationDuration })
            addState(intArrayOf(),
                ObjectAnimator.ofFloat(target,"translationY",0f).apply { duration=animationDuration })
        }
        isSoundEffectsEnabled = false
        setPadding(dp(14), 0, dp(14), 0)
        setOnClickListener { action() }
    }

    private fun controls() = LinearLayout(this).apply {
        gravity = Gravity.CENTER; isMotionEventSplittingEnabled = false
    }

    private fun LinearLayout.item(v: View, w: Int = -2, h: Int = 50, gap: Int = 4) {
        val isControl = v is Button
        val width = if (w < 0) w else dp(if (isControl) maxOf(StudioMetrics.CONTROL_TARGET_DP, w) else w)
        val height = if (h < 0) h else dp(if (isControl) maxOf(StudioMetrics.CONTROL_TARGET_DP, h) else h)
        addView(v, LinearLayout.LayoutParams(width, height).apply {
            setMargins(dp(gap), dp(StudioMetrics.ITEM_GAP_DP), dp(gap), dp(StudioMetrics.ITEM_GAP_DP))
        })
    }

    private fun layout() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
        setPadding(dp(12), dp(8), dp(12), dp(8)); background=StudioBackground(darkMode)
        isMotionEventSplittingEnabled = false
        tag = "background"
    }

    private fun choose(page: Int, mode: Mode) {
        flushFreehandSave()
        freehandSessionId = java.util.UUID.randomUUID().toString()
        board.open(page, mode)
        shelf = page/10
        getSharedPreferences("play", MODE_PRIVATE).edit().putInt("page",page).putString("mode",mode.name).apply()
    }

    private fun parentScreen() {
        flushFreehandSave()
        cancelActiveHold?.invoke()
        val previousBoard = if (lessonCard != null) lessonBoard else board
        playing = false
        stopLesson()
        syncMusic()
        previousBoard.cancelTouch()
        (previousBoard.parent as? ViewGroup)?.removeView(previousBoard)
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        root = layout()
        val width = resources.configuration.screenWidthDp
        val wide = width >= 760
        catalogWidthDp = if (wide) width - 398 else width - 40
        val panel = menuStack()
        val scroll = ScrollView(this).apply { addView(panel); isFillViewport = true }
        root.addView(scroll, LinearLayout.LayoutParams(-1,0,1f))
        setScreen(root)
        val header = menuStack().apply {
            background = rounded(paper,24,studio.border); tag = "paper"
            setPadding(dp(12),dp(10),dp(12),dp(10))
        }
        header.item(label(if (session) "Parent menu" else "Little Colors", 30, true),h=40)
        header.item(label("100 coloring pages · ABC & 123 tracing studio",13),h=24)
        val sections = controls()
        val sectionWidth = ((width - 88) / 3).coerceAtMost(128)
        sections.item(button("Coloring", !learningSelected) { selectSection(false) }.apply { isSelected = !learningSelected },sectionWidth)
        sections.item(button("Learning", learningSelected) { selectSection(true) }.apply { isSelected = learningSelected },sectionWidth)
        sections.item(button(if (darkMode) "Light" else "Dark") { toggleTheme() },sectionWidth)
        header.item(sections,h=-2)
        panel.item(header,w=-1,h=-2)
        val workspace = LinearLayout(this).apply { orientation = if (wide) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL }
        val catalog = menuStack().apply {
            background = rounded(paper,24,studio.border); tag = "paper"
            setPadding(dp(8),dp(8),dp(8),dp(8))
        }
        val content = menuStack()
        if (wide) {
            catalog.addView(ScrollView(this).apply { addView(content); isFillViewport = true },LinearLayout.LayoutParams(-1,-1))
        } else {
            catalog.addView(content,LinearLayout.LayoutParams(-1,-2))
        }
        workspace.addView(catalog,LinearLayout.LayoutParams(if (wide) 0 else -1,if (wide) dp(468) else -2,if (wide) 1f else 0f))
        if (learningSelected) learningChooser(content) else coloringChooser(content)
        val deck = menuStack().apply {
            background = rounded(paper,24,studio.border); tag = "paper"
            setPadding(dp(8),dp(12),dp(8),dp(12))
        }
        if (wide) {
            workspace.addView(deck,LinearLayout.LayoutParams(dp(350),-2).apply { marginStart=dp(12) })
        } else {
            workspace.addView(deck,LinearLayout.LayoutParams(-1,-2).apply { topMargin=dp(12) })
        }
        val selectedPicture = if (learningSelected) lesson.illustration else pictures[board.page]
        val preview = controls().apply { background=rounded(studio.well,20,studio.border); tag="well" }
        preview.addView(thumbnail(selectedPicture),LinearLayout.LayoutParams(dp(92),dp(92)))
        preview.addView(menuStack().apply {
            item(label(if (learningSelected) "Letter / number lesson" else "Picture ${board.page+1} of ${pictures.size}",12,true),h=22)
            item(label(if (learningSelected) lesson.revealCaption else selectedPicture.name,21,true),h=-2)
            item(label(if (learningSelected) "${lesson.strokes.size} trace strokes"
                else "${selectedPicture.regions.size} color region${if(selectedPicture.regions.size==1) "" else "s"}",12),h=22)
        },LinearLayout.LayoutParams(0,-2,1f))
        deck.item(preview,w=-1,h=122)
        menuModes(deck)
        playSettings(deck, includePrimary = wide)
        panel.item(workspace,w=-1,h=-2)
        panel.item(label("Vector illustrations adapted from Twemoji · CC BY 4.0",12),h=28)
        if (!wide) {
            root.item(button(if (session && pinned) "Resume play" else "Start play", true) { requestPin() },w=-1,h=56,gap=0)
        }
    }

    private fun thumbnail(pic: Picture) = object : View(this) {
        private val pen = Paint(Paint.ANTI_ALIAS_FLAG)
        override fun onDraw(c: Canvas) {
            val s = min(width / 320f, height / 300f)
            c.save(); c.translate((width-320*s)/2,(height-300*s)/2); c.scale(s,s)
            pic.drawIllustration(c, pen, darkMode = darkMode)
            c.restore()
        }
    }

    private fun menuStack() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        isMotionEventSplittingEnabled = false
    }

    private fun coloringChooser(panel: LinearLayout) {
        val nav = controls()
        nav.item(button("‹") { shelf--; parentScreen() }.apply { isEnabled = shelf > 0; contentDescription = "Previous ten pictures" },52)
        nav.item(label("Levels ${shelf*10+1}–${shelf*10+10}",18,true))
        nav.item(button("›") { shelf++; parentScreen() }.apply { isEnabled = shelf < pictures.lastIndex/10; contentDescription = "Next ten pictures" },52)
        panel.item(nav,h=-2)
        var pages = controls()
        val roomy = catalogWidthDp >= 480
        val columns = if (roomy) 5 else 3
        val tileHeight = if (roomy) 164 else 126
        val tileWidth = ((catalogWidthDp - 20) / columns - 8).coerceAtLeast(58)
        for (i in shelf*10 until min((shelf+1)*10,pictures.size)) {
            if ((i%10)%columns == 0) {
                pages = controls(); panel.item(pages,h=-2)
            }
            val pic = pictures[i]
            val tile = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
                setPadding(dp(4),dp(4),dp(4),dp(4))
                contentDescription = pic.name
                background = rounded(if (i == board.page) studio.soft else paper, 16, if (i == board.page) primary else studio.border)
                addView(thumbnail(pic), LinearLayout.LayoutParams(-1, dp(tileHeight - 44)))
                addView(label(pic.name, 13, true).apply {
                    gravity = Gravity.CENTER
                    maxLines = 2
                }, LinearLayout.LayoutParams(-1, dp(36)))
                setOnClickListener { if (i != board.page) choose(i, board.mode); parentScreen() }
            }
            pages.item(tile, tileWidth, tileHeight)
        }
    }

    private fun menuModes(panel: LinearLayout) {
        val modes = controls()
        val currentMode = if (learningSelected) learningMode else board.mode
        val width = ((if (resources.configuration.screenWidthDp >= 760) 298 else resources.configuration.screenWidthDp-88) / 3).coerceIn(64,104)
        for ((mode,name) in listOf(Mode.ASSISTED to "Assisted",Mode.FOLLOW to "Follow Along",Mode.FREEHAND to "Freehand")) {
            val option = button(name,currentMode == mode) {
                if (learningSelected) {
                    learningMode = mode
                    preferences.edit().putBoolean("learning.follow",mode == Mode.FOLLOW).apply()
                } else if (mode != board.mode) choose(board.page,mode)
                parentScreen()
            }.apply {
                setPadding(dp(4),0,dp(4),0)
                textSize = 15f
                isSelected = currentMode == mode
                if (learningSelected && mode == Mode.FREEHAND) { isEnabled=false; alpha=.35f }
            }
            modes.item(option,width)
        }
        panel.item(modes,h=-2)
    }

    private fun selectSection(learning: Boolean) {
        learningSelected = learning
        preferences.edit().putBoolean("learning.selected", learning).apply()
        parentScreen()
    }

    private fun lastLesson(book: LearningBook): Int {
        val last = if (book == LearningBook.ABC) 25 else 9
        return preferences.getInt("learning.${book.key}.lesson",0).coerceIn(0,last)
    }

    private fun learningChooser(panel: LinearLayout) {
        val books = controls()
        for (book in LearningBook.entries) {
            books.item(button(book.title, learningBook == book) {
                learningBook = book
                learningIndex = lastLesson(book)
                preferences.edit().putString("learning.book", book.key).apply()
                parentScreen()
            }.apply {
                textSize = 24f
                isSelected = learningBook == book
                contentDescription = if (book == LearningBook.ABC) "ABC letters" else "123 numbers"
            },128,60)
        }
        panel.item(books,h=-2)
        val numbers = learningBook == LearningBook.NUMBERS
        val columns = if (numbers) { if (catalogWidthDp >= 480) 5 else 3 }
            else ((catalogWidthDp - 24) / 48).coerceIn(4,7)
        lessons.getValue(learningBook).withIndex().chunked(columns).forEach { group ->
            val row = controls()
            for ((index, item) in group) {
                val title = if (numbers) "${item.symbol}\n${item.caption}" else item.symbol
                row.item(button(title, index == learningIndex) {
                    chooseLesson(index)
                    parentScreen()
                }.apply {
                    isSelected = index == learningIndex
                    textSize = if (numbers) 24f else 20f
                    if (numbers) text = SpannableString(title).apply {
                        setSpan(RelativeSizeSpan(0.55f), item.symbol.length + 1, title.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    }
                    setPadding(0,0,0,0)
                },((catalogWidthDp-24)/columns-6).coerceAtLeast(35),if(numbers) 100 else 52,3)
            }
            panel.item(row,h=-2)
        }
    }

    private fun chooseLesson(index: Int) {
        learningIndex = index
        preferences.edit().putInt("learning.${learningBook.key}.lesson",index).apply()
    }

    private fun playSettings(panel: LinearLayout, includePrimary: Boolean) {
        val audio = controls()
        val controlWidth = if (resources.configuration.screenWidthDp >= 760) 148 else ((resources.configuration.screenWidthDp-72)/2).coerceAtMost(220)
        audio.item(button(if (sounds.enabled) "Sound on" else "Sound off") {
            sounds.enabled = !sounds.enabled
            getSharedPreferences("play", MODE_PRIVATE).edit().putBoolean("sounds",sounds.enabled).apply()
            if (sounds.enabled) sounds.play(Cue.SWATCH)
            parentScreen()
        },controlWidth,44)
        audio.item(button(if (musicEnabled) "Music on" else "Music off") {
            musicEnabled = !musicEnabled
            getSharedPreferences("play",MODE_PRIVATE).edit().putBoolean("music",musicEnabled).apply()
            parentScreen()
        },controlWidth,44)
        panel.item(audio,w=-1,h=-2)
        val keepsakes = controls()
        galleryButton = button("Gallery (${gallery.count})") {
            gallery.show(darkMode,autoSaveGallery,{ toggleAutoSave(); parentScreen() },::exportKeepsake)
        }
        keepsakes.item(requireNotNull(galleryButton),controlWidth,44)
        keepsakes.item(button(if(autoSaveGallery) "Auto-save on" else "Manual save") {
            toggleAutoSave()
            parentScreen()
        },controlWidth,44)
        panel.item(keepsakes,w=-1,h=-2)
        val isPinned = pinned
        val pinControl = if (pinAttempt && !isPinned) {
            button("Play is unpinned\nPlay without pinning") { waitingPin = false; play() }.apply {
                contentDescription = "Play without pinning"
                textSize = 14f
            }
        } else {
            label(if (isPinned) "App is pinned" else "Start play to pin the app to the screen.",15)
        }
        panel.item(pinControl,220)
        if (includePrimary) {
            panel.item(button(if (session && isPinned) "Resume play" else "Start play", true) { requestPin() },220)
        }
        panel.item(button(getString(R.string.privacy_policy_title)) { showPrivacyPolicy() },220,h=44)
        panel.item(button("Exit play", action = ::closePlay).apply {
            if (!session) visibility = View.INVISIBLE
        },220)
    }

    private fun showPrivacyPolicy() {
        val dialog = AlertDialog.Builder(this)
            .setTitle(R.string.privacy_policy_title)
            .setMessage(R.string.privacy_policy_text)
            .setPositiveButton(android.R.string.ok, null)
        if (!pinned) {
            dialog.setNeutralButton(R.string.privacy_policy_open) { _, _ ->
                val website = Uri.parse(getString(R.string.privacy_policy_url))
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, website))
                } catch (_: ActivityNotFoundException) {
                    Toast.makeText(this, R.string.privacy_policy_no_browser, Toast.LENGTH_SHORT).show()
                }
            }
        }
        dialog.show()
    }

    private fun play() {
        if (learningSelected) {
            playLesson()
            return
        }
        stopNarration()
        session = true; playing = true
        syncMusic()
        musicController.nextDrawing()
        root = layout()
        root.addView(playToolbar(pictureHeading()),LinearLayout.LayoutParams(-1,dp(toolbarHeight)))
        board.background = rounded(studio.canvas, StudioMetrics.SURFACE_RADIUS_DP, studio.border)
        board.tag = "canvas"
        (board.parent as? ViewGroup)?.removeView(board)
        root.addView(board, LinearLayout.LayoutParams(-1, 0, 1f))
        footer = controls()
        root.item(footer, w = -1, h = if(board.freehand) 118 else 78)
        showPlaySurface()
        refreshPlay()
    }

    private fun pictureHeading(): View {
        val pictureNumber = label("★  ${board.page+1} / ${pictures.size}", 13).apply {
            contentDescription = "Picture ${board.page+1} of ${pictures.size}"
        }
        return menuStack().apply {
            gravity = Gravity.CENTER
            addView(label(pictures[board.page].name,24,true))
            addView(pictureNumber)
        }
    }

    private fun exitButton() = button("×") {}.apply {
        textSize = 26f
        contentDescription = "Hold five seconds to close app"
        bindHold(this,5000L,::closePlay)
    }

    private val toolbarHeight get() = if (resources.configuration.screenWidthDp < 600) 104 else 60

    private fun playToolbar(title: View? = null, replay: View? = null, camera: Boolean = true) = FrameLayout(this).apply {
        isMotionEventSplittingEnabled = false
        val compact = resources.configuration.screenWidthDp < 600
        val controlTop = if (compact) dp(50) else dp(3)
        if (title != null) {
            addView(title,FrameLayout.LayoutParams(-1,if(compact) dp(48) else -1).apply {
                if (!compact) { marginStart=dp(62); marginEnd=dp(if(replay==null) 174 else 230) }
            })
        }
        addView(homeButton(),FrameLayout.LayoutParams(dp(54),dp(48),Gravity.TOP or Gravity.START).apply {
            marginStart = dp(4); topMargin = controlTop
        })
        val actions = controls()
        if (replay != null) actions.item(replay,44,48,2)
        if (camera) actions.item(button("▣") { manualSnapshot() }.apply {
            contentDescription="Save snapshot to gallery"
        },44,48,2)
        actions.item(button(if (darkMode) "☀" else "☾") {}.apply {
            contentDescription="Hold to switch theme"
            tag = "theme-control"
            bindHold(this,1200L,::toggleTheme)
        },44,48,2)
        actions.item(exitButton(),44,48,2)
        addView(actions,FrameLayout.LayoutParams(-2,dp(54),Gravity.TOP or Gravity.END).apply {
            topMargin=controlTop
        })
    }

    private fun toggleTheme() {
        darkMode = !darkMode
        preferences.edit().putBoolean("darkMode",darkMode).apply()
        board.darkMode = darkMode
        lessonBoard.darkMode = darkMode
        revealIllustration?.darkMode = darkMode
        if (!playing) { parentScreen(); return }
        fun redraw(view: View) {
            val padding=Rect(view.paddingLeft,view.paddingTop,view.paddingRight,view.paddingBottom)
            when(view.tag) {
                "background" -> view.background=StudioBackground(darkMode)
                "paper" -> view.background=rounded(paper,24,studio.border)
                "canvas" -> view.background=rounded(studio.canvas,24,studio.border)
                "well" -> view.background=rounded(studio.well,20,studio.border)
                "primary", "soft" -> {
                    val primary=view.tag=="primary"
                    view.background=rounded(if(primary) this@PlayActivity.primary else studio.soft,16)
                    if(view is TextView) view.setTextColor(if(primary) studio.primaryInk else studio.ink)
                }
                "ink" -> if(view is TextView) view.setTextColor(studio.ink)
                "theme-control" -> if(view is TextView) {
                    view.text=if(darkMode) "☀" else "☾"
                    view.setTextColor(studio.ink)
                    view.background=rounded(studio.soft,18)
                }
            }
            view.setPadding(padding.left,padding.top,padding.right,padding.bottom)
            if(view is ViewGroup) for(i in 0 until view.childCount) redraw(view.getChildAt(i))
            view.invalidate()
        }
        redraw(window.decorView)
    }

    private fun toggleAutoSave() {
        autoSaveGallery=!autoSaveGallery
        preferences.edit().putBoolean("autoSaveGallery",autoSaveGallery).apply()
        if(!autoSaveGallery) handler.removeCallbacks(saveFreehand)
    }

    private fun flushFreehandSave() {
        handler.removeCallbacks(saveFreehand)
        if(::board.isInitialized && autoSaveGallery && playing && !learningSelected && board.freehand && board.hasFreehandInk()) {
            captureKeepsake(true,freehandSessionId)
        }
    }

    private fun manualSnapshot() {
        val now=SystemClock.uptimeMillis()
        if(now-lastCameraTime<900L) return
        lastCameraTime=now
        captureKeepsake(false)
    }

    private fun captureKeepsake(autoSaved:Boolean,id:String?=null,exportAfter:Boolean?=null) {
        val source = try { if(learningSelected && revealVisible) {
            val view=lessonCard
            if(view==null || view.width<=0 || view.height<=0) {
                Log.e("LittleColors","Cannot capture an unavailable lesson reveal")
                Toast.makeText(this,"Snapshot is not ready. Please try again.",Toast.LENGTH_SHORT).show()
                return
            }
            Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888).also { view.draw(Canvas(it)) }
        } else {
            if(activeBoard.width<=0 || activeBoard.height<=0) {
                Log.e("LittleColors","Cannot capture an unmeasured drawing board")
                Toast.makeText(this,"Snapshot is not ready. Please try again.",Toast.LENGTH_SHORT).show()
                return
            }
            activeBoard.snapshotBitmap()
        } } catch (error: OutOfMemoryError) {
            Log.e("LittleColors","Not enough memory to capture a keepsake",error)
            Toast.makeText(this,"Not enough memory for a snapshot. Please try again.",Toast.LENGTH_LONG).show()
            return
        }
        val tag=if(learningSelected) learningBook.key else when(board.mode) {
            Mode.ASSISTED -> "assisted"
            Mode.FOLLOW -> "follow"
            Mode.FREEHAND -> "freehand"
        }
        val title=if(learningSelected) lesson.revealCaption else pictures[board.page].name
        val modeLabel=if(learningSelected) "${learningBook.title} Learning" else when(board.mode) {
            Mode.ASSISTED -> "Assisted"
            Mode.FOLLOW -> "Follow Along"
            Mode.FREEHAND -> "Freehand"
        }
        gallery.save(source,title,tag,modeLabel,darkMode,autoSaved,id) { item ->
            if(!isFinishing && !isDestroyed) {
                if(!autoSaved) {
                    Toast.makeText(this,"Saved snapshot to Gallery",Toast.LENGTH_SHORT).show()
                    if(::stage.isInitialized && playing) {
                        stage.foreground=android.graphics.drawable.ColorDrawable(0x99ffffff.toInt())
                        stage.postDelayed({ stage.foreground=null },220L)
                    }
                }
                if(exportAfter!=null) exportKeepsake(item,exportAfter)
            }
        }
    }

    private fun exportKeepsake(item:GalleryItem,share:Boolean) {
        fun launch() {
            pauseExportPlay()
            awaitingExportReturn=true
            if(!gallery.export(item,share)) {
                awaitingExportReturn=false
                resumeExportPlay()
            }
        }
        if(!pinned) { launch(); return }
        AlertDialog.Builder(this)
            .setTitle("Leave pinned play to export?")
            .setMessage("Your keepsake is saved. Sharing or saving a PNG opens another app and ends screen pinning. A parent must resume play afterward.")
            .setNegativeButton("Keep playing",null)
            .setPositiveButton("Unpin and continue") { _,_ ->
                pauseExportPlay()
                try {
                    stopLockTask()
                    val deadline=SystemClock.uptimeMillis()+2000L
                    fun awaitUnpin() {
                        if(isFinishing || isDestroyed || !resumed) {
                            Log.i("LittleColors","Export cancelled while leaving the app")
                            resumeExportPlay()
                        } else if(!pinned) launch()
                        else if(SystemClock.uptimeMillis()<deadline) handler.postDelayed(::awaitUnpin,50L)
                        else {
                            Log.e("LittleColors","Timed out waiting for Android to unpin")
                            resumeExportPlay()
                            Toast.makeText(this,"Android did not allow unpinning. Your keepsake is safe in Gallery.",Toast.LENGTH_LONG).show()
                        }
                    }
                    handler.post(::awaitUnpin)
                } catch(error:SecurityException) {
                    Log.e("LittleColors","Export unpin denied",error)
                    resumeExportPlay()
                    Toast.makeText(this,"Unpinning is controlled by this device. Your keepsake remains in Gallery.",Toast.LENGTH_LONG).show()
                } catch(error:IllegalStateException) {
                    Log.e("LittleColors","Export unpin failed",error)
                    resumeExportPlay()
                    Toast.makeText(this,"Could not unpin. Please try from the Parent menu.",Toast.LENGTH_LONG).show()
                }
            }.show()
    }

    private fun pauseExportPlay() {
        activeBoard.cancelTouch()
        cancelActiveHold?.invoke()
        stopNarration()
        sounds.stop()
        if(playing && !exportPaused) {
            exportShield=View(this).apply {
                isClickable=true
                contentDescription="Play paused. Tap for parent resume controls"
                setBackgroundColor(0x44000000)
                setOnClickListener { offerExportResume() }
            }
            stage.addView(exportShield,FrameLayout.LayoutParams(-1,-1))
        }
        exportPaused=playing
        syncMusic()
    }

    private fun resumeExportPlay() {
        waitingPin=false
        exportPaused=false
        exportShield?.let { (it.parent as? ViewGroup)?.removeView(it) }
        exportShield=null
        syncMusic()
    }

    private fun offerExportResume() {
        if(!exportPaused || resumePrompt?.isShowing==true) return
        waitingPin=false
        handler.removeCallbacks(pollPin)
        resumePrompt=AlertDialog.Builder(this).setTitle("Resume play")
            .setMessage("Choose whether to pin Little Colors before returning to your drawing.")
            .setCancelable(false)
            .setNegativeButton("Play without pinning") { _,_ -> resumeExportPlay() }
            .setPositiveButton("Pin and resume") { _,_ ->
                waitingPin=true
                if(!startPinOrReport()) {
                    waitingPin=false
                    handler.post { offerExportResume() }
                }
                handler.removeCallbacks(pollPin)
                handler.postDelayed(pollPin,350L)
            }.create().also { it.show() }
    }

    @Deprecated("Document picker uses the native Activity result API")
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        if(!gallery.handleActivityResult(requestCode,resultCode,data)) super.onActivityResult(requestCode,resultCode,data)
    }

    private fun showPlaySurface() {
        picker = null
        guideTarget = null
        stage = FrameLayout(this).apply { isMotionEventSplittingEnabled = false; addView(root) }
        guide = FingerGuide(this, { playing && guideTarget == null && activeBoard.guidesFollowing }, ::locateFinger)
        stage.addView(guide)
        confetti = Confetti(this)
        stage.addView(confetti)
        if (touching) guide.touch(true)
        setScreen(stage)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        fullscreen()
    }

    private fun playLesson() {
        stopLesson()
        session = true
        playing = true
        revealVisible = false
        syncMusic()
        musicController.nextDrawing()
        root = layout()

        root.addView(lessonToolbar(),LinearLayout.LayoutParams(-1,dp(toolbarHeight)))

        lessonBoard.darkMode = darkMode
        lessonBoard.openTrace(lesson.strokes,learningMode)
        lessonBoard.contentDescription = lesson.symbol
        (lessonBoard.parent as? ViewGroup)?.removeView(lessonBoard)
        val card = FrameLayout(this).apply {
            isMotionEventSplittingEnabled = false
            background = rounded(studio.canvas,26,studio.border)
            tag = "canvas"
            cameraDistance = resources.displayMetrics.density * 5500f
            addView(lessonBoard,FrameLayout.LayoutParams(-1,-1))
        }
        lessonCard = card
        root.addView(card,LinearLayout.LayoutParams(-1,0,1f))
        footer = controls()
        root.item(footer,w=-1,h=64)
        showPlaySurface()
        guide.visibility = View.INVISIBLE
        if (resumed) handler.postDelayed(endIntroduction,1200)
        speakLesson()
    }

    private fun lessonToolbar() = playToolbar(label(learningBook.title,25,true),
        button("♫") { speakLesson() }.apply {
            contentDescription = "Replay narration"
            isEnabled = sounds.enabled
        })

    private fun revealLesson() {
        val card = lessonCard ?: return
        if (!playing || !learningSelected || revealVisible || !lessonBoard.traceComplete) return
        musicController.suspendForReveal()
        revealVisible = true
        guide.visibility = View.INVISIBLE
        card.animate().rotationY(90f).setDuration(170).withEndAction {
            if (lessonCard !== card) return@withEndAction
            card.removeAllViews()
            val face = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                contentDescription = if (lesson.book == LearningBook.NUMBERS) {
                    "${lesson.revealCaption}. Tap objects to count, or tap caption to hear again"
                } else {
                    "${lesson.revealCaption}. Tap to hear again"
                }
                setOnClickListener { revealIllustration?.bounceAll(); speakLesson() }
                isSoundEffectsEnabled = false
                val onItemCounted: ((Int) -> Unit)? = if (lesson.book == LearningBook.NUMBERS) {
                    { count ->
                        if (resumed && !exportPaused && playing && learningSelected && revealVisible && sounds.enabled) {
                            narration.play("learning/speech/count_$count.wav")
                        }
                    }
                } else null
                revealIllustration = LessonIllustration(this@PlayActivity, lesson, onItemCounted,::speakLesson).apply {
                    darkMode=this@PlayActivity.darkMode
                }
                addView(revealIllustration,LinearLayout.LayoutParams(-1,0,1f))
                addView(label(lesson.revealCaption, 34, true).apply {
                    setPadding(dp(12),0,dp(12),dp(16))
                    contentDescription="${lesson.revealCaption}. Tap to hear again"
                    setOnClickListener { revealIllustration?.bounceAll(); speakLesson() }
                },LinearLayout.LayoutParams(-1,-2))
            }
            face.isClickable = false
            card.addView(face,FrameLayout.LayoutParams(-1,-1))
            card.rotationY = -90f
            card.animate().rotationY(0f).setDuration(170).withEndAction {
                if (lessonCard !== card) return@withEndAction
                face.isClickable = true
                footer.removeAllViews()
                footer.orientation=LinearLayout.HORIZONTAL
                footer.item(button("Trace again") { flipBack(card,face) },108,54,2)
                footer.item(button("Share") { captureKeepsake(false,exportAfter=true) },84,54,2)
                val last = learningIndex == lessons.getValue(learningBook).lastIndex
                footer.item(button(if(last) "Finish" else "Next", true) {
                    if (last) parentScreen()
                    else {
                        chooseLesson(learningIndex+1)
                        playLesson()
                    }
                }.apply {
                    textSize = if(last) 20f else 26f
                    contentDescription = if (last) "Finish book" else "Next lesson"
                },84,54,2)
                confetti.burst(true)
                if (resumed && !exportPaused) sounds.play(Cue.READY)
                speakLesson()
                if (autoSaveGallery) face.post {
                    if (playing && revealVisible && lessonCard === card) captureKeepsake(true)
                }
            }.start()
        }.start()
    }

    private fun flipBack(card: FrameLayout, face: View) {
        face.isClickable = false
        footer.removeAllViews()
        narration.stop()
        card.animate().rotationY(-90f).setDuration(170).withEndAction {
            if (lessonCard !== card) return@withEndAction
            playLesson()
            lessonCard?.apply {
                rotationY = 90f
                animate().rotationY(0f).setDuration(170).start()
            }
        }.start()
    }

    private fun speakLesson() {
        if (resumed && !exportPaused && playing && learningSelected && sounds.enabled) {
            narration.play(lesson.recording(revealVisible))
        }
    }

    private fun stopLesson() {
        handler.removeCallbacks(endIntroduction)
        lessonCard?.animate()?.cancel()
        lessonCard = null
        revealIllustration = null
        stopNarration()
    }

    private fun speakSwatch(name: String) {
        if (playing && resumed && !learningSelected && sounds.enabled) {
            val slug = name.lowercase(Locale.ROOT).replace(' ', '_')
            narration.play("coloring/colors/$slug.wav")
        }
    }

    private fun stopNarration() {
        handler.removeCallbacks(speakPictureName)
        narration.stop()
    }

    private fun closePlay() {
        flushFreehandSave()
        cancelActiveHold?.invoke()
        waitingPin = false
        activeBoard.cancelTouch()
        stopLesson()
        sounds.stop()
        if (pinned) stopLockTask()
        finishAndRemoveTask()
    }

    private fun homeButton() = button("⌂") {}.apply {
        textSize = 27f
        contentDescription = "Hold two seconds for home"
        bindHold(this,2000L) { shelf = board.page/10; parentScreen() }
    }

    private fun bindHold(exit: Button, duration: Long, action: () -> Unit) {
        val idle = exit.text
        var started = -1L
        val card = menuStack().apply {
            setPadding(dp(24),dp(20),dp(24),dp(20))
            background=rounded(paper,26,studio.border)
        }
        val message = label(when(duration) {
            1200L -> "Switching theme"
            1500L -> "Finishing artwork"
            2000L -> "Returning to Home"
            else -> "Closing Little Colors"
        },22,true)
        card.item(message,h=-2)
        val progress = ProgressBar(this,null,android.R.attr.progressBarStyleHorizontal).apply { max=1000 }
        card.item(progress,w=-1,h=12)
        card.item(label("Keep holding to continue.\nRelease to keep playing.",16),h=-2)
        val overlay = PopupWindow(card,dp(minOf(resources.configuration.screenWidthDp-32,360)),-2,false).apply {
            isTouchable=false
            elevation=dp(12).toFloat()
        }
        fun reset() {
            started = -1
            exit.text = if(exit.tag=="theme-control") { if(darkMode) "☀" else "☾" } else idle
            exit.scaleX=1f; exit.scaleY=1f
            overlay.dismiss()
            cancelActiveHold=null
        }
        val tick = object : Runnable {
            override fun run() {
                if (started < 0) return
                if (!exit.isShown || !exit.hasWindowFocus()) { reset(); return }
                val left = duration - (SystemClock.uptimeMillis() - started)
                if (left <= 0) { reset(); action(); return }
                exit.text = ((left+999)/1000).toString()
                progress.progress=(((duration-left)*1000)/duration).toInt()
                exit.postDelayed(this,minOf(left,50L))
            }
        }
        fun cancel() { exit.removeCallbacks(tick); reset() }
        fun start() {
            cancelActiveHold?.invoke()
            card.background=rounded(paper,26,studio.border)
            for(i in 0 until card.childCount) {
                (card.getChildAt(i) as? TextView)?.setTextColor(studio.ink)
            }
            started=SystemClock.uptimeMillis()
            cancelActiveHold=::cancel
            exit.scaleX=.97f; exit.scaleY=.97f
            overlay.showAtLocation(window.decorView,Gravity.CENTER,0,0)
            tick.run()
        }
        exit.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(view:View) {}
            override fun onViewDetachedFromWindow(view:View) { cancel() }
        })
        exit.setOnKeyListener { _,key,event ->
            if(key !in listOf(KeyEvent.KEYCODE_ENTER,KeyEvent.KEYCODE_DPAD_CENTER,KeyEvent.KEYCODE_SPACE)) false
            else {
                if(event.action==KeyEvent.ACTION_DOWN && event.repeatCount==0) start()
                else if(event.action==KeyEvent.ACTION_UP) cancel()
                true
            }
        }
        exit.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> start()
                MotionEvent.ACTION_MOVE -> if (e.x !in 0f..exit.width.toFloat() || e.y !in 0f..exit.height.toFloat()) cancel()
                MotionEvent.ACTION_CANCEL, MotionEvent.ACTION_POINTER_DOWN -> cancel()
                MotionEvent.ACTION_UP -> {
                    val complete = started >= 0 && e.eventTime-started >= duration && !isFinishing
                    cancel()
                    if (complete) action()
                }
            }
            true
        }
    }

    private fun refreshPlay() {
        board.contentDescription = pictures[board.page].name + ". " + board.hint
        picker?.let { stage.removeView(it) }
        picker = null
        guideTarget = null
        root.visibility = if (board.choosing) View.INVISIBLE else View.VISIBLE
        footer.removeAllViews()
        footer.orientation=LinearLayout.HORIZONTAL
        footer.visibility = if (board.freehand || board.done) View.VISIBLE else View.GONE
        if (board.choosing) {
            openPicker()
        } else if (board.freehand && !board.done) {
            footer.orientation=LinearLayout.VERTICAL
            val swatches=controls()
            val available = resources.configuration.screenWidthDp - 34
            val colors = pictures[board.page].swatches
            val swatch = ((available / (colors.size+1)) - 4).coerceIn(28,72)
            colors.forEach { (name, color) ->
                val dot = button(if (!board.erasing && board.selected == color) "✓" else "") {
                    speakSwatch(name)
                    board.pick(color)
                }
                dot.contentDescription = name
                dot.tag=null
                dot.textSize = 24f
                dot.background = rounded(color, 17, ink)
                dot.isSelected = !board.erasing && board.selected == color
                dot.setTextColor(if (Color.luminance(color) < .38f) Color.WHITE else ink)
                dot.setPadding(0,0,0,0)
                swatches.item(dot, swatch, min(swatch,56),2)
            }
            val eraser = button("▱",board.erasing) { board.erase() }.apply {
                contentDescription = "Eraser"; isSelected = board.erasing; textSize = 24f; setPadding(0,0,0,0)
            }
            swatches.item(eraser,swatch,min(swatch,56),2)
            footer.addView(swatches)
            val actions=controls()
            actions.item(button("Clear drawing") { restartPicture() },128,46)
            actions.item(button("Finish",true) {}.apply {
                contentDescription="Hold to finish freehand drawing"
                bindHold(this,1500L) { handler.removeCallbacks(saveFreehand); board.finishFreehand() }
            },128,46)
            footer.addView(actions)
        } else if (board.done) {
            footer.item(button("Again") { restartPicture() },80,56,2)
            footer.item(button("Share") { captureKeepsake(false,if(board.freehand) freehandSessionId else null,true) },80,56,2)
            val next = button("Next ➜", true) {
                choose((board.page+1) % pictures.size, board.mode)
                play()
            }.apply {
                textSize = 18f
                contentDescription = if (board.page == pictures.lastIndex) "Play again" else "Next picture"
            }
            footer.item(next,96,56,2)
            guideTarget = next
        }
        guide.step()
    }

    private fun openPicker() {
        val overlay = FrameLayout(this).apply {
            background=StudioBackground(darkMode)
            tag = "background"
            isMotionEventSplittingEnabled = false
            isClickable = true
        }
        val grid = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            isMotionEventSplittingEnabled = false
            setPadding(dp(8),dp(toolbarHeight+8),dp(8),dp(8))
        }
        val columns = if (resources.configuration.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE) 3 else 2
        for (group in pictures[board.page].swatches.chunked(columns)) {
            val row = controls()
            for ((name,color) in group) {
                val suggested = color == board.suggestedColor
                val tile = button(if (suggested) "Try me!  ★\n$name" else name) {
                    speakSwatch(name)
                    board.pick(color)
                }.apply {
                    contentDescription = if (suggested) "$name, suggested color" else name
                    tag=null
                    textSize = 24f
                    setTextColor(if (Color.luminance(color) < .38f) Color.WHITE else ink)
                    background = rounded(color,24,if(suggested) studio.gold else ink)
                }
                row.addView(tile,LinearLayout.LayoutParams(0,-1,1f).apply { setMargins(dp(5),dp(5),dp(5),dp(5)) })
                if (suggested) guideTarget = tile
            }
            grid.addView(row,LinearLayout.LayoutParams(-1,0,1f))
        }
        overlay.addView(grid)
        overlay.addView(playToolbar(label("Pick a color",25,true),camera=false),FrameLayout.LayoutParams(-1,dp(toolbarHeight),Gravity.TOP).apply {
            marginStart = dp(12); marginEnd = dp(12); topMargin = dp(8)
        })
        picker = overlay
        stage.addView(overlay,stage.indexOfChild(guide))
    }

    private fun locateFinger(t: Float, out: PointF): Boolean {
        val drawing = activeBoard
        val target = guideTarget ?: drawing
        if (!target.isShown || target.width <= 0) return false
        target.getLocationInWindow(screenPos)
        stage.getLocationInWindow(stagePos)
        if (target == drawing) drawing.guidePoint(t,out)
        else out.set(target.width*.5f,target.height*.5f - dp(12)*(1f-t))
        out.offset((screenPos[0]-stagePos[0]).toFloat(),(screenPos[1]-stagePos[1]).toFloat())
        return true
    }

    private fun restartPicture() {
        handler.removeCallbacks(saveFreehand)
        stopNarration()
        freehandSessionId=java.util.UUID.randomUUID().toString()
        board.open(board.page,board.mode)
        musicController.nextDrawing()
        refreshPlay()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            touching = true
            if (playing) guide.touch(true)
        }
        val handled = super.dispatchTouchEvent(event)
        if (event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL) {
            touching = false
            if (playing) guide.touch(false)
        }
        return handled
    }

    override fun onConfigurationChanged(config: android.content.res.Configuration) {
        super.onConfigurationChanged(config)
        cancelActiveHold?.invoke()
        gallery.resize()
        if (!playing) parentScreen()
        else {
            activeBoard.cancelTouch()
            touching=false
            guide.touch(false)
            root.removeViewAt(0)
            root.addView(if(learningSelected) lessonToolbar() else playToolbar(pictureHeading()),
                0,LinearLayout.LayoutParams(-1,dp(toolbarHeight)))
            if(!learningSelected) refreshPlay()
        }
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        syncMusic()
        if(awaitingExportReturn) {
            awaitingExportReturn=false
            handler.post { offerExportResume() }
        }
        if (playing && learningSelected && lessonBoard.showingSymbol) handler.postDelayed(endIntroduction,1200)
    }

    override fun onPause() {
        flushFreehandSave()
        cancelActiveHold?.invoke()
        resumed = false
        handler.removeCallbacks(endIntroduction)
        stopNarration()
        syncMusic()
        sounds.stop()
        activeBoard.cancelTouch()
        super.onPause()
    }

    override fun onDestroy() {
        stopLesson()
        musicController.release()
        gallery.dispose()
        sounds.release()
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    @Deprecated("Legacy back dispatch is explicitly enabled for pinned play")
    override fun onBackPressed() { if (!playing && !session) super.onBackPressed() }
}
