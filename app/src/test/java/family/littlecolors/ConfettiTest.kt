package family.littlecolors

import org.junit.Assert.*
import org.junit.Test

class ConfettiTest {
    @Test fun finaleMatchesWebPopperAndShowerDistribution() {
        val particles = birthdayParticles(400f, 800f, true)
        assertEquals(241, particles.size)
        assertEquals(146, particles.count { it.gravity >= 460 })
        assertEquals(95, particles.count { it.gravity < 460 })
        assertEquals((0..4).toSet(), particles.map { it.shape }.toSet())
        assertEquals(particles, birthdayParticles(400f, 800f, true))
        assertEquals(84.42042084170545, particles.first().x, 1e-8)
        assertEquals(268.01316933800763, particles.first().y, 1e-8)
        assertTrue(particles.takeLast(95).all { it.x in 8.0..392.0 && it.y < 0 })
        assertTrue(particles.takeLast(95).first().x < 8.0 + 400.0 / 95)
        assertTrue(particles.takeLast(95).last().x > 392.0 - 400.0 / 95)
    }

    @Test fun smallBurstUsesTwoPoppersAndLighterShower() {
        val particles = birthdayParticles(400f, 800f, false)
        assertEquals(54, particles.size)
        assertEquals(32, particles.count { it.gravity >= 460 })
        assertEquals(22, particles.count { it.gravity < 460 })
        assertTrue(particles.all { it.lifeMs <= 1300 })
        assertEquals(122.53776901172266, particles.first().x, 1e-8)
    }
}
