import Foundation
import Observation

struct DrawingStroke {
    let color: ArtworkColor
    let erase: Bool
    var points: [PaintPoint]
}

@MainActor @Observable
final class DrawingEngine {
    private(set) var status = BoardStatus()
    @ObservationIgnored var onEvent: ((BoardEvent) -> Void)?
    @ObservationIgnored var onFrame: (() -> Void)?
    @ObservationIgnored private(set) var picture: ColoringPicture?
    @ObservationIgnored private(set) var lesson: LearningLesson?
    @ObservationIgnored private(set) var mode: DrawingMode = .assisted
    @ObservationIgnored private(set) var artwork: DrawingArtwork?
    @ObservationIgnored private(set) var outlines: [PaintGeometry] = []
    @ObservationIgnored private(set) var plans: [PaintFillPlan] = []
    @ObservationIgnored private(set) var outlineCoverage: [TargetCoverage] = []
    @ObservationIgnored private(set) var fillCoverage: [TargetCoverage] = []
    @ObservationIgnored private(set) var filledColors: [ArtworkColor] = []
    @ObservationIgnored private(set) var strokes: [DrawingStroke] = []
    @ObservationIgnored private(set) var outlineDistance = 0.0
    @ObservationIgnored private(set) var fillDistance = 0.0
    @ObservationIgnored private(set) var followTarget = 0.0
    @ObservationIgnored private(set) var isTouchActive = false
    @ObservationIgnored private(set) var toolPosition: PaintPoint?
    @ObservationIgnored private(set) var completionAge = Double.infinity
    @ObservationIgnored private(set) var guideAge = 0.0
    @ObservationIgnored private var strokeDistances = [0.0]
    @ObservationIgnored private var selected: ArtworkColor?
    @ObservationIgnored private var erasing = false
    @ObservationIgnored private var freehandDone = false
    @ObservationIgnored private var lastPoint = PaintPoint(x: 0, y: 0)
    @ObservationIgnored private var orientedLoops: Set<Int> = []
    @ObservationIgnored private var pencilActive = false
    @ObservationIgnored private var pencilRemaining = 0.0
    @ObservationIgnored private var generation = 0

    init() {}

    var totalOutlineLength: Double { strokeDistances.last ?? 0 }
    var hasFreehandInk: Bool { strokes.contains { !$0.erase } }
    var needsFrames: Bool {
        (isTouchActive && mode == .assisted && !status.freehand) ||
        pendingFollow || pencilRemaining > 0 || completionAge < 1000 ||
        (guideAge < 3600 && !status.done && !status.choosing && artwork != nil)
    }
    private var pendingFollow: Bool {
        mode == .follow && !status.done && followTarget > drawnDistance + 0.000001
    }
    private var drawnDistance: Double { outlineFinished ? fillDistance : outlineDistance }
    private var outlineFinished: Bool { outlineDistance >= totalOutlineLength }

    func open(picture: ColoringPicture, mode: DrawingMode) {
        reset()
        self.picture = picture
        self.mode = mode
        do {
            let artwork = try DrawingArtwork(picture)
            self.artwork = artwork
            outlines = artwork.regions
            if mode != .freehand {
                plans = outlines.indices.map {
                    buildPaintPlan(outlines[$0], occluders: Array(outlines.dropFirst($0 + 1)))
                }
            }
            selected = mode == .freehand ? picture.swatches.first?.color ?? ArtworkColor(argb: 0xfffa7481) : nil
            measureOutlines()
            outlineCoverage = outlines.map { path in
                TargetCoverage(segments: path.contours.flatMap { contour in
                    Array(zip(contour.points, contour.points.dropFirst()))
                }, radius: 20)
            }
            fillCoverage = plans.map { TargetCoverage(segments: $0.segments.map { ($0.from, $0.to) },
                                                      radius: max(11, $0.brushWidth * 0.75)) }
            publish()
        } catch { publish(error: error.localizedDescription) }
    }

    func open(lesson: LearningLesson, mode: DrawingMode) {
        reset()
        self.lesson = lesson
        picture = lesson.illustration
        self.mode = mode == .freehand ? .assisted : mode
        do {
            artwork = try DrawingArtwork(lesson.illustration)
            outlines = try lesson.strokes.map(PaintGeometry.init)
            measureOutlines()
            publish()
        } catch { publish(error: error.localizedDescription) }
    }

    func pick(_ color: ArtworkColor) {
        guard !status.done, status.freehand || (lesson == nil && outlineFinished) else { return }
        cancelTouch()
        erasing = false
        selected = color
        guideAge = 0
        publish()
        onEvent?(.cue(.swatch))
    }

    func erase() {
        guard status.freehand, !status.done else { return }
        cancelTouch()
        erasing = true
        toolPosition = PaintPoint(x: 160, y: 150)
        publish()
    }

    func clear() {
        if status.freehand {
            cancelTouch()
            strokes = []
            erasing = false
            freehandDone = false
            toolPosition = nil
            completionAge = .infinity
            guideAge = 0
            publish()
        } else if let lesson { open(lesson: lesson, mode: mode) }
        else if let picture { open(picture: picture, mode: mode) }
    }

    func finish() {
        guard status.freehand, !status.done else { return }
        cancelTouch()
        freehandDone = true
        complete(trace: false)
    }

    /// Points and elapsed time are in source-board coordinates and milliseconds.
    func beginTouch(at point: PaintPoint) {
        guard !isTouchActive, artwork != nil else { return }
        if status.done {
            completionAge = 0
            onFrame?()
            onEvent?(.replay)
            return
        }
        guard !status.choosing else { return }
        isTouchActive = true
        lastPoint = point
        guideAge = 0
        if status.freehand {
            toolPosition = point
            strokes.append(DrawingStroke(color: selected ?? ArtworkColor(argb: 0xfffa7481),
                                         erase: erasing, points: [point]))
        } else if mode == .assisted { setPencil(true) }
        onFrame?()
        onEvent?(.cue(.touch))
    }

    func moveTouch(to point: PaintPoint) {
        guard isTouchActive, !status.done else { return }
        if status.freehand {
            guard !strokes.isEmpty else { return }
            if strokes[strokes.count - 1].points.last != point {
                strokes[strokes.count - 1].points.append(point)
            }
            toolPosition = point
            if point.distance(to: lastPoint) >= 0.2 {
                if !erasing { movingPencil() }
                lastPoint = point
            }
        } else if mode == .follow { follow(point) }
        onFrame?()
    }

    func endTouch() {
        guard isTouchActive else { return }
        let freehand = status.freehand
        isTouchActive = false
        toolPosition = nil
        if !pendingFollow { cancelTouch() }
        onFrame?()
        if freehand { onEvent?(.freehandStrokeEnded) }
    }

    func cancelTouch() {
        isTouchActive = false
        toolPosition = nil
        followTarget = 0
        pencilRemaining = 0
        setPencil(false)
        onFrame?()
    }

    func advance(milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds > 0 else { return }
        guideAge += milliseconds
        if completionAge.isFinite { completionAge += milliseconds }
        if pencilRemaining > 0 {
            pencilRemaining = max(0, pencilRemaining - milliseconds)
            if pencilRemaining == 0 { setPencil(false) }
        }
        if isTouchActive, mode == .assisted, !status.freehand, !status.done {
            if !outlineFinished {
                advanceOutline(outlineDistance + milliseconds * 0.16)
            } else if selected != nil {
                // Consume remaining held time across equal-recommendation regions without frame-rate drift.
                var remaining = milliseconds
                let session = generation
                while remaining > 0, isTouchActive, !status.done, selected != nil, generation == session {
                    let length = plans[filledColors.count].totalLength
                    let elapsed = min(remaining, max(0, length - fillDistance) / 0.26)
                    remaining -= elapsed
                    advanceFill(fillDistance + elapsed * 0.26)
                    if elapsed == 0 { break }
                }
            }
        } else if pendingFollow {
            let drawn = drawnDistance
            let pending = followTarget - drawn
            let next = min(followTarget, drawn + min(milliseconds, 50) * (0.24 + pending * 0.021))
            if !outlineFinished { advanceOutline(next) } else { advanceFill(next) }
            if !pendingFollow, !isTouchActive { setPencil(false) }
        }
        onFrame?()
    }

    func snapshot(width: Int, height: Int, dark: Bool) throws -> RasterArtwork {
        try DrawingRenderer.snapshot(engine: self, width: width, height: height, dark: dark)
    }

    func guidePoint(phase: Double = 0) -> PaintPoint? {
        guard !status.done, !status.choosing, !outlines.isEmpty else { return nil }
        if status.freehand { return outlines.first?.sample(0).point }
        if mode == .follow, lesson == nil {
            return outlineFinished ? fillCoverage[filledColors.count].guide :
                outlineCoverage[strokeIndex(outlineDistance)].guide
        }
        if !outlineFinished {
            let index = strokeIndex(outlineDistance)
            let lead = mode == .follow ? 16 + 9 * phase : totalOutlineLength * 0.09 * phase
            let distance = min(strokeDistances[index + 1] - 0.001, outlineDistance + lead)
            return outlines[index].sample(max(0, distance - strokeDistances[index])).point
        }
        guard filledColors.count < plans.count else { return nil }
        let plan = plans[filledColors.count]
        let lead = mode == .follow ? 16 + 9 * phase : 42 * phase
        return plan.sample(min(plan.pocketEnd(fillDistance) - 0.001, fillDistance + lead))
    }

    func outlineTip() -> PaintPoint? {
        guard !outlines.isEmpty else { return nil }
        let index = strokeIndex(outlineDistance)
        return outlines[index].sample(outlineDistance - strokeDistances[index]).point
    }

    private func reset() {
        cancelTouch()
        generation += 1
        picture = nil
        lesson = nil
        artwork = nil
        outlines = []
        plans = []
        outlineCoverage = []
        fillCoverage = []
        filledColors = []
        strokes = []
        outlineDistance = 0
        fillDistance = 0
        strokeDistances = [0]
        selected = nil
        erasing = false
        freehandDone = false
        orientedLoops = []
        completionAge = .infinity
        guideAge = 0
    }

    private func measureOutlines() {
        strokeDistances = [0]
        for path in outlines { strokeDistances.append((strokeDistances.last ?? 0) + path.totalLength) }
    }

    private func strokeIndex(_ distance: Double) -> Int {
        for index in outlines.indices where distance < strokeDistances[index + 1] { return index }
        return max(0, outlines.count - 1)
    }

    private func advanceOutline(_ distance: Double) {
        outlineDistance = min(totalOutlineLength, distance)
        if outlineFinished {
            cancelTouch()
            if lesson != nil { complete(trace: true) }
            else {
                publish()
                onEvent?(.cue(.ready))
            }
        }
    }

    private func advanceFill(_ distance: Double) {
        guard let selected, filledColors.count < plans.count else { return }
        let index = filledColors.count, length = plans[index].totalLength
        fillDistance = min(length, max(0, distance))
        guard fillDistance >= length - 0.000001 else { return }
        filledColors.append(selected)
        fillDistance = 0
        followTarget = 0
        let done = filledColors.count == plans.count
        let continues = !done && picture?.regions[index].color == picture?.regions[index + 1].color
        self.selected = continues ? selected : nil
        if !continues || mode == .follow { cancelTouch() }
        if done { complete(trace: false) }
        else {
            guideAge = 0
            publish()
            onEvent?(.cue(.ready))
        }
    }

    private func complete(trace: Bool) {
        cancelTouch()
        completionAge = 0
        publish()
        let session = generation
        onEvent?(.cue(.finish))
        guard generation == session else { return }
        onEvent?(trace ? .traceCompleted : .completed)
    }

    private func follow(_ point: PaintPoint) {
        let travel = point.distance(to: lastPoint)
        guard travel >= 0.2 else { return }
        if lesson == nil {
            let from = lastPoint
            lastPoint = point
            let tracing = !outlineFinished
            let index = tracing ? strokeIndex(outlineDistance) : filledColors.count
            let coverage = tracing ? outlineCoverage[index] : fillCoverage[index]
            guard coverage.mark(from: from, to: point) else { return }
            toolPosition = point
            movingPencil()
            if tracing {
                advanceOutline(strokeDistances[index] +
                    (coverage.complete ? 1 : coverage.progress) * outlines[index].totalLength)
            } else {
                advanceFill((coverage.complete ? 1 : coverage.progress) * plans[index].totalLength)
            }
            return
        }
        if !outlineFinished, !outlines.isEmpty {
            let index = strokeIndex(max(outlineDistance, followTarget))
            let start = strokeDistances[index]
            if !orientedLoops.contains(index), abs(max(outlineDistance, followTarget) - start) < 0.000001,
               let loop = outlines[index].orientedLoop(start: lastPoint, toward: point) {
                outlines[index] = loop
                orientedLoops.insert(index)
                measureOutlines()
            }
        }
        lastPoint = point
        let tracing = !outlineFinished
        let drawn = drawnDistance, from = max(drawn, followTarget)
        let index = tracing ? strokeIndex(from) : 0
        let end = tracing ? strokeDistances[index + 1] : plans[filledColors.count].pocketEnd(from)
        let limit = min(end, from + travel * 1.65, drawn + 32)
        guard limit > from else { return }
        func locate(_ distance: Double) -> PaintPoint {
            tracing ? outlines[index].sample(distance - strokeDistances[index]).point :
                plans[filledColors.count].sample(distance)
        }
        var previous = locate(from)
        var bestError = point.distance(to: previous)
        guard bestError <= 54 else { return }
        var best = from, segmentStart = from
        while segmentStart < limit {
            let candidate = min(segmentStart + 2, limit), current = locate(candidate)
            let dx = current.x - previous.x, dy = current.y - previous.y
            let squared = dx*dx + dy*dy
            if squared > 0 {
                let fraction = min(1, max(0, ((point.x - previous.x) * dx + (point.y - previous.y) * dy) / squared))
                let error = point.distance(to: previous.interpolated(to: current, fraction: fraction))
                if error < bestError {
                    bestError = error
                    best = segmentStart + (candidate - segmentStart) * fraction
                }
            }
            previous = current
            segmentStart = candidate
        }
        if end - best < (lesson == nil ? 3 : 9), best > from { best = end }
        guard best > from else { return }
        followTarget = best
        movingPencil()
    }

    private func movingPencil() {
        pencilRemaining = 160
        setPencil(true)
    }

    private func setPencil(_ active: Bool) {
        guard pencilActive != active else { return }
        pencilActive = active
        onEvent?(.pencil(active))
    }

    private func publish(error: String? = nil) {
        let freehand = lesson == nil && mode == .freehand
        let traceComplete = lesson != nil && outlineFinished
        let done = traceComplete || (picture != nil && (freehand ? freehandDone : filledColors.count == plans.count && outlineFinished))
        let choosing = lesson == nil && !freehand && outlineFinished && !done && selected == nil
        let hint: String
        if let error { hint = error }
        else if done { hint = "Picture complete!" }
        else if freehand { hint = erasing ? "Erase with your finger" : "Draw with your finger" }
        else if choosing { hint = "Pick a color" }
        else if mode == .follow {
            hint = lesson != nil ? "Follow the outline" :
                outlineFinished ? "Color the highlighted area" : "Draw on the dotted outline"
        }
        else { hint = outlineFinished ? "Touch and hold to paint" : "Touch and hold to draw" }
        let value = BoardStatus(choosing: choosing, done: done, traceComplete: traceComplete,
            freehand: freehand, erasing: erasing, selected: selected,
            suggested: lesson == nil && filledColors.count < (picture?.regions.count ?? 0) ?
                picture?.regions[filledColors.count].color : nil, hint: hint)
        if status != value { status = value }
        onFrame?()
    }
}
