import Foundation
import Testing
@testable import LittleColorsFeature

struct PaintPlanTests {
    private struct Reference: Decodable {
        let regions: [Region]
        struct Region: Decodable {
            let page: String
            let region: Int
            let length: Double
            let pocketEnds: [Double]
            let samples: [Sample]
        }
        struct Sample: Decodable {
            let fraction: Double
            let x: Double
            let y: Double
        }
    }

    @Test func all323PlansMatchUnmodifiedWebReference() throws {
        let url = try #require(Bundle.module.url(forResource: "paint-plan-reference",
            withExtension: "json", subdirectory: "Fixtures"))
        let reference = try JSONDecoder().decode(Reference.self, from: Data(contentsOf: url))
        let catalog = try ArtworkCatalog.load()
        let pages = Dictionary(uniqueKeysWithValues: catalog.pictures.map { ($0.name, $0) })
        #expect(reference.regions.count == 323)
        for expected in reference.regions {
            let picture = try #require(pages[expected.page])
            let paths = try picture.regions.map { try PaintGeometry($0.path) }
            let plan = buildPaintPlan(paths[expected.region], occluders: Array(paths.dropFirst(expected.region + 1)))
            let label = "\(expected.page) region \(expected.region)"
            #expect(abs(plan.totalLength - expected.length) <= 0.5, "\(label) travel")
            #expect(plan.pocketEnds.count == expected.pocketEnds.count, "\(label) pocket count")
            for (actual, expectedEnd) in zip(plan.pocketEnds, expected.pocketEnds) {
                #expect(abs(actual - expectedEnd) <= 0.5, "\(label) pocket end")
            }
            for sample in expected.samples {
                let point = plan.sample(plan.totalLength * sample.fraction)
                #expect(point.distance(to: PaintPoint(x: sample.x, y: sample.y)) <= 0.5, "\(label) sample \(sample.fraction)")
            }
        }
    }

    @Test func holesConcaveGapsAndUpperOccludersNeverGetConnectingTurns() throws {
        let region = try PaintGeometry("M 0 0 L 100 0 L 100 100 L 0 100 Z M 30 20 L 70 20 L 70 80 L 30 80 Z")
        let occluder = try PaintGeometry("M 0 45 L 100 45 L 100 55 L 0 55 Z")
        let plan = buildPaintPlan(region, occluders: [occluder])
        #expect(plan.pocketEnds.count > 1)
        for segment in plan.segments where segment.connectedFromPrev {
            for fraction in [0.3, 0.5, 0.7] {
                let point = segment.from.interpolated(to: segment.to, fraction: fraction)
                #expect(region.contains(point))
                #expect(!occluder.contains(point))
            }
        }
    }

    @Test func closedLoopCanStartOnEitherSideAndInEitherDirection() throws {
        let loop = try PaintGeometry("M 0 0 L 100 0 L 100 100 L 0 100 Z")
        for entry in [PaintPoint(x: 100, y: 50), PaintPoint(x: 0, y: 50)] {
            for direction in [-1.0, 1.0] {
                let oriented = try #require(loop.orientedLoop(start: entry,
                    toward: PaintPoint(x: entry.x, y: entry.y + direction * 10)))
                #expect(oriented.sample(0).point.distance(to: entry) <= 1)
                #expect(abs(oriented.totalLength - loop.totalLength) < 0.01)
                #expect((oriented.sample(10).point.y - entry.y) * direction > 9)
            }
        }
        #expect(loop.orientedLoop(start: PaintPoint(x: 300, y: 300), toward: PaintPoint(x: 310, y: 300)) == nil)
    }
}
