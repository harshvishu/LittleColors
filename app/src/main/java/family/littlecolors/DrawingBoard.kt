package family.littlecolors

import android.content.Context
import android.graphics.*
import android.os.Looper
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import org.json.JSONObject
import kotlin.math.min

internal val ink = Color.rgb(24, 36, 58)
internal val palette = listOf("Coral" to 0xfffa7481.toInt(), "Gold" to 0xffffbf46.toInt(),
    "Leaf" to 0xff58ca94.toInt(), "Sky" to 0xff58bcf2.toInt(), "Plum" to 0xffaf86ee.toInt(), "Peach" to 0xffff995e.toInt())

internal class DrawingBoard(context: Context, private val sound: (Cue) -> Unit, private val pencilSound: (Boolean) -> Unit, val changed: () -> Unit) : View(context) {
    var page = 0
        private set
    enum class Mode { ASSISTED, FOLLOW, FREEHAND }
    var mode = Mode.ASSISTED
        private set
    val freehand get() = mode == Mode.FREEHAND
    var darkMode = false
        set(value) { field = value; invalidate() }
    var onFreehandStrokeEnd: (() -> Unit)? = null
    var onCompletedTap: (() -> Unit)? = null
    private var freehandDone = false
    private var toolPosition: PointF? = null
    private var doneBounceStart = -1L
    private var capturing = false
    private val boardInk get() = if (darkMode) 0xfff3f5f7.toInt() else ink
    var erasing = false
        private set
    fun erase() {
        if (done) return
        erasing = true
        if (freehand && toolPosition == null) toolPosition = PointF(160f, 150f)
        invalidate()
        changed()
    }
    private val clearInk = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
    private var lastX = 0f
    private var lastY = 0f
    private val cursor = PointF()
    private var followTarget = 0f
    private var lastFollowFrame = -1L
    val guidesFollowing get() = mode == Mode.FOLLOW && !showingSymbol && !choosing && !done
    private val followRadius = 54f
    private val followLead = 32f
    private val pencilUnitsPerMillisecond = .16f
    private val fillUnitsPerMillisecond = .26f
    private val picture get() = pictures[page]
    private var orientedLoop = -1
    private var lessonStrokes: List<Path>? = null
    private val outlines get() = lessonStrokes ?: picture.outlines
    val traceComplete get() = lessonStrokes != null && outline == 1f
    private var symbolFadeStart = 0L
    var showingSymbol = false
        set(value) {
            if (field && !value) symbolFadeStart = SystemClock.uptimeMillis()
            field = value
            invalidate()
        }
    private val lessonInk get() = if (darkMode) 0xffa9b8ff.toInt() else 0xff2d4fce.toInt()
    private var outlineDistance = 0f
    private var outline = 0f
    private var fill = 0f
    private val colors = mutableListOf<Int>()
    var selected: Int? = null
        private set
    val suggestedColor get() = picture.previewColors.getOrNull(colors.size)
    val choosing get() = lessonStrokes == null && !freehand && outline == 1f && !done && selected == null
    val done get() = if (lessonStrokes == null) {
        if (freehand) freehandDone else colors.size == picture.regions.size
    } else traceComplete
    val hint get() = when {
        freehand && !done -> if (erasing) "Erase with your finger" else "Draw with your finger"
        mode == Mode.FOLLOW && !done && !choosing -> if (lessonStrokes != null) "Follow the outline"
            else if (outline < 1f) "Draw on the dotted outline" else "Color the highlighted area"
        done -> "Picture complete!"
        outline < 1 -> "Touch and hold to draw"
        choosing -> "Pick a color"
        else -> "Touch and hold to paint"
    }
    private data class Stroke(val color: Int, val erase: Boolean, val path: Path, val x: Float, val y: Float, var moved: Boolean = false)
    private val strokes = mutableListOf<Stroke>()
    private var pointer = -1
    private var lastTime = -1L
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val measure = PathMeasure()
    private val segment = Path()
    private var lengths = outlines.map { PathMeasure(it, false).length }
    private var strokeDistances = lengths.runningFold(0f) { sum,length -> sum + length }
    private val totalLength get() = strokeDistances.last()
    private val scale get() = min(width / 300f, height / 288f).coerceAtLeast(.001f)
    private val left get() = (width - 320 * scale) / 2
    private val top get() = (height - 300 * scale) / 2

    private val dotted = DashPathEffect(floatArrayOf(.4f, 6.2f), 0f)
    private val tip = FloatArray(2)
    private val wood = Path().apply { moveTo(0f,0f); lineTo(9f,-4.8f); lineTo(9f,4.8f); close() }
    private val nib = Path().apply { moveTo(0f,0f); lineTo(3.6f,-2f); lineTo(3.6f,2f); close() }
    private companion object {
        const val ERASER_DIAMETER = 19f
        val geometry by lazy {
            val resource = requireNotNull(Picture::class.java.getResourceAsStream("/artwork/pages.json"))
            val pages = JSONObject(resource.bufferedReader().use { it.readText() })
            pages.keys().asSequence().associateWith { name ->
                val regions = pages.getJSONObject(name).getJSONArray("regions")
                List(regions.length()) { parsePaintGeometry(regions.getJSONArray(it).getString(1)) }
            }
        }
    }
    private var paintPlans = emptyList<PaintFillPlan>()
    private var outlineCoverage = emptyList<TargetCoverage>()
    private var fillCoverage = emptyList<TargetCoverage>()
    private val sparkle = Path().apply {
        moveTo(0f,-9f); quadTo(1f,-1f,7f,0f); quadTo(1f,1f,0f,9f)
        quadTo(-1f,1f,-7f,0f); quadTo(-1f,-1f,0f,-9f); close()
    }
    private fun sampleRegion(path: Path): PaintGeometry {
        val sampler = PathMeasure(path, true)
        val position = FloatArray(2)
        val contours = mutableListOf<List<PaintPoint>>()
        do {
            val count = kotlin.math.ceil(sampler.length).toInt().coerceAtLeast(1)
            val points = (0..count).map {
                sampler.getPosTan(sampler.length * it / count, position, null)
                PaintPoint(position[0], position[1])
            }.toMutableList()
            if (points.first() != points.last()) points.add(points.first())
            contours.add(points)
        } while (sampler.nextContour())
        return PaintGeometry(contours)
    }

    fun open(index: Int, newMode: Mode) {
        cancelTouch()
        lessonStrokes = null
        showingSymbol = false
        page = index
        mode = newMode
        erasing = false
        outlineDistance = 0f
        outline = 0f
        fill = 0f
        colors.clear()
        strokes.clear()
        freehandDone = false
        toolPosition = null
        doneBounceStart = -1L
        selected = if (freehand) picture.swatches.first().second else null
        val regions = geometry[picture.name]?.takeIf { it.size == picture.regions.size }
            ?: picture.regions.map(::sampleRegion)
        paintPlans = regions.mapIndexed { i, region -> buildPaintPlan(region, regions.drop(i + 1)) }
        measureOutlines()
        outlineCoverage = outlines.mapIndexed { index, path ->
            TargetCoverage((regions.getOrNull(index) ?: sampleRegion(path)).contours.flatMap { it.zipWithNext() }, 20f)
        }
        fillCoverage = paintPlans.map { plan ->
            TargetCoverage(plan.segments.map { it.from to it.to }, maxOf(11f, plan.brushWidth * .75f))
        }
        invalidate()
        changed()
    }

    fun openTrace(strokePaths: List<Path>, tracingMode: Mode) {
        cancelTouch()
        orientedLoop = -1
        lessonStrokes = strokePaths
        mode = tracingMode
        freehandDone = false
        toolPosition = null
        outlineDistance = 0f
        outline = 0f
        selected = null
        showingSymbol = true
        measureOutlines()
    }

    private fun measureOutlines() {
        lengths = outlines.map { PathMeasure(it, false).length }
        strokeDistances = lengths.runningFold(0f) { sum,length -> sum + length }
    }

    fun pick(color: Int) {
        if (!done && (freehand || outline == 1f)) {
            sound(Cue.SWATCH)
            erasing = false
            selected = color
            invalidate()
            changed()
        }
    }

    fun cancelTouch() {
        removeCallbacks(hushPencil)
        pencilSound(false)
        pointer = -1
        lastTime = -1
        lastFollowFrame = -1
        followTarget = 0f
        if (mode == Mode.FOLLOW) toolPosition = null
    }

    private fun advance(ms: Long) {
        val distance = ms * pencilUnitsPerMillisecond
        if (outline < 1f) advanceOutline(outlineDistance + distance)
        else if (selected != null && !done) {
            advanceFill(fill + ms * fillUnitsPerMillisecond)
        }
    }

    private fun advanceOutline(distance: Float) {
        outlineDistance = min(totalLength, distance)
        outline = if (totalLength > 0f) outlineDistance / totalLength else 1f
        if (outline == 1f) {
            cancelTouch()
            if (lessonStrokes == null) sound(Cue.READY)
            changed()
        }
    }

    private fun advanceFill(value: Float) {
        if (selected != null && !done) {
            val index = colors.size
            fill = value.coerceIn(0f, paintPlans[index].totalLength)
            if (fill >= paintPlans[index].totalLength - .01f) {
                val color = selected!!
                colors.add(color)
                fill = 0f
                followTarget = 0f
                lastFollowFrame = -1
                val transition = completedPaintRegion(picture.previewColors, index, color, mode == Mode.FOLLOW, done)
                selected = transition.nextColor
                if (transition.cancelTouch) cancelTouch()
                if (done) doneBounceStart = SystemClock.uptimeMillis()
                sound(if (done) Cue.FINISH else Cue.READY)
                changed()
            }
        }
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        if (lessonStrokes != null && (showingSymbol || traceComplete)) return true
        if (done) {
            if (e.actionMasked == MotionEvent.ACTION_DOWN) {
                doneBounceStart = SystemClock.uptimeMillis()
                onCompletedTap?.invoke()
                invalidate()
            }
            return true
        }
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                if (pointer >= 0) return true
                if (freehand || (!choosing && !done)) sound(Cue.TOUCH)
                if (freehand) {
                    pointer = e.getPointerId(0)
                    val x = (e.x - left) / scale
                    val y = (e.y - top) / scale
                    toolPosition = PointF(x, y)
                    lastX = e.x; lastY = e.y
                    strokes.add(Stroke(selected!!, erasing, Path().apply { moveTo(x, y) }, x, y))
                } else if (mode == Mode.FOLLOW && !choosing && !done) {
                    pointer = e.getPointerId(0)
                    lastX = e.x; lastY = e.y
                } else if (!choosing && !done) {
                    pointer = e.getPointerId(0)
                    lastTime = SystemClock.uptimeMillis()
                    pencilSound(true)
                }
            }
            MotionEvent.ACTION_MOVE -> if (freehand) {
                val i = e.findPointerIndex(pointer)
                if (i >= 0) {
                    val stroke = strokes.last()
                    val x = e.getX(i)
                    val y = e.getY(i)
                    toolPosition = PointF((x - left) / scale, (y - top) / scale)
                    if (!stroke.erase && kotlin.math.hypot(x-lastX,y-lastY)/scale >= .20f) {
                        playMovingPencil()
                        lastX = x; lastY = y
                    }
                    for (h in 0 until e.historySize) stroke.path.lineTo((e.getHistoricalX(i,h)-left)/scale, (e.getHistoricalY(i,h)-top)/scale)
                    stroke.path.lineTo((e.getX(i)-left)/scale, (e.getY(i)-top)/scale)
                    stroke.moved = true
                }
            }
            else if (mode == Mode.FOLLOW && pointer >= 0) {
                val i = e.findPointerIndex(pointer)
                if (i >= 0) {
                    for (h in 0 until e.historySize) follow(e.getHistoricalX(i,h),e.getHistoricalY(i,h))
                    follow(e.getX(i),e.getY(i))
                }
            }
            MotionEvent.ACTION_POINTER_UP -> if (pointer == e.getPointerId(e.actionIndex)) liftFinger()
            MotionEvent.ACTION_UP -> liftFinger()
            MotionEvent.ACTION_CANCEL -> { toolPosition = null; cancelTouch() }
        }
        invalidate()
        return true
    }

    private val hushPencil = Runnable { pencilSound(false) }

    private fun playMovingPencil() {
        pencilSound(true)
        removeCallbacks(hushPencil)
        postDelayed(hushPencil,160)
    }

    private fun liftFinger() {
        val strokeEnded = freehand && pointer >= 0
        if (mode == Mode.FOLLOW && lastFollowFrame >= 0) pointer = -1
        else cancelTouch()
        if (freehand) toolPosition = null
        if (strokeEnded) onFreehandStrokeEnd?.invoke()
    }

    fun finishFreehand() {
        if (!freehand || done) return
        cancelTouch()
        freehandDone = true
        toolPosition = null
        doneBounceStart = SystemClock.uptimeMillis()
        sound(Cue.FINISH)
        changed()
        invalidate()
    }

    fun hasFreehandInk(): Boolean = strokes.any { !it.erase }

    fun snapshotBitmap(): Bitmap {
        check(Looper.myLooper() == Looper.getMainLooper()) { "Capture the board on the UI thread" }
        check(width > 0 && height > 0) { "Board must be laid out before capture" }
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        capturing = true
        try {
            draw(Canvas(bitmap))
        } finally {
            capturing = false
        }
        return bitmap
    }

    private fun strokeIndex(distance: Float): Int {
        for (i in lengths.indices) if (distance < strokeDistances[i+1]) return i
        return lengths.lastIndex
    }

    // A closed digit can be entered anywhere on its rim and traced in either direction.
    private fun orientLoop(startX: Float, startY: Float, x: Float, y: Float) {
        val index = strokeIndex(maxOf(outlineDistance, followTarget))
        val start = strokeDistances[index]
        if (index == orientedLoop || maxOf(outlineDistance, followTarget) != start) return
        measure.setPath(outlines[index], false)
        if (!measure.isClosed) return
        val length = measure.length
        val count = kotlin.math.ceil(length / 2f).toInt()
        val px = (startX - left) / scale
        val py = (startY - top) / scale
        var closest = 0
        var error = Float.MAX_VALUE
        for (i in 0 until count) {
            measure.getPosTan(length * i / count, tip, null)
            val separation = kotlin.math.hypot(tip[0] - px, tip[1] - py)
            if (separation < error) { error = separation; closest = i }
        }
        if (error > followRadius) return
        val tangent = FloatArray(2)
        measure.getPosTan(length * closest / count, tip, tangent)
        val direction = if ((x - startX) * tangent[0] + (y - startY) * tangent[1] >= 0) 1 else -1
        val loop = Path()
        for (i in 0 until count) {
            val sample = (closest + direction * i + count) % count
            measure.getPosTan(length * sample / count, tip, null)
            if (i == 0) loop.moveTo(tip[0], tip[1]) else loop.lineTo(tip[0], tip[1])
        }
        loop.close()
        lessonStrokes = outlines.toMutableList().apply { set(index, loop) }
        orientedLoop = index
        measureOutlines()
    }

    private fun follow(x: Float, y: Float) {
        if (pointer < 0 || !guidesFollowing) return
        val speedScale = scale
        val travel = kotlin.math.hypot(x-lastX,y-lastY) / speedScale
        if (travel < .20f) return
        if (lessonStrokes == null) {
            val from = PaintPoint((lastX - left) / speedScale, (lastY - top) / speedScale)
            val to = PaintPoint((x - left) / speedScale, (y - top) / speedScale)
            lastX = x; lastY = y
            val tracing = outline < 1f
            val index = if (tracing) strokeIndex(outlineDistance) else colors.size
            val coverage = if (tracing) outlineCoverage[index] else fillCoverage[index]
            if (!coverage.mark(from, to)) return
            toolPosition = PointF(to.x, to.y)
            playMovingPencil()
            val progress = if (coverage.complete) 1f else coverage.progress
            if (tracing) advanceOutline(strokeDistances[index] + progress * lengths[index])
            else advanceFill(progress * paintPlans[index].totalLength)
            return
        }
        if (lessonStrokes != null && outline < 1f) orientLoop(lastX, lastY, x, y)
        lastX = x
        lastY = y
        val tracing = outline < 1f
        val route = if (tracing) null else paintPlans[colors.size]
        val drawn = if (route == null) outlineDistance else fill
        val from = maxOf(drawn,followTarget)
        val stroke = if (tracing) strokeIndex(from) else 0
        val end = route?.pocketEnd(from) ?: strokeDistances[stroke+1]
        val limit = minOf(end, from + travel * 1.65f, drawn + followLead)
        if (limit <= from) return

        if (tracing) measure.setPath(outlines[stroke],false)
        fun locate(distance: Float) {
            if (route == null) {
                // Keep the endpoint within this stroke when the next one starts elsewhere.
                measure.getPosTan(distance-strokeDistances[stroke],guidePosition,null)
                cursor.set(left+guidePosition[0]*speedScale,top+guidePosition[1]*speedScale)
            } else pointAt(distance,false,cursor)
        }

        locate(from)
        var previousX = cursor.x
        var previousY = cursor.y
        var bestError = kotlin.math.hypot(x-previousX,y-previousY)
        if (bestError > followRadius * speedScale) return
        var best = from
        var segmentStart = from
        while (segmentStart < limit) {
            val candidate = minOf(segmentStart + 2f,limit)
            locate(candidate)
            val dx = cursor.x - previousX
            val dy = cursor.y - previousY
            val squared = dx*dx + dy*dy
            if (squared > 0f) {
                val fraction = (((x-previousX)*dx + (y-previousY)*dy) / squared).coerceIn(0f,1f)
                val error = kotlin.math.hypot(x-previousX-fraction*dx,y-previousY-fraction*dy)
                if (error < bestError) {
                    bestError = error
                    best = segmentStart + (candidate-segmentStart)*fraction
                }
            }
            segmentStart = candidate
            previousX = cursor.x
            previousY = cursor.y
        }
        // Tiny inaccuracies near an endpoint should never leave the stroke unfinished.
        if (end-best < (if (lessonStrokes != null) 9f else 3f) && best > from) best = end
        if (best <= from) return
        followTarget = best
        if (lastFollowFrame < 0) lastFollowFrame = SystemClock.uptimeMillis()
        playMovingPencil()
    }

    private fun animateFollow(now: Long) {
        val dt = (now - lastFollowFrame).coerceIn(0, 50)
        lastFollowFrame = now
        val tracing = outline < 1f
        val route = if (tracing) null else paintPlans[colors.size]
        val drawn = if (route == null) outlineDistance else fill
        val pending = (followTarget - drawn).coerceAtLeast(0f)
        val speed = .24f + pending * .021f
        val next = minOf(followTarget,drawn + dt * speed)
        if (next <= drawn && followTarget > drawn) return
        if (next >= followTarget) {
            lastFollowFrame = -1
            if (pointer < 0) pencilSound(false)
        }
        if (next > drawn) {
            if (route == null) advanceOutline(next) else advanceFill(next)
        }
    }

    private fun line(color: Int, weight: Float) {
        paint.style = Paint.Style.STROKE; paint.color = color; paint.strokeWidth = weight
    }
    private fun solid(color: Int) { paint.style = Paint.Style.FILL; paint.color = color }

    private fun drawCrayon(c: Canvas, color: Int) {
        c.save()
        c.translate(tip[0], tip[1])
        c.rotate(-48f)
        solid(ink); c.drawRoundRect(7f,-5.8f,43f,5.8f,3f,3f,paint)
        solid(color); c.drawRoundRect(8f,-4.8f,42f,4.8f,2f,2f,paint)
        solid(0xffffdea9.toInt()); c.drawPath(wood,paint)
        solid(color); c.drawPath(nib,paint)
        solid(Color.WHITE); c.drawRect(13f,-4.7f,15f,4.7f,paint)
        when ((page + colors.size) % 3) {
            0 -> { // Candy stripes
                for (x in 19..36 step 7) c.drawLine(x.toFloat(),4f,x+4f,-4f,paint.apply { strokeWidth=2f })
            }
            1 -> { // Star wand
                for (x in 21..35 step 14) {
                    c.save(); c.translate(x.toFloat(),0f); c.scale(.37f,.43f)
                    c.drawPath(sparkle,paint); c.restore()
                }
                solid(0xffffce55.toInt()); c.drawCircle(42f,0f,5f,paint)
            }
            else -> { // Caterpillar pencil
                for (i in 0..3) {
                    solid(palette[(i+2)%palette.size].second)
                    c.drawCircle(19f+i*7f,0f,5.5f,paint)
                }
                solid(ink); c.drawCircle(40f,-2f,1f,paint)
            }
        }
        c.restore()
    }

    private fun drawEraser(canvas: Canvas, position: PointF) {
        canvas.save()
        canvas.translate(position.x, position.y)
        val active = pointer >= 0
        val radius = ERASER_DIAMETER / 2f
        solid(if (active) 0x3dff9bb3 else if (darkMode) 0x24f0ebf8 else 0x14302940)
        canvas.drawCircle(0f, 0f, radius, paint)
        line(if (darkMode) 0xd9121b2b.toInt() else 0xe6ffffff.toInt(), 2.6f)
        canvas.drawCircle(0f, 0f, radius, paint)
        line(if (active) if (darkMode) 0xff8da2ff.toInt() else 0xff3457e8.toInt() else boardInk, 1.6f)
        if (!active) paint.pathEffect = DashPathEffect(floatArrayOf(3.2f, 2.4f), 0f)
        canvas.drawCircle(0f, 0f, radius, paint)
        paint.pathEffect = null
        canvas.rotate(if (active) -40f else -46f)
        canvas.translate(radius * .55f, 0f)
        solid(ink)
        canvas.drawRoundRect(-1f, -7.8f, 29f, 7.8f, 4.4f, 4.4f, paint)
        solid(0xffff9bb3.toInt())
        canvas.drawRoundRect(.6f, -6.2f, 12.4f, 6.2f, 3.2f, 3.2f, paint)
        solid(0xffffd6e0.toInt())
        canvas.drawRoundRect(2.2f, -4.6f, 10.4f, -2f, 1.3f, 1.3f, paint)
        solid(Color.WHITE)
        canvas.drawRect(11.4f, -6.2f, 14f, 6.2f, paint)
        solid(0xff63bef7.toInt())
        canvas.drawRoundRect(13.6f, -6.2f, 27.4f, 6.2f, 3f, 3f, paint)
        solid(0xffaee0ff.toInt())
        canvas.drawRoundRect(15.5f, -4.5f, 25.1f, -2.1f, 1.2f, 1.2f, paint)
        canvas.save()
        canvas.translate(20.6f, 1.4f)
        canvas.scale(.32f, .32f)
        solid(Color.WHITE)
        canvas.drawPath(sparkle, paint)
        canvas.restore()
        canvas.restore()
    }

    private fun completionTransform(canvas: Canvas) {
        if (capturing) return
        val elapsed = SystemClock.uptimeMillis() - doneBounceStart
        if (doneBounceStart < 0 || elapsed >= 420) return
        val progress = elapsed / 420f
        val pop = 1f + (if (freehand) .08f else .1f) *
            kotlin.math.sin(Math.PI * progress).toFloat() * kotlin.math.exp(-progress * 1.4f)
        val wiggle = (if (freehand) .045f else .055f) *
            kotlin.math.sin(progress * Math.PI * 3).toFloat() * (1f - progress)
        canvas.translate(160f, 150f)
        canvas.rotate(Math.toDegrees(wiggle.toDouble()).toFloat())
        canvas.scale(pop, pop)
        canvas.translate(-160f, -150f)
        postInvalidateOnAnimation()
    }

    private fun drawSparkles(canvas: Canvas) {
        for (i in 0..3) {
            canvas.save()
            canvas.translate(if (i < 2) 45f + i*14 else 260f + (i-2)*14,
                when (i) { 0 -> 105f; 1 -> 86f; 2 -> 175f; else -> 193f })
            val size = if (i % 2 == 0) 1.15f else .55f
            canvas.scale(size, size)
            solid(palette[(page+i)%palette.size].second)
            canvas.drawPath(sparkle, paint)
            canvas.restore()
        }
    }

    private fun paintRegion(c: Canvas, index: Int) {
        val plan = paintPlans[index]
        c.save()
        c.clipPath(picture.regions[index])
        line(selected!!, plan.brushWidth)
        if (mode == Mode.FOLLOW) {
            paint.strokeWidth = fillCoverage[index].radius * 2f
            drawCoverage(c, fillCoverage[index])
            c.restore()
            return
        }
        val painted = Path()
        var pathOpen = false
        for (segment in plan.segments) {
            if (segment.cumStart >= fill) break
            val fraction = ((fill - segment.cumStart) / segment.length).coerceIn(0f, 1f)
            if (!segment.connectedFromPrev || !pathOpen) {
                if (pathOpen) c.drawPath(painted, paint)
                painted.reset()
                painted.moveTo(segment.from.x, segment.from.y)
                pathOpen = true
            }
            painted.lineTo(segment.from.x + (segment.to.x - segment.from.x) * fraction,
                segment.from.y + (segment.to.y - segment.from.y) * fraction)
            if (fraction < 1f) break
        }
        if (pathOpen) c.drawPath(painted, paint)
        val point = plan.sample(fill)
        tip[0] = point.x
        tip[1] = point.y
        solid(selected!!)
        c.drawCircle(point.x, point.y, plan.brushWidth / 2f, paint)
        c.restore()
    }

    fun guidePoint(t: Float, out: PointF) {
        if (done || choosing) {
            out.set(width / 2f, height / 2f)
            return
        }
        if (guidesFollowing && lessonStrokes == null) {
            val coverage = if (outline < 1f) outlineCoverage[strokeIndex(outlineDistance)] else fillCoverage[colors.size]
            coverage.guide?.let { out.set(left + it.x * scale, top + it.y * scale) }
            return
        }
        val tracing = freehand || outline < 1f
        val progress = if (guidesFollowing) {
            val lead = 16f + 9f * t
            if (tracing) {
                val drawn = outlineDistance
                minOf(strokeDistances[strokeIndex(drawn)+1] - .001f, drawn + lead) / totalLength
            } else {
                val route = paintPlans[colors.size]
                minOf(route.pocketEnd(fill) - .001f, fill + lead)
            }
        } else if (tracing) {
            (if (freehand) 0f else outline) + .09f*t
        } else minOf(paintPlans[colors.size].pocketEnd(fill), fill + 42f * t)
        pointAt(progress,tracing,out)
    }

    private fun pointAt(value: Float, tracing: Boolean, out: PointF) {
        if (tracing) {
            val distance = value.coerceIn(0f,1f)*totalLength
            val index = strokeIndex(distance)
            measure.setPath(outlines[index],false)
            measure.getPosTan(distance-strokeDistances[index],guidePosition,null)
            out.set(left+guidePosition[0]*scale,top+guidePosition[1]*scale)
        } else if (!done) {
            val point = paintPlans[colors.size].sample(value)
            out.set(left + point.x * scale, top + point.y * scale)
        }
    }
    private val guidePosition = FloatArray(2)

    private fun drawOutlineProgress(canvas: Canvas, color: Int, weight: Float) {
        line(color, weight)
        val distance = outlineDistance
        outlines.forEachIndexed { i, path ->
            val remaining = distance - strokeDistances[i]
            if (outline == 1f || distance >= strokeDistances[i+1]) {
                canvas.drawPath(path, paint)
            } else if (lessonStrokes == null && mode == Mode.FOLLOW) {
                drawCoverage(canvas, outlineCoverage[i])
            } else if (remaining > 0f || (remaining == 0f && (lessonStrokes != null || mode == Mode.FOLLOW))) {
                measure.setPath(path, false)
                measure.getPosTan(remaining, tip, null)
                segment.reset()
                if (measure.getSegment(0f, remaining, segment, true)) canvas.drawPath(segment, paint)
            }
        }
    }

    private fun drawCoverage(canvas: Canvas, coverage: TargetCoverage) {
        val covered = Path()
        for (cell in coverage.cells) {
            if (!cell.covered) continue
            covered.moveTo(cell.from.x, cell.from.y)
            covered.lineTo(cell.to.x, cell.to.y)
        }
        canvas.drawPath(covered, paint)
    }

    private fun drawLessonTrace(canvas: Canvas) {
        if (showingSymbol) {
            line(lessonInk, 15f)
            outlines.forEach { canvas.drawPath(it, paint) }
            return
        }
        line(if (darkMode) 0xff8291a6.toInt() else 0xff7d899a.toInt(), 4f)
        paint.pathEffect = dotted
        outlines.forEach { canvas.drawPath(it, paint) }
        paint.pathEffect = null
        drawOutlineProgress(canvas, lessonInk, 12f)
        val elapsed = SystemClock.uptimeMillis() - symbolFadeStart
        if (!capturing && elapsed < 180) {
            line(lessonInk, 15f)
            paint.alpha = ((1f - elapsed / 180f) * 255).toInt()
            outlines.forEach { canvas.drawPath(it, paint) }
            paint.alpha = 255
            postInvalidateOnAnimation()
        }
        if (!capturing && !traceComplete) drawCrayon(canvas, lessonInk)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (!capturing && lastFollowFrame >= 0) animateFollow(SystemClock.uptimeMillis())
        if (!capturing && lastTime >= 0) {
            val now = SystemClock.uptimeMillis()
            val dt = (now - lastTime).coerceIn(0, 80)
            lastTime = now
            advance(dt)
        }
        canvas.save()
        canvas.translate(left, top)
        canvas.scale(scale, scale)
        if (lessonStrokes != null) {
            drawLessonTrace(canvas)
            canvas.restore()
            if (lastTime >= 0 || lastFollowFrame >= 0) postInvalidateOnAnimation()
            return
        }
        if (done) {
            completionTransform(canvas)
            drawSparkles(canvas)
        }
        if (done && !freehand) {
            picture.drawIllustration(canvas, paint, colors, darkMode)
            canvas.restore()
            return
        }
        picture.regions.forEachIndexed { i, path ->
            solid(if (i < colors.size) colors[i]
                else if (!freehand && outline == 1f && i == colors.size) {
                    if (darkMode) 0xff35455d.toInt() else 0xfffff1d6.toInt()
                } else if (darkMode) 0xff263348.toInt() else Color.WHITE)
            canvas.drawPath(path, paint)
            if (!freehand && i == colors.size && fill > 0f) {
                paintRegion(canvas,i)
            }
        }
        if (freehand || outline == 1f) {
            canvas.save()
            if (!freehand) {
                for (i in colors.size until picture.regions.size) canvas.clipOutPath(picture.regions[i])
            }
            picture.drawMarks(canvas,paint)
            canvas.restore()
        }
        line(if (darkMode) 0xff8291a6.toInt() else 0xff7d899a.toInt(), 2.6f)
        if (!freehand) paint.pathEffect = dotted
        picture.outlines.forEach { canvas.drawPath(it, paint) }
        paint.pathEffect = null
        if (freehand) {
            val layer = canvas.saveLayer(null,null)
            strokes.forEach {
                line(it.color, if (it.erase) ERASER_DIAMETER else 5.5f)
                paint.xfermode = if (it.erase) clearInk else null
                if (it.moved) canvas.drawPath(it.path, paint)
                else canvas.drawPoint(it.x, it.y, paint)
            }
            paint.xfermode = null
            canvas.restoreToCount(layer)
            if (!done && !capturing) toolPosition?.let {
                if (erasing) drawEraser(canvas, it) else {
                    tip[0] = it.x
                    tip[1] = it.y
                    drawCrayon(canvas, selected ?: picture.swatches.first().second)
                }
            }
        } else {
            drawOutlineProgress(canvas, boardInk, 4.8f)
        }
        if (!freehand && !capturing) {
            if (outline < 1f || selected != null) {
                if (outline == 0f) {
                    measure.setPath(picture.outlines.first(),false)
                    measure.getPosTan(0f,tip,null)
                } else if (outline == 1f && fill == 0f) {
                    val start = paintPlans[colors.size].sample(0f)
                    tip[0] = start.x
                    tip[1] = start.y
                }
                if (mode == Mode.FOLLOW) {
                    val coverage = if (outline < 1f) outlineCoverage[strokeIndex(outlineDistance)] else fillCoverage[colors.size]
                    val point = toolPosition?.let { PaintPoint(it.x, it.y) } ?: coverage.guide
                    if (point != null) { tip[0] = point.x; tip[1] = point.y }
                }
                drawCrayon(canvas,selected ?: picture.swatches.first().second)
            }
        }
        canvas.restore()
        if (lastTime >= 0 || lastFollowFrame >= 0) postInvalidateOnAnimation()
    }
}
