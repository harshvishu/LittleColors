package family.littlecolors

import org.junit.Assert.*
import org.junit.Test

class DrawingEngineTest {
    @Test fun assistedCarriesTheActualCustomColorAndKeepsTheHold() {
        val next = completedPaintRegion(listOf(10, 20, 20, 30), 1, 99, following = false, done = false)
        assertEquals(99, next.nextColor)
        assertFalse(next.cancelTouch)
    }

    @Test fun followCarriesTheColorButRequiresANewGesture() {
        val next = completedPaintRegion(listOf(20, 20), 0, 99, following = true, done = false)
        assertEquals(99, next.nextColor)
        assertTrue(next.cancelTouch)
    }

    @Test fun differentRecommendationsStillRequireThePickerEvenIfActualColorMatchesNext() {
        val next = completedPaintRegion(listOf(10, 20), 0, 20, following = false, done = false)
        assertNull(next.nextColor)
        assertTrue(next.cancelTouch)
    }

    @Test fun finalRegionAndMissingRecommendationsNeverContinue() {
        listOf(
            completedPaintRegion(listOf(20, 20), 1, 99, false, true),
            completedPaintRegion(listOf(20, 20), 0, 99, false, true),
            completedPaintRegion(emptyList(), 0, 99, false, false),
            completedPaintRegion(listOf(20, 20), -1, 99, false, false)
        ).forEach {
            assertNull(it.nextColor)
            assertTrue(it.cancelTouch)
        }
    }
}
