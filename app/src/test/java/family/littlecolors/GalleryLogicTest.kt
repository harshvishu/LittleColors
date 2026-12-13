package family.littlecolors

import org.junit.Assert.assertEquals
import org.junit.Test

class GalleryLogicTest {
    @Test fun filtersKeepGuidedColoringSeparateFromFreehandAndLearning() {
        val items = listOf("assisted", "follow", "freehand", "abc", "numbers").map { tag ->
            GalleryItem(tag, "Picture", tag, tag, 100, 200, false, false)
        }
        assertEquals(items, items.filter(GalleryFilter.ALL::accepts))
        assertEquals(listOf("assisted", "follow"), items.filter(GalleryFilter.COLORING::accepts).map { it.modeTag })
        assertEquals(listOf("freehand"), items.filter(GalleryFilter.FREEHAND::accepts).map { it.modeTag })
        assertEquals(listOf("abc", "numbers"), items.filter(GalleryFilter.LEARNING::accepts).map { it.modeTag })
    }

    @Test fun exportNamesCannotEscapeDestinationOrContainArbitraryUnicodePaths() {
        val item = GalleryItem("id", "../../ 🖍 Sun / Moon \\ ?", "freehand", "Freehand", 0, 0, false, false)
        assertEquals(true, Regex("little-colors-sun-moon-[0-9]{8}-[0-9]{4}\\.png").matches(item.filename))
        assertEquals(true, item.copy(title = " 🖍 ").filename.startsWith("little-colors-drawing-"))
        assertEquals(true, item.copy(title = "A".repeat(5000)).filename.length < 130)
    }
}
