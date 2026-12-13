package family.littlecolors

import kotlin.math.ceil
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

internal data class PaintPoint(val x: Float, val y: Float)
internal class TargetCoverage(segments: List<Pair<PaintPoint, PaintPoint>>, val radius: Float) {
    data class Cell(val from: PaintPoint, val to: PaintPoint, val length: Float, var covered: Boolean = false)
    val cells = segments.flatMap { (from, to) ->
        val length = hypot(to.x - from.x, to.y - from.y)
        val count = ceil(length / 4f).toInt().coerceAtLeast(1)
        fun point(t: Float) = PaintPoint(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t)
        List(count) { Cell(point(it.toFloat() / count), point((it + 1f) / count), max(length, .001f) / count) }
    }
    private val totalLength = cells.sumOf { it.length.toDouble() }.toFloat()
    private var coveredLength = 0f
    val progress get() = if (totalLength > 0f) coveredLength / totalLength else 0f
    val complete get() = progress >= .9f
    val guide get() = cells.firstOrNull { !it.covered }?.from

    fun mark(from: PaintPoint, to: PaintPoint): Boolean {
        val dx = to.x - from.x; val dy = to.y - from.y
        val squared = dx * dx + dy * dy
        if (squared < .04f) return false
        var changed = false
        for (cell in cells) {
            if (cell.covered) continue
            val x = (cell.from.x + cell.to.x) / 2f; val y = (cell.from.y + cell.to.y) / 2f
            val t = (((x - from.x) * dx + (y - from.y) * dy) / squared).coerceIn(0f, 1f)
            if (hypot(x - from.x - t * dx, y - from.y - t * dy) > radius) continue
            cell.covered = true
            coveredLength += cell.length
            changed = true
        }
        return changed
    }
}

internal data class PaintInterval(val left: Float, val right: Float)

/** Samples the normalized artwork commands using the same curve subdivision as the web. */
internal fun parsePaintGeometry(data: String): PaintGeometry {
    val tokens = data.trim().split(Regex("\\s+")).iterator()
    fun number() = tokens.next().toFloat()
    fun point() = PaintPoint(number(), number())
    val contours = mutableListOf<List<PaintPoint>>()
    var points = mutableListOf<PaintPoint>()
    var current = PaintPoint(0f, 0f)
    var start = current
    fun flush(close: Boolean) {
        if (points.isNotEmpty()) {
            if (close && points.first() != points.last()) points.add(points.first())
            contours.add(points)
            points = mutableListOf()
        }
    }
    while (tokens.hasNext()) {
        when (val command = tokens.next()) {
            "M" -> {
                flush(false)
                current = point()
                start = current
                points.add(current)
            }
            "L" -> {
                if (points.isEmpty()) points.add(current)
                current = point()
                points.add(current)
            }
            "Q" -> {
                val a = current
                val b = point()
                val c = point()
                val count = ceil((separation(a, b) + separation(b, c)) / 3f).toInt().coerceIn(6, 48)
                for (i in 1..count) {
                    val t = i.toFloat() / count
                    val u = 1f - t
                    points.add(PaintPoint(u*u*a.x + 2f*u*t*b.x + t*t*c.x, u*u*a.y + 2f*u*t*b.y + t*t*c.y))
                }
                current = c
            }
            "C" -> {
                val a = current
                val b = point()
                val c = point()
                val d = point()
                val count = ceil((separation(a, b) + separation(b, c) + separation(c, d)) / 3f).toInt().coerceIn(8, 64)
                for (i in 1..count) {
                    val t = i.toFloat() / count
                    val u = 1f - t
                    points.add(PaintPoint(
                        u*u*u*a.x + 3f*u*u*t*b.x + 3f*u*t*t*c.x + t*t*t*d.x,
                        u*u*u*a.y + 3f*u*u*t*b.y + 3f*u*t*t*c.y + t*t*t*d.y
                    ))
                }
                current = d
            }
            "Z" -> { flush(true); current = start }
            else -> error("Unknown artwork command $command")
        }
    }
    flush(false)
    return PaintGeometry(contours)
}

internal data class PaintGeometry(val contours: List<List<PaintPoint>>) {
    val points = contours.flatten()
    val left = points.minOfOrNull { it.x } ?: 0f
    val right = points.maxOfOrNull { it.x } ?: 0f
    val top = points.minOfOrNull { it.y } ?: 0f
    val bottom = points.maxOfOrNull { it.y } ?: 0f
    fun skew(tilt: Float) = PaintGeometry(contours.map { row -> row.map { PaintPoint(it.x, it.y + tilt * it.x) } })

    fun intervals(y: Float): List<PaintInterval> {
        val xs = mutableListOf<Float>()
        contours.forEach { points ->
            points.zipWithNext().forEach { (a, b) ->
                if ((a.y <= y && b.y > y) || (b.y <= y && a.y > y))
                    xs.add(a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x))
            }
        }
        xs.sort()
        return xs.chunked(2).mapNotNull {
            if (it.size == 2 && it[1] - it[0] > .0001f) PaintInterval(it[0], it[1]) else null
        }
    }

    fun contains(point: PaintPoint): Boolean {
        if (point.x < left - .001f || point.x > right + .001f ||
            point.y < top - .001f || point.y > bottom + .001f) return false
        var inside = false
        contours.forEach { points ->
            for (i in 0 until points.lastIndex) {
                val a = points[i]
                val b = points[i + 1]
                if ((a.y > point.y) != (b.y > point.y)) {
                    val intersection = a.x + (point.y - a.y) * (b.x - a.x) / (b.y - a.y)
                    if (point.x < intersection) inside = !inside
                }
            }
        }
        return inside
    }
}

internal data class PaintSegment(
    val from: PaintPoint, val to: PaintPoint, val length: Float,
    val cumStart: Float, val cumEnd: Float, val brushWidth: Float,
    val connectedFromPrev: Boolean, val pocketIndex: Int
)

internal data class PaintFillPlan(
    val segments: List<PaintSegment>, val pocketEnds: List<Float>,
    val totalLength: Float, val brushWidth: Float
) {
    fun sample(distance: Float): PaintPoint {
        if (distance <= 0f) return segments.first().from
        if (distance >= totalLength) return segments.last().to
        var lo = 0
        var hi = segments.lastIndex
        while (lo < hi) {
            val mid = (lo + hi) / 2
            if (segments[mid].cumEnd < distance) lo = mid + 1 else hi = mid
        }
        val segment = segments[lo]
        return interpolate(segment.from, segment.to, ((distance - segment.cumStart) / segment.length).coerceIn(0f, 1f))
    }

    fun pocketEnd(distance: Float) = pocketEnds.firstOrNull { distance < it - .0001f } ?: totalLength
}

internal fun shouldAutoContinueColor(colors: List<Int>, completedIndex: Int): Boolean =
    completedIndex >= 0 && completedIndex + 1 < colors.size && colors[completedIndex] == colors[completedIndex + 1]

internal data class PaintRegionTransition(val nextColor: Int?, val cancelTouch: Boolean)

internal fun completedPaintRegion(
    recommendedColors: List<Int>, completedIndex: Int, actualColor: Int, following: Boolean, done: Boolean
): PaintRegionTransition {
    val continues = !done && shouldAutoContinueColor(recommendedColors, completedIndex)
    return PaintRegionTransition(if (continues) actualColor else null, !continues || following)
}

private fun interpolate(a: PaintPoint, b: PaintPoint, t: Float) =
    PaintPoint(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)

private fun separation(a: PaintPoint, b: PaintPoint) = hypot(b.x - a.x, b.y - a.y)

internal fun subtractPaintIntervals(base: List<PaintInterval>, cuts: List<PaintInterval>): List<PaintInterval> {
    var current = base
    cuts.filter { it.right > it.left }.forEach { cut ->
        current = current.flatMap { span ->
            if (cut.right <= span.left || cut.left >= span.right) listOf(span)
            else buildList {
                if (cut.left > span.left) add(PaintInterval(span.left, cut.left))
                if (cut.right < span.right) add(PaintInterval(cut.right, span.right))
            }
        }
    }
    return current
}

/** Same even-odd, occlusion-aware pocket planner as the pinned web implementation. */
internal fun buildPaintPlan(region: PaintGeometry, occluders: List<PaintGeometry> = emptyList(), tilt: Float = .28f): PaintFillPlan {
    val skewed = region.skew(-tilt)
    val upper = occluders.map { it.skew(-tilt) }
    val height = max(.001f, skewed.bottom - skewed.top)
    val rowCount = max(3, ceil(height / 10.5f).toInt())
    val step = height / rowCount
    val brushWidth = max(11f, step * 1.75f)
    data class Span(val row: Int, val y: Float, val left: Float, val right: Float)
    class Pocket(val spans: MutableList<Span>)
    val pockets = mutableListOf<Pocket>()
    var active = emptyList<Pocket>()
    fun board(x: Float, y: Float) = PaintPoint(x, y + x * tilt)
    repeat(rowCount) { row ->
        val y = skewed.top + (row + .5f) * step
        val cuts = upper.flatMap { occ ->
            occ.intervals(y).map { span ->
                val shrink = min(1.2f, (span.right - span.left) * .15f)
                PaintInterval(span.left + shrink, span.right - shrink)
            }
        }
        val spans = subtractPaintIntervals(skewed.intervals(y), cuts).mapNotNull { span ->
            val width = span.right - span.left
            if (width < 1.2f) null else {
                val inset = min(2.2f, width * .25f)
                Span(row, y, span.left + inset, span.right - inset)
            }
        }
        val next = mutableListOf<Pocket>()
        val used = mutableSetOf<Pocket>()
        spans.forEach { span ->
            var best: Pocket? = null
            var bestOverlap = 0f
            active.forEach { pocket ->
                val last = pocket.spans.last()
                if (pocket !in used && last.row == row - 1) {
                    val overlap = min(span.right, last.right) - max(span.left, last.left)
                    val midpoint = board((max(span.left, last.left) + min(span.right, last.right)) / 2f, (span.y + last.y) / 2f)
                    if (overlap > -2f && overlap >= bestOverlap && region.contains(midpoint)) {
                        bestOverlap = overlap
                        best = pocket
                    }
                }
            }
            val pocket = best
            if (pocket != null) {
                used.add(pocket)
                pocket.spans.add(span)
                next.add(pocket)
            } else {
                val created = Pocket(mutableListOf(span))
                pockets.add(created)
                next.add(created)
            }
        }
        active = next
    }
    pockets.sortWith(compareBy({ it.spans.first().row }, { it.spans.first().left }))
    val segments = mutableListOf<PaintSegment>()
    val ends = mutableListOf<Float>()
    var cumulative = 0f
    fun push(from: PaintPoint, to: PaintPoint, connected: Boolean, pocket: Int) {
        val length = max(.5f, separation(from, to))
        segments.add(PaintSegment(from, to, length, cumulative, cumulative + length, brushWidth, connected, pocket))
        cumulative += length
    }
    pockets.forEachIndexed { index, pocket ->
        var previous: PaintPoint? = null
        pocket.spans.forEachIndexed { row, span ->
            val start = board(if (row % 2 == 0) span.left else span.right, span.y)
            val end = board(if (row % 2 == 0) span.right else span.left, span.y)
            val prev = previous
            val connected = prev != null && separation(prev, start) <= step * 2.4f &&
                listOf(.3f, .5f, .7f).all { t ->
                    val point = interpolate(prev, start, t)
                    region.contains(point) && occluders.none { it.contains(point) }
                }
            if (connected) push(requireNotNull(prev), start, true, index)
            push(start, end, connected, index)
            previous = end
        }
        ends.add(cumulative)
    }
    if (segments.isEmpty()) {
        val y = skewed.top + height * .5f
        val span = skewed.intervals(y).firstOrNull()
        val point = if (span != null) board((span.left + span.right) * .5f, y)
            else PaintPoint((region.left + region.right) * .5f, (region.top + region.bottom) * .5f)
        push(point, PaintPoint(point.x + .5f, point.y), false, 0)
        ends.add(cumulative)
    }
    return PaintFillPlan(segments, ends, max(.5f, cumulative), brushWidth)
}
