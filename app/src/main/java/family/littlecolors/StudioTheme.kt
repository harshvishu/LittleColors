package family.littlecolors

import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.PixelFormat
import android.graphics.drawable.Drawable

internal object StudioMetrics {
    const val CONTROL_TARGET_DP = 48
    const val CONTROL_RADIUS_DP = 16
    const val SURFACE_RADIUS_DP = 24
    const val ITEM_GAP_DP = 4
}

internal data class StudioTheme(val dark: Boolean) {
    val background = if (dark) 0xff121b2b.toInt() else 0xfff6f5ef.toInt()
    val paper = if (dark) 0xff1d2a3d.toInt() else 0xfffffefa.toInt()
    val canvas = if (dark) 0xff263348.toInt() else 0xfffffefa.toInt()
    val well = if (dark) 0xff202c3e.toInt() else 0xffeef1f4.toInt()
    val border = if (dark) 0xff3b4a60.toInt() else 0xffd9e0e8.toInt()
    val ink = if (dark) 0xfff3f5f7.toInt() else 0xff18243a.toInt()
    val primaryInk = if (dark) 0xff121b2b.toInt() else android.graphics.Color.WHITE
    val muted = if (dark) 0xffc0c9d5.toInt() else 0xff536176.toInt()
    val accent = if (dark) 0xff8da2ff.toInt() else 0xff3457e8.toInt()
    val accentDeep = if (dark) 0xff4058bd.toInt() else 0xff203bb7.toInt()
    val soft = if (dark) 0xff2b3a56.toInt() else 0xffe7ecff.toInt()
    val gold = if (dark) 0xffffd36f.toInt() else 0xffffc857.toInt()
}

internal class StudioBackground(private val dark: Boolean) : Drawable() {
    override fun draw(canvas: Canvas) {
        canvas.drawColor(StudioTheme(dark).background)
    }
    override fun setAlpha(alpha: Int) = Unit
    override fun setColorFilter(filter: ColorFilter?) = Unit
    @Deprecated("Drawable opacity is not used") override fun getOpacity() = PixelFormat.OPAQUE
}
