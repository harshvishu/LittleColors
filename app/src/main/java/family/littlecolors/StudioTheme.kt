package family.littlecolors

import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RadialGradient
import android.graphics.Shader
import android.graphics.drawable.Drawable

internal data class StudioTheme(val dark: Boolean) {
    val background = if (dark) 0xff1b1726.toInt() else 0xfff4eefb.toInt()
    val paper = if (dark) 0xff252035.toInt() else 0xfffffdf8.toInt()
    val canvas = if (dark) 0xff2b253c.toInt() else 0xfffffdf8.toInt()
    val well = if (dark) 0xff1f1a2e.toInt() else 0xfff7f2fc.toInt()
    val border = if (dark) 0xff3f3758.toInt() else 0xffdfd4ec.toInt()
    val ink = if (dark) 0xfff0ebf8.toInt() else 0xff302940.toInt()
    val muted = if (dark) 0xffb5adc5.toInt() else 0xff726a7e.toInt()
    val purple = if (dark) 0xff7d66ba.toInt() else 0xff655099.toInt()
    val soft = if (dark) 0xff332c47.toInt() else 0xffece2fa.toInt()
    val gold = if (dark) 0xffffcf66.toInt() else 0xffffbf46.toInt()
}

internal class StudioBackground(private val dark: Boolean) : Drawable() {
    private val pen = Paint(Paint.ANTI_ALIAS_FLAG)
    override fun draw(canvas: Canvas) {
        canvas.drawColor(StudioTheme(dark).background)
        val width=bounds.width().toFloat()
        val height=bounds.height().toFloat()
        val radius=minOf(width,height)*.65f
        if(radius<=0f) return
        val glows=if(dark) listOf(0x287d66ba,0x1f4880b2,0x1aa85c80,0x1a449476)
            else listOf(0x29ffbf46,0x2658bcf2,0x24fa7481,0x2458ca94)
        val centers=listOf(.14f to .16f,.88f to .18f,.82f to .86f,.18f to .84f)
        centers.forEachIndexed { index,(x,y) ->
            pen.shader=RadialGradient(width*x,height*y,radius,glows[index],0,Shader.TileMode.CLAMP)
            canvas.drawRect(bounds,pen)
        }
        pen.shader=null
    }
    override fun setAlpha(alpha: Int) { pen.alpha=alpha }
    override fun setColorFilter(filter: ColorFilter?) { pen.colorFilter=filter }
    @Deprecated("Drawable opacity is not used") override fun getOpacity() = PixelFormat.OPAQUE
}
