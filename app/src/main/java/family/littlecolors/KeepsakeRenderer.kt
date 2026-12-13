package family.littlecolors

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface

internal object KeepsakeRenderer {
    fun render(source: Bitmap, item: GalleryItem): Bitmap {
        require(!source.isRecycled && source.width > 0 && source.height > 0)
        val output = Bitmap.createBitmap(1080, 960, Bitmap.Config.ARGB_8888)
        try {
            val canvas = Canvas(output)
            val theme = StudioTheme(item.darkMode)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            canvas.drawColor(theme.background)
            for ((x, y, color) in listOf(
                Triple(160f, 140f, theme.gold), Triple(920f, 180f, 0xff58bcf2.toInt()),
                Triple(880f, 820f, 0xfffa7481.toInt())
            )) {
                val glow = (color and 0x00ffffff) or 0x28000000
                paint.shader = RadialGradient(x, y, 340f, glow, Color.TRANSPARENT, Shader.TileMode.CLAMP)
                canvas.drawRect(0f, 0f, 1080f, 960f, paint)
            }
            paint.shader = null
            paint.color = theme.paper
            val card = RectF(36f, 36f, 1044f, 924f)
            canvas.drawRoundRect(card, 40f, 40f, paint)
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 4f
            paint.color = theme.border
            canvas.drawRoundRect(card, 40f, 40f, paint)
            paint.style = Paint.Style.FILL
            val art = RectF(60f, 60f, 1020f, 788f)
            paint.color = theme.canvas
            canvas.drawRoundRect(art, 28f, 28f, paint)
            canvas.save()
            val clip = android.graphics.Path().apply { addRoundRect(art, 28f, 28f, android.graphics.Path.Direction.CW) }
            canvas.clipPath(clip)
            val scale = minOf((art.width() - 24f) / source.width, (art.height() - 24f) / source.height)
            val width = source.width * scale
            val height = source.height * scale
            val target = RectF(
                art.centerX() - width / 2f, art.centerY() - height / 2f,
                art.centerX() + width / 2f, art.centerY() + height / 2f
            )
            canvas.drawBitmap(source, null, target, paint)
            canvas.restore()
            paint.color = theme.border
            paint.strokeWidth = 2f
            canvas.drawLine(68f, 804f, 1012f, 804f, paint)
            listOf(0xfffa7481, 0xffffbf46, 0xff58ca94, 0xff58bcf2).forEachIndexed { index, color ->
                paint.color = color.toInt()
                canvas.drawCircle(83f + (index % 2) * 14, 852f + (index / 2) * 14, 6f, paint)
            }
            fun text(value: String, x: Float, y: Float, size: Float, color: Int, maxWidth: Float, right: Boolean = false) {
                paint.textSize = size
                paint.typeface = Typeface.create("sans-serif-rounded", Typeface.BOLD)
                paint.color = color
                paint.textAlign = if (right) Paint.Align.RIGHT else Paint.Align.LEFT
                var label = value
                while (label.length > 1 && paint.measureText(label) > maxWidth) label = label.dropLast(1)
                if (label != value) {
                    label = label.dropLast(1) + "…"
                }
                canvas.drawText(label, x, y, paint)
            }
            text(item.title, 122f, 862f, 32f, theme.ink, 510f)
            text(item.modeLabel, 122f, 890f, 20f, theme.purple, 510f)
            text("Little Colors", 1006f, 861f, 21f, theme.ink, 325f, true)
            text(item.timestampLabel, 1006f, 889f, 18f, theme.muted, 325f, true)
            return output
        } catch (failure: Throwable) {
            output.recycle()
            throw failure
        }
    }
}
