package family.littlecolors

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.os.SystemClock
import android.view.View
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

internal class Confetti(context: Context) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val path = Path()
    private var particles = emptyList<ConfettiParticle>()
    private var started = 0L
    private var lastFrame = 0L
    private var finale = false
    private var boundsWidth = 0
    private var boundsHeight = 0

    init { importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO }

    fun burst(big: Boolean) {
        finale = big
        particles = emptyList()
        started = SystemClock.uptimeMillis()
        lastFrame = started
        invalidate()
    }

    override fun onTouchEvent(event: android.view.MotionEvent): Boolean = false

    override fun onDraw(canvas: Canvas) {
        if (started == 0L) return
        val now = SystemClock.uptimeMillis()
        val elapsed = now - started
        if (elapsed >= if (finale) 3300L else 1300L) {
            started = 0L
            particles = emptyList()
            return
        }

        val density = resources.displayMetrics.density
        if (particles.isEmpty() || width != boundsWidth || height != boundsHeight) {
            boundsWidth = width
            boundsHeight = height
            particles = birthdayParticles(width / density, height / density, finale)
        }
        val dt = ((now - lastFrame) / 1000.0).coerceIn(0.001, 0.05)
        lastFrame = now
        canvas.save()
        canvas.scale(density, density)
        for (p in particles) {
            val localMs = elapsed - p.delayMs
            if (localMs < 0 || localMs > p.lifeMs) continue
            val progress = localMs / p.lifeMs
            val drag = p.drag.pow(dt * 60)
            p.vx *= drag
            p.vy = p.vy * drag + p.gravity * dt
            p.x += (p.vx + sin(p.flutterPhase + localMs / 1000 * p.flutterSpeed) * p.flutterAmp) * dt
            p.y += p.vy * dt
            p.rotation += p.vRot * dt
            val fadeIn = min(1.0, localMs / 70)
            val fadeOut = if (progress > 0.72) max(0.0, 1 - (progress - 0.72) / 0.28) else 1.0
            paint.color = p.color
            paint.alpha = (255 * fadeIn * fadeOut).roundToInt().coerceIn(0, 255)
            val tilt = 0.45 + 0.55 * abs(cos(p.flutterPhase + localMs / 1000 * p.flutterSpeed * 1.3))
            canvas.save()
            canvas.translate(p.x.toFloat(), p.y.toFloat())
            canvas.rotate(Math.toDegrees(p.rotation).toFloat())
            canvas.scale(1f, tilt.toFloat())
            drawParticle(canvas, p)
            canvas.restore()
        }
        canvas.restore()
        postInvalidateOnAnimation()
    }

    private fun drawParticle(canvas: Canvas, p: ConfettiParticle) {
        val s = p.size.toFloat()
        when (p.shape) {
            0 -> canvas.drawRect(-s * .55f, -s * .35f, s * .55f, s * .35f, paint)
            1 -> canvas.drawRect(-s * .25f, -s * .9f, s * .25f, s * .9f, paint)
            2 -> {
                path.reset()
                for (i in 0 until 10) {
                    val r = s * .78f * if (i % 2 == 0) 1f else .46f
                    val a = i * PI / 5 - PI / 2
                    if (i == 0) path.moveTo((cos(a) * r).toFloat(), (sin(a) * r).toFloat())
                    else path.lineTo((cos(a) * r).toFloat(), (sin(a) * r).toFloat())
                }
                path.close()
                canvas.drawPath(path, paint)
            }
            3 -> canvas.drawCircle(0f, 0f, s * .48f, paint)
            else -> {
                val r = s * .65f
                path.reset()
                path.moveTo(0f, -r)
                path.lineTo(r * .9f, r * .75f)
                path.lineTo(-r * .9f, r * .75f)
                path.close()
                canvas.drawPath(path, paint)
            }
        }
    }
}

internal data class ConfettiParticle(
    var x: Double, var y: Double, var vx: Double, var vy: Double,
    val gravity: Double, val drag: Double, val size: Double, val color: Int, val shape: Int,
    var rotation: Double, val vRot: Double, val flutterPhase: Double,
    val flutterSpeed: Double, val flutterAmp: Double, val delayMs: Double, val lifeMs: Double
)

internal fun birthdayParticles(width: Float, height: Float, finale: Boolean): List<ConfettiParticle> {
    val w = width.toDouble()
    val h = height.toDouble()
    val colors = intArrayOf(
        0xffff5d8f.toInt(), 0xffffbe0b.toInt(), 0xff38b000.toInt(),
        0xff00bbf9.toInt(), 0xff9b5de5.toInt(), 0xffff8500.toInt(),
        0xfff15bb5.toInt(), 0xff00f5d4.toInt()
    )
    var seed = if (finale) 1337L else 421L
    fun rand(): Double {
        seed = seed * 16807 % 2147483647
        return (seed - 1).toDouble() / 2147483646
    }
    val particles = ArrayList<ConfettiParticle>()
    val centers = if (finale) listOf(
        listOf(.22, .34, 0.0, 32.0), listOf(.78, .32, 90.0, 32.0),
        listOf(.5, .28, 180.0, 38.0), listOf(.16, .62, 260.0, 22.0),
        listOf(.84, .62, 320.0, 22.0)
    ) else listOf(listOf(.32, .38, 0.0, 16.0), listOf(.68, .38, 60.0, 16.0))
    for (center in centers) {
        val count = center[3].toInt()
        for (i in 0 until count) {
            val angle = 2 * PI * i / count + (rand() - .5) * .32
            val speed = (if (finale) 280 else 180) + rand() * (if (finale) 440 else 220)
            particles.add(ConfettiParticle(
                center[0] * w + (rand() - .5) * 14,
                center[1] * h + (rand() - .5) * 14,
                cos(angle) * speed, sin(angle) * speed - (if (finale) 170 else 100),
                460 + rand() * 200, .965 + rand() * .015,
                (if (finale) 6.0 else 5.0) + rand() * (if (finale) 7.0 else 4.5),
                colors[(rand() * colors.size).toInt()], (rand() * 5).toInt(),
                rand() * PI * 2, (rand() - .5) * 11, rand() * PI * 2,
                5 + rand() * 5, 24 + rand() * 32,
                center[2] + rand() * 60, (if (finale) 2600 else 1050) + rand() * (if (finale) 700 else 250)
            ))
        }
    }
    val showerCount = if (finale) 95 else 22
    for (i in 0 until showerCount) {
        val x = (i.toDouble() / showerCount + (rand() - .5) / showerCount) * w
        particles.add(ConfettiParticle(
            max(8.0, min(w - 8.0, x)), -14 - rand() * h * .25,
            (rand() - .5) * 75, 140 + rand() * 240,
            190 + rand() * 140, .992, 6 + rand() * 7,
            colors[(rand() * colors.size).toInt()], (rand() * 5).toInt(),
            rand() * PI * 2, (rand() - .5) * 8, rand() * PI * 2,
            4 + rand() * 5, 38 + rand() * 44,
            rand() * (if (finale) 650 else 180),
            (if (finale) 2600 else 1000) + rand() * (if (finale) 800 else 300)
        ))
    }
    return particles
}
