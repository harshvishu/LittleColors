import Testing
@testable import LittleColorsFeature

struct CelebrationTests {
    @Test func finaleUsesWebDistributionAndShapes() {
        let particles = birthdayParticles(width: 400, height: 800, finale: true)
        #expect(particles.count == 241)
        #expect(particles.filter { $0.gravity >= 460 }.count == 146)
        #expect(particles.filter { $0.gravity < 460 }.count == 95)
        #expect(Set(particles.map(\.shape)) == Set(0...4))
        let again = birthdayParticles(width: 400, height: 800, finale: true)
        #expect(zip(particles, again).allSatisfy { $0.x == $1.x && $0.y == $1.y && $0.shape == $1.shape })
        let shower = particles.suffix(95)
        #expect(shower.allSatisfy { (8...392).contains($0.x) && $0.y < 0 })
        #expect(shower.first!.x < 8 + 400.0 / 95)
        #expect(shower.last!.x > 392 - 400.0 / 95)
    }

    @Test func smallBurstUsesTwoPoppersAndLighterShower() {
        let particles = birthdayParticles(width: 400, height: 800, finale: false)
        #expect(particles.count == 54)
        #expect(particles.filter { $0.gravity >= 460 }.count == 32)
        #expect(particles.filter { $0.gravity < 460 }.count == 22)
        #expect(particles.allSatisfy { $0.lifeMs <= 1300 })
    }
}
