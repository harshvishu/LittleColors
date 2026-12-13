package family.littlecolors

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import kotlin.math.hypot

class PaintParityTest {
    @Test fun all323NativePlansMatchPinnedWebReference() {
        val pages = JSONObject(requireNotNull(javaClass.getResourceAsStream("/artwork/pages.json"))
            .bufferedReader().use { it.readText() })
        val reference = JSONObject(requireNotNull(javaClass.getResourceAsStream("/paint-plan-reference.json"))
            .bufferedReader().use { it.readText() }).getJSONArray("regions")
        assertEquals(323, reference.length())
        for (i in 0 until reference.length()) {
            val expected = reference.getJSONObject(i)
            val page = expected.getString("page")
            val index = expected.getInt("region")
            val raw = pages.getJSONObject(page).getJSONArray("regions")
            val paths = List(raw.length()) { parsePaintGeometry(raw.getJSONArray(it).getString(1)) }
            val plan = buildPaintPlan(paths[index], paths.drop(index + 1))
            val label = "$page region $index"
            assertEquals("$label total travel", expected.getDouble("length"), plan.totalLength.toDouble(), .5)
            val pocketEnds = expected.getJSONArray("pocketEnds")
            assertEquals("$label pockets", pocketEnds.length(), plan.pocketEnds.size)
            for (p in 0 until pocketEnds.length()) {
                assertEquals("$label pocket $p", pocketEnds.getDouble(p), plan.pocketEnds[p].toDouble(), .5)
            }
            val samples = expected.getJSONArray("samples")
            for (s in 0 until samples.length()) {
                val sample = samples.getJSONObject(s)
                val point = plan.sample((plan.totalLength * sample.getDouble("fraction")).toFloat())
                val error = hypot(point.x - sample.getDouble("x"), point.y - sample.getDouble("y"))
                assertTrue("$label sample $s differs by $error board units", error <= .5)
            }
        }
    }
}
