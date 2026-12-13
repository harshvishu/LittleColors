package family.littlecolors

import org.junit.Assert.*
import org.junit.Test

class PaintPlanTest {
    @Test fun targetCoverageAcceptsReverseEntryButNeverRepeatedOrStationaryCredit() {
        val coverage = TargetCoverage(listOf(PaintPoint(0f, 0f) to PaintPoint(200f, 0f)), 20f)
        assertFalse(coverage.mark(PaintPoint(180f, 0f), PaintPoint(180f, 0f)))
        assertFalse(coverage.mark(PaintPoint(180f, 80f), PaintPoint(160f, 80f)))
        assertEquals(0f, coverage.progress, .00001f)
        assertTrue(coverage.mark(PaintPoint(190f, 10f), PaintPoint(160f, 10f)))
        assertFalse(coverage.cells.first().covered)
        assertTrue(coverage.cells.last().covered)
        val progress = coverage.progress
        repeat(20) { coverage.mark(PaintPoint(160f, 10f), PaintPoint(190f, 10f)) }
        assertEquals(progress, coverage.progress, .00001f)
        assertFalse(coverage.complete)
        coverage.mark(PaintPoint(160f, 0f), PaintPoint(0f, 0f))
        assertTrue(coverage.complete)
    }

    @Test fun targetCoverageKeepsPocketsSeparateAndCompletesAtNinetyPercent() {
        val coverage = TargetCoverage(listOf(
            PaintPoint(0f, 0f) to PaintPoint(100f, 0f),
            PaintPoint(0f, 100f) to PaintPoint(100f, 100f)
        ), 2f)
        coverage.mark(PaintPoint(0f, 100f), PaintPoint(100f, 100f))
        assertEquals(.5f, coverage.progress, .00001f)
        assertFalse(coverage.cells.any { it.covered && it.from.y == 0f })
        coverage.mark(PaintPoint(0f, 0f), PaintPoint(74f, 0f))
        assertEquals(.88f, coverage.progress, .00001f)
        assertFalse(coverage.complete)
        coverage.mark(PaintPoint(74f, 0f), PaintPoint(78f, 0f))
        assertEquals(.9f, coverage.progress, .00001f)
        assertTrue(coverage.complete)
    }

    private fun polygon(vararg coordinates: Float): List<PaintPoint> {
        val points = coordinates.toList().chunked(2).map { PaintPoint(it[0], it[1]) }
        return points + points.first()
    }

    private fun box(left: Float, top: Float, right: Float, bottom: Float) =
        polygon(left, top, right, top, right, bottom, left, bottom)

    @Test fun concavePocketsNeverSpanTheGap() {
        val region = PaintGeometry(listOf(polygon(
            60f, 40f, 110f, 40f, 110f, 190f, 210f, 190f,
            210f, 40f, 260f, 40f, 260f, 250f, 60f, 250f
        )))
        val plan = buildPaintPlan(region)
        assertTrue(plan.pocketEnds.size >= 2)
        var distance = 0f
        while (distance <= plan.totalLength) {
            val point = plan.sample(distance)
            assertTrue("Outside U at $distance: $point", region.contains(point))
            distance += 3f
        }
        plan.segments.filter { it.connectedFromPrev }.forEach { segment ->
            for (step in 1..9) {
                val t = step / 10f
                assertTrue(region.contains(PaintPoint(
                    segment.from.x + (segment.to.x - segment.from.x) * t,
                    segment.from.y + (segment.to.y - segment.from.y) * t
                )))
            }
        }
    }

    @Test fun upperLayersRemoveCoveredInteriorAndUnsafeTurns() {
        val region = PaintGeometry(listOf(box(40f, 40f, 280f, 260f)))
        val occluder = PaintGeometry(listOf(box(100f, 90f, 220f, 210f)))
        val plan = buildPaintPlan(region, listOf(occluder))
        var distance = 0f
        while (distance <= plan.totalLength) {
            val point = plan.sample(distance)
            assertTrue(region.contains(point))
            assertFalse("Buried tip: $point", point.x > 106f && point.x < 214f && point.y > 96f && point.y < 204f)
            distance += 4f
        }
        plan.segments.filter { it.connectedFromPrev }.forEach {
            val point = PaintPoint((it.from.x + it.to.x) / 2f, (it.from.y + it.to.y) / 2f)
            assertFalse("Turn crosses upper layer", occluder.contains(point))
        }
    }

    @Test fun evenOddContoursKeepHolesAndSeparateIslands() {
        val region = PaintGeometry(listOf(box(0f, 0f, 120f, 120f), box(35f, 35f, 85f, 85f)))
        assertEquals(listOf(PaintInterval(0f, 35f), PaintInterval(85f, 120f)), region.intervals(50f))
        assertFalse(region.contains(PaintPoint(60f, 60f)))
        val plan = buildPaintPlan(region)
        var distance = 0f
        while (distance < plan.totalLength) {
            assertTrue(region.contains(plan.sample(distance)))
            distance += 1.5f
        }
    }

    @Test fun disconnectedPocketsLiftAndBoundLookaheadAtTheirOwnEnd() {
        val region = PaintGeometry(listOf(box(10f, 10f, 40f, 80f), box(200f, 10f, 240f, 80f)))
        val plan = buildPaintPlan(region)
        assertEquals(2, plan.pocketEnds.size)
        val boundary = plan.pocketEnds.first()
        assertEquals(boundary, plan.pocketEnd(boundary - .01f), .001f)
        assertEquals(plan.totalLength, plan.pocketEnd(boundary), .001f)
        val firstOfNext = plan.segments.first { it.pocketIndex == 1 }
        assertFalse(firstOfNext.connectedFromPrev)
        // Pockets sort in skewed scanline order: the right island starts higher.
        assertTrue(plan.sample(boundary - .01f).x > 190f)
        assertTrue(plan.sample(boundary + .01f).x < 50f)
        assertEquals(plan.segments.first().from, plan.sample(-100f))
        assertEquals(plan.segments.last().to, plan.sample(plan.totalLength + 100f))
    }

    @Test fun overlappingCutsAreSubtractedWithoutRestoringHiddenSpans() {
        assertEquals(
            listOf(PaintInterval(0f, 20f), PaintInterval(80f, 100f)),
            subtractPaintIntervals(listOf(PaintInterval(0f, 100f)),
                listOf(PaintInterval(20f, 60f), PaintInterval(40f, 80f)))
        )
    }

    @Test fun tinyAndFullyCoveredRegionsHaveFiniteFallbackTravel() {
        val tiny = PaintGeometry(listOf(box(1f, 1f, 1.1f, 1.1f)))
        val plan = buildPaintPlan(tiny)
        assertTrue(plan.totalLength.isFinite())
        assertTrue(plan.totalLength >= .5f)
        assertTrue(tiny.contains(plan.sample(0f)))
        val covered = buildPaintPlan(PaintGeometry(listOf(box(10f, 10f, 30f, 30f))),
            listOf(PaintGeometry(listOf(box(0f, 0f, 40f, 40f)))))
        assertEquals(1, covered.segments.size)
        assertTrue(covered.totalLength.isFinite())
    }

    @Test fun curvedGeometryMatchesPinnedWebArcLengthSamples() {
        val region = parsePaintGeometry("M 40 40 C 60 0 260 0 280 40 Q 310 150 280 260 L 40 260 Z")
        val plan = buildPaintPlan(region)
        assertEquals(6263.6239f, plan.totalLength, .5f)
        val expected = listOf(
            Triple(0f, 200.85579f, 12.32223f),
            Triple(1f, 201.81876f, 12.59186f),
            Triple(25f, 224.92989f, 19.06298f),
            Triple(100f, 267.65357f, 41.29640f),
            Triple(250f, 161.49234f, 21.84204f),
            Triple(500f, 174.71441f, 35.81500f),
            Triple(1000f, 118.41824f, 40.59365f)
        )
        expected.forEach { (distance, x, y) ->
            val point = plan.sample(distance)
            assertEquals("x at $distance", x, point.x, .5f)
            assertEquals("y at $distance", y, point.y, .5f)
        }
    }

    @Test fun everyBundledRegionHasInsideTravelAcrossTheWholeCatalog() {
        val json = requireNotNull(javaClass.getResourceAsStream("/artwork/pages.json"))
            .bufferedReader().use { it.readText() }
        val pages = Regex("\"([^\"]+)\"\\s*:\\s*\\{\\s*\"regions\"\\s*:\\s*\\[(.*?)\\]\\s*,\\s*\"marks\"",
            RegexOption.DOT_MATCHES_ALL).findAll(json).toList()
        assertEquals("Catalog fixture format or page count changed", 100, pages.size)
        var regionCount = 0
        var sampleCount = 0
        pages.forEach { page ->
            val regions = Regex("\"(M [^\"]+)\"").findAll(page.groupValues[2])
                .map { parsePaintGeometry(it.groupValues[1]) }.toList()
            regions.forEachIndexed { index, region ->
                regionCount++
                val plan = buildPaintPlan(region, regions.drop(index + 1))
                assertTrue("${page.groupValues[1]} region $index has no travel", plan.totalLength > .5f)
                val step = maxOf(8f, plan.totalLength / 25f)
                var distance = 0f
                while (distance <= plan.totalLength) {
                    sampleCount++
                    assertTrue("${page.groupValues[1]} region $index outside at $distance",
                        region.contains(plan.sample(distance)))
                    distance += step
                }
            }
        }
        assertEquals(323, regionCount)
        assertTrue("Must sample the full corpus", sampleCount > 5000)
    }
}
