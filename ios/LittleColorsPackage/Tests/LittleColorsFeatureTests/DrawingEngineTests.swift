import Foundation
import Testing
import UIKit
@testable import LittleColorsFeature

@MainActor
struct DrawingEngineTests {
    private let red = ArtworkColor(argb: 0xfff02030)
    private let gold = ArtworkColor(argb: 0xffffbf46)
    private let blue = ArtworkColor(argb: 0xff58bcf2)

    private func picture(colors: [ArtworkColor]? = nil) -> ColoringPicture {
        let colors = colors ?? [gold]
        return ColoringPicture(name: "Test", regions: colors.enumerated().map { index, color in
            let x = index * 75 + 20
            return ColoredVector(color: color, path: "M \(x) 30 L \(x + 65) 30 L \(x + 65) 130 L \(x) 130 Z")
        }, marks: [], swatches: [PaletteSwatch(name: "Red", color: red), PaletteSwatch(name: "Gold", color: gold)])
    }

    private func lesson(path: String = "M 0 100 L 300 100") -> LearningLesson {
        LearningLesson(book: .abc, symbol: "I", caption: "Ice", illustration: picture(), count: 1, strokes: [path])
    }

    private func traceAssisted(_ engine: DrawingEngine) {
        engine.beginTouch(at: PaintPoint(x: 0, y: 0))
        engine.advance(milliseconds: engine.totalOutlineLength / 0.16 + 1)
        #expect(engine.status.choosing)
        #expect(!engine.isTouchActive)
    }

    private func traceFollow(_ engine: DrawingEngine) {
        for path in engine.outlines {
            engine.beginTouch(at: path.sample(path.totalLength).point)
            for step in stride(from: path.totalLength - 4, through: 0, by: -4) {
                engine.moveTouch(to: path.sample(step).point)
            }
            engine.endTouch()
        }
        #expect(engine.status.choosing || engine.status.done)
    }

    @Test func targetCoverageAcceptsReverseEntryWithoutRepeatedOrStationaryCredit() {
        let coverage = TargetCoverage(segments: [(PaintPoint(x: 0, y: 0), PaintPoint(x: 200, y: 0))], radius: 20)
        #expect(!coverage.mark(from: PaintPoint(x: 180, y: 0), to: PaintPoint(x: 180, y: 0)))
        #expect(!coverage.mark(from: PaintPoint(x: 180, y: 80), to: PaintPoint(x: 160, y: 80)))
        #expect(coverage.progress == 0)
        #expect(coverage.mark(from: PaintPoint(x: 190, y: 10), to: PaintPoint(x: 160, y: 10)))
        #expect(coverage.cells.first?.covered == false)
        #expect(coverage.cells.last?.covered == true)
        let progress = coverage.progress
        for _ in 0..<20 {
            coverage.mark(from: PaintPoint(x: 160, y: 10), to: PaintPoint(x: 190, y: 10))
        }
        #expect(coverage.progress == progress)
        #expect(!coverage.complete)
        coverage.mark(from: PaintPoint(x: 160, y: 0), to: PaintPoint(x: 0, y: 0))
        #expect(coverage.complete)
    }

    @Test func targetCoverageKeepsPocketsSeparateAndCompletesAtNinetyPercent() {
        let coverage = TargetCoverage(segments: [
            (PaintPoint(x: 0, y: 0), PaintPoint(x: 100, y: 0)),
            (PaintPoint(x: 0, y: 100), PaintPoint(x: 100, y: 100))
        ], radius: 2)
        coverage.mark(from: PaintPoint(x: 0, y: 100), to: PaintPoint(x: 100, y: 100))
        #expect(abs(coverage.progress - 0.5) < 0.00001)
        #expect(!coverage.cells.contains { $0.covered && $0.from.y == 0 })
        coverage.mark(from: PaintPoint(x: 0, y: 0), to: PaintPoint(x: 74, y: 0))
        #expect(abs(coverage.progress - 0.88) < 0.00001)
        #expect(!coverage.complete)
        coverage.mark(from: PaintPoint(x: 74, y: 0), to: PaintPoint(x: 78, y: 0))
        #expect(abs(coverage.progress - 0.9) < 0.00001)
        #expect(coverage.complete)
    }

    @Test func targetOutlineAcceptsFarEntryAndOnlyMarksTouchedOutlineThenResets() throws {
        let engine = DrawingEngine()
        engine.open(picture: picture(colors: [gold, blue]), mode: .follow)
        let before = try engine.snapshot(width: 320, height: 300, dark: false)
        engine.beginTouch(at: PaintPoint(x: 85, y: 120))
        engine.moveTouch(to: PaintPoint(x: 85, y: 95))
        #expect(engine.outlineDistance > 0)
        #expect(!engine.outlineCoverage[0].cells[0].covered)
        #expect(engine.outlineCoverage[0].cells.contains { $0.covered && $0.from.y >= 95 })
        #expect(!engine.outlineCoverage[1].cells.contains { $0.covered })
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba != before.rgba)
        engine.cancelTouch()
        let progress = engine.outlineDistance
        engine.advance(milliseconds: 1000)
        #expect(engine.outlineDistance == progress)
        engine.clear()
        #expect(engine.outlineDistance == 0)
        #expect(!engine.outlineCoverage.flatMap(\.cells).contains { $0.covered })
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba == before.rgba)
    }

    @Test func targetPaintingShowsLocalInkWithoutColoringOtherRegionsOrOutside() throws {
        let engine = DrawingEngine()
        engine.open(picture: picture(colors: [gold, blue]), mode: .follow)
        traceFollow(engine)
        engine.pick(red)
        let before = try engine.snapshot(width: 320, height: 300, dark: false)
        engine.beginTouch(at: PaintPoint(x: 30, y: 110))
        engine.moveTouch(to: PaintPoint(x: 75, y: 110))
        let after = try engine.snapshot(width: 320, height: 300, dark: false)
        #expect(engine.fillDistance > 0)
        #expect(engine.filledColors.isEmpty)
        #expect(!engine.fillCoverage[1].cells.contains { $0.covered })
        func pixel(_ image: RasterArtwork, _ point: PaintPoint) -> [UInt8] {
            let transform = DrawingTransform(size: CGSize(width: 320, height: 300))
            let x = Int(transform.left + point.x * transform.scale)
            let y = Int(transform.top + point.y * transform.scale)
            let offset = (y * 320 + x) * 4
            return Array(image.rgba[offset..<(offset + 4)])
        }
        #expect(pixel(after, PaintPoint(x: 50, y: 110)) == [0xf0, 0x20, 0x30, 0xff])
        for point in [PaintPoint(x: 50, y: 45), PaintPoint(x: 125, y: 110), PaintPoint(x: 10, y: 110)] {
            #expect(pixel(after, point) == pixel(before, point))
        }
        engine.endTouch()
        let progress = engine.fillDistance
        engine.beginTouch(at: PaintPoint(x: 30, y: 110))
        engine.moveTouch(to: PaintPoint(x: 75, y: 110))
        engine.cancelTouch()
        #expect(engine.fillDistance == progress)
    }

    @Test func stationaryDistantAndSubthresholdFollowDoNotAdvance() {
        let engine = DrawingEngine()
        engine.open(lesson: lesson(), mode: .follow)
        engine.beginTouch(at: PaintPoint(x: 0, y: 100))
        engine.advance(milliseconds: 1000)
        engine.moveTouch(to: PaintPoint(x: 0.1, y: 100))
        engine.advance(milliseconds: 1000)
        #expect(engine.outlineDistance == 0)
        engine.moveTouch(to: PaintPoint(x: 100, y: 250))
        engine.advance(milliseconds: 1000)
        #expect(engine.outlineDistance == 0)
        engine.cancelTouch()
        engine.beginTouch(at: PaintPoint(x: 0, y: 100))
        engine.moveTouch(to: PaintPoint(x: 20, y: 100))
        #expect(engine.followTarget > 0 && engine.followTarget <= 32)
        engine.advance(milliseconds: 16)
        #expect(engine.outlineDistance > 0)
    }

    @Test func normalLiftDrainsPendingButCancelDiscardsIt() {
        for cancel in [false, true] {
            let engine = DrawingEngine()
            engine.open(lesson: lesson(), mode: .follow)
            engine.beginTouch(at: PaintPoint(x: 0, y: 100))
            engine.moveTouch(to: PaintPoint(x: 30, y: 100))
            let target = engine.followTarget
            #expect(target > 0)
            if cancel { engine.cancelTouch() } else { engine.endTouch() }
            for _ in 0..<20 { engine.advance(milliseconds: 16) }
            #expect(abs(engine.outlineDistance - (cancel ? 0 : target)) < 0.00001)
            #expect(!engine.isTouchActive)
        }
    }

    @Test func targetFillAppearsImmediatelyAndSurvivesLiftCancelAndSnapshot() throws {
        for cancel in [false, true] {
            let engine = DrawingEngine()
            engine.open(picture: picture(), mode: .follow)
            traceFollow(engine)
            engine.pick(red)
            let plan = engine.plans[0]
            engine.beginTouch(at: plan.sample(0))
            engine.moveTouch(to: plan.sample(24))
            let distance = engine.fillDistance
            #expect(distance > 0)
            _ = try engine.snapshot(width: 320, height: 300, dark: true)
            #expect(engine.fillDistance == distance)
            if cancel { engine.cancelTouch() } else { engine.endTouch() }
            for _ in 0..<20 { engine.advance(milliseconds: 16) }
            #expect(engine.fillDistance == distance)
        }
    }

    @Test func outlineAndFillSpeedsAreIndependentOfFrameRate() {
        for fps in [30, 60, 120] {
            let engine = DrawingEngine()
            engine.open(lesson: lesson(path: "M 0 100 L 2000 100"), mode: .assisted)
            engine.beginTouch(at: PaintPoint(x: 100, y: 100))
            for _ in 0..<fps { engine.advance(milliseconds: 1000 / Double(fps)) }
            #expect(abs(engine.outlineDistance - 160) < 0.00001)
            engine.cancelTouch()
            let pausedDistance = engine.outlineDistance
            engine.advance(milliseconds: 10000)
            #expect(engine.outlineDistance == pausedDistance)

            engine.open(picture: picture(), mode: .assisted)
            traceAssisted(engine)
            engine.pick(red)
            engine.beginTouch(at: PaintPoint(x: 0, y: 0))
            for _ in 0..<fps { engine.advance(milliseconds: 500 / Double(fps)) }
            #expect(abs(engine.fillDistance - 130) < 0.00001)
        }
    }

    @Test func sameRecommendationRetainsActualColorAndAssistedHeldTouch() {
        let engine = DrawingEngine()
        engine.open(picture: picture(colors: [gold, gold, blue]), mode: .assisted)
        traceAssisted(engine)
        engine.pick(red)
        engine.beginTouch(at: PaintPoint(x: 0, y: 0))
        engine.advance(milliseconds: engine.plans[0].totalLength / 0.26 + 0.01)
        #expect(engine.filledColors == [red])
        #expect(engine.status.selected == red)
        #expect(!engine.status.choosing)
        #expect(engine.isTouchActive)
        engine.advance(milliseconds: engine.plans[1].totalLength / 0.26 + 0.01)
        #expect(engine.filledColors == [red, red])
        #expect(engine.status.choosing)
        #expect(engine.status.suggested == blue)
        #expect(!engine.isTouchActive)
    }

    @Test func targetFollowContinuationRetainsActualColorButRequiresFreshGesture() {
        let engine = DrawingEngine()
        engine.open(picture: picture(colors: [gold, gold]), mode: .follow)
        traceFollow(engine)
        engine.pick(red)
        let plan = engine.plans[0]
        engine.beginTouch(at: plan.sample(0))
        for cell in engine.fillCoverage[0].cells.reversed() {
            engine.moveTouch(to: cell.to)
            engine.moveTouch(to: cell.from)
            if !engine.filledColors.isEmpty { break }
        }
        #expect(engine.filledColors == [red])
        #expect(engine.status.selected == red)
        #expect(!engine.status.choosing)
        #expect(!engine.isTouchActive)
        engine.moveTouch(to: engine.plans[1].sample(30))
        engine.advance(milliseconds: 1000)
        #expect(engine.fillDistance == 0)
        engine.beginTouch(at: engine.plans[1].sample(0))
        engine.moveTouch(to: engine.plans[1].sample(12))
        engine.advance(milliseconds: 50)
        #expect(engine.fillDistance > 0)
    }

    @Test func closedTraceAcceptsRimEntryInBothDirectionsAndRevealsOnce() {
        for direction in [-1.0, 1.0] {
            let engine = DrawingEngine()
            var completed = 0
            engine.onEvent = { if case .traceCompleted = $0 { completed += 1 } }
            engine.open(lesson: lesson(path: "M 0 0 L 100 0 L 100 100 L 0 100 Z"), mode: .follow)
            let entry = PaintPoint(x: 100, y: 50)
            engine.beginTouch(at: entry)
            engine.moveTouch(to: PaintPoint(x: 100, y: 50 + direction * 8))
            #expect(engine.outlines[0].sample(0).point.distance(to: entry) < 1)
            #expect(engine.followTarget > 0)
            engine.advance(milliseconds: 50)
            let loop = engine.outlines[0]
            var iterations = 0
            while !engine.status.traceComplete && iterations < 1000 {
                engine.moveTouch(to: loop.sample(min(loop.totalLength, engine.outlineDistance + 6)).point)
                engine.advance(milliseconds: 50)
                iterations += 1
            }
            #expect(engine.status.traceComplete)
            #expect(completed == 1)
            engine.endTouch()
            engine.advance(milliseconds: 1000)
            #expect(completed == 1)
        }
    }

    @Test func freehandDotsStrokesAndEraserPreserveOriginalArtwork() throws {
        let engine = DrawingEngine()
        engine.open(picture: picture(), mode: .freehand)
        let original = try engine.snapshot(width: 320, height: 300, dark: false)
        engine.pick(red)
        for point in [PaintPoint(x: 50, y: 80), PaintPoint(x: 20, y: 80)] {
            engine.beginTouch(at: point)
            engine.moveTouch(to: point)
            engine.endTouch()
        }
        let ink = try engine.snapshot(width: 320, height: 300, dark: false)
        #expect(ink.rgba != original.rgba)
        engine.erase()
        for point in [PaintPoint(x: 50, y: 80), PaintPoint(x: 20, y: 80)] {
            engine.beginTouch(at: point)
            engine.endTouch()
        }
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba == original.rgba)
        engine.pick(red)
        engine.beginTouch(at: PaintPoint(x: 40, y: 60))
        engine.moveTouch(to: PaintPoint(x: 65, y: 100))
        engine.endTouch()
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba != original.rgba)
        engine.erase()
        engine.beginTouch(at: PaintPoint(x: 40, y: 60))
        engine.moveTouch(to: PaintPoint(x: 65, y: 100))
        engine.endTouch()
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba == original.rgba)
    }

    @Test func finishLocksInkCommitsBeforeCallbackAndReplaysWithoutReset() throws {
        let engine = DrawingEngine()
        var completions = 0, replays = 0, strokeEnds = 0
        var completionRaster: RasterArtwork?
        engine.onEvent = { event in
            switch event {
            case .completed:
                #expect(engine.status.done)
                completionRaster = try? engine.snapshot(width: 320, height: 300, dark: false)
                completions += 1
            case .replay: replays += 1
            case .freehandStrokeEnded: strokeEnds += 1
            default: break
            }
        }
        engine.open(picture: picture(), mode: .freehand)
        engine.beginTouch(at: PaintPoint(x: 50, y: 80))
        engine.endTouch()
        #expect(strokeEnds == 1)
        engine.finish()
        engine.finish()
        #expect(completions == 1)
        #expect(completionRaster != nil)
        let count = engine.strokes.count
        engine.beginTouch(at: PaintPoint(x: 60, y: 80))
        engine.moveTouch(to: PaintPoint(x: 70, y: 90))
        engine.endTouch()
        #expect(replays == 1)
        #expect(engine.strokes.count == count)
        engine.advance(milliseconds: 200)
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba == completionRaster?.rgba)
        engine.clear()
        #expect(!engine.status.done)
        #expect(engine.strokes.isEmpty)
    }

    @Test func snapshotIsImmutableRGBAAndNeverConsumesPendingMotion() throws {
        let engine = DrawingEngine()
        engine.open(lesson: lesson(), mode: .follow)
        engine.beginTouch(at: PaintPoint(x: 0, y: 100))
        engine.moveTouch(to: PaintPoint(x: 30, y: 100))
        let target = engine.followTarget, guideAge = engine.guideAge
        let first = try engine.snapshot(width: 320, height: 300, dark: false)
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba == first.rgba)
        #expect(engine.outlineDistance == 0)
        #expect(engine.followTarget == target)
        #expect(engine.guideAge == guideAge)

        engine.open(picture: picture(), mode: .freehand)
        engine.pick(red)
        let point = PaintPoint(x: 50, y: 80)
        engine.beginTouch(at: point)
        engine.endTouch()
        let image = try engine.snapshot(width: 320, height: 300, dark: false)
        let transform = DrawingTransform(size: CGSize(width: 320, height: 300))
        let x = Int(transform.left + point.x * transform.scale)
        let y = Int(transform.top + point.y * transform.scale)
        let offset = (y * 320 + x) * 4
        #expect(Array(image.rgba[offset..<(offset + 4)]) == [0xf0, 0x20, 0x30, 0xff])
        #expect(try image.cgImage().width == 320)
        let capturedBytes = image.rgba
        engine.clear()
        #expect(image.rgba == capturedBytes)
        #expect(try engine.snapshot(width: 320, height: 300, dark: false).rgba != image.rgba)
        #expect(throws: DrawingError.self) { try engine.snapshot(width: 0, height: 300, dark: false) }
    }

    @Test func finalPaintCommitsBeforeCompletionAndDoesNotCompleteTwice() throws {
        let engine = DrawingEngine()
        var completions = 0
        engine.onEvent = {
            if case .completed = $0 {
                #expect(engine.status.done)
                #expect(engine.filledColors == [red])
                #expect(engine.status.selected == nil)
                #expect(!engine.isTouchActive)
                #expect((try? engine.snapshot(width: 320, height: 300, dark: false)) != nil)
                completions += 1
            }
        }
        engine.open(picture: picture(), mode: .assisted)
        traceAssisted(engine)
        engine.pick(red)
        engine.beginTouch(at: PaintPoint(x: 0, y: 0))
        engine.advance(milliseconds: engine.plans[0].totalLength / 0.26 + 1)
        engine.advance(milliseconds: 10000)
        engine.endTouch()
        engine.finish()
        #expect(completions == 1)
        #expect(engine.status.done)
    }

    @Test func cancelledFreehandDoesNotPublishStrokeEndOrLeavePencilRunning() {
        let engine = DrawingEngine()
        var endings = 0, pencil = false
        engine.onEvent = {
            if case .freehandStrokeEnded = $0 { endings += 1 }
            if case .pencil(let active) = $0 { pencil = active }
        }
        engine.open(picture: picture(), mode: .freehand)
        engine.beginTouch(at: PaintPoint(x: 50, y: 80))
        engine.moveTouch(to: PaintPoint(x: 65, y: 80))
        #expect(pencil)
        engine.cancelTouch()
        engine.endTouch()
        #expect(!pencil)
        #expect(endings == 0)
        #expect(engine.strokes.count == 1)
    }

    @Test func themeResizeAndInactivityCancelInputWithoutResettingDrawing() {
        let engine = DrawingEngine()
        engine.open(lesson: lesson(), mode: .follow)
        let view = DrawingCanvasView(engine: engine, dark: false, active: true)
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        view.layoutIfNeeded()
        engine.beginTouch(at: PaintPoint(x: 0, y: 100))
        engine.moveTouch(to: PaintPoint(x: 20, y: 100))
        engine.advance(milliseconds: 16)
        let progress = engine.outlineDistance
        #expect(engine.followTarget > progress)
        view.configure(engine: engine, dark: true, active: true)
        #expect(!engine.isTouchActive)
        #expect(engine.followTarget == 0)
        #expect(engine.outlineDistance == progress)
        engine.beginTouch(at: PaintPoint(x: progress, y: 100))
        view.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        #expect(!engine.isTouchActive)
        #expect(engine.outlineDistance == progress)
        engine.beginTouch(at: PaintPoint(x: progress, y: 100))
        view.configure(engine: engine, dark: true, active: false)
        #expect(!engine.isTouchActive)
        engine.advance(milliseconds: 10000)
        #expect(engine.outlineDistance == progress)
        view.detach()
    }
}
