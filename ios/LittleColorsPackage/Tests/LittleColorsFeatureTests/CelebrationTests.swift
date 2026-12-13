import Testing
import UIKit
@testable import LittleColorsFeature

struct CelebrationTests {
    @Test func finaleUsesWebDistributionAndShapes() {
        let particles = birthdayParticles(width: 400, height: 800, finale: true)
        #expect(particles.count == 241)
        #expect(particles.filter { $0.gravity >= 460 }.count == 146)
        #expect(particles.filter { $0.gravity < 460 }.count == 95)
        #expect(Set(particles.map(\.shape)) == Set(0...4))
        #expect(abs(particles[0].x - 84.42042084170545) < 1e-8)
        #expect(abs(particles[0].y - 268.01316933800763) < 1e-8)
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
        #expect(abs(particles[0].x - 122.53776901172266) < 1e-8)
    }

    @MainActor
    @Test func completionCanvasDrawsWithoutTakingTouches() async throws {
        let view = CelebrationCanvas(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.burst(1, big: true)
        try await Task.sleep(for: .milliseconds(200))
        var pixels = [UInt8](repeating: 0, count: 400 * 800 * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: 400, height: 800,
                                    bitsPerComponent: 8, bytesPerRow: 400 * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                        CGBitmapInfo.byteOrder32Big.rawValue)!
            UIGraphicsPushContext(context)
            view.draw(view.bounds)
            UIGraphicsPopContext()
        }
        #expect(pixels.enumerated().contains { $0.offset % 4 == 3 && $0.element > 0 })
        #expect(!view.isUserInteractionEnabled)
    }
}
