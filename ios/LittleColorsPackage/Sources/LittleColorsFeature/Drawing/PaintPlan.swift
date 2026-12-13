import Foundation

final class TargetCoverage {
    struct Cell {
        let from: PaintPoint
        let to: PaintPoint
        let length: Double
        var covered = false
    }
    private(set) var cells: [Cell]
    let radius: Double
    private let totalLength: Double
    private var coveredLength = 0.0
    var progress: Double { totalLength > 0 ? coveredLength / totalLength : 0 }
    var complete: Bool { progress >= 0.9 }
    var guide: PaintPoint? { cells.first { !$0.covered }?.from }

    init(segments: [(PaintPoint, PaintPoint)], radius: Double) {
        self.radius = radius
        cells = segments.flatMap { from, to in
            let length = from.distance(to: to), count = max(1, Int(ceil(length / 4)))
            return (0..<count).map { index in
                Cell(from: from.interpolated(to: to, fraction: Double(index) / Double(count)),
                     to: from.interpolated(to: to, fraction: Double(index + 1) / Double(count)),
                     length: max(length, 0.001) / Double(count))
            }
        }
        totalLength = cells.reduce(0) { $0 + $1.length }
    }

    @discardableResult
    func mark(from: PaintPoint, to: PaintPoint) -> Bool {
        let dx = to.x - from.x, dy = to.y - from.y, squared = dx * dx + dy * dy
        guard squared >= 0.04 else { return false }
        var changed = false
        for index in cells.indices where !cells[index].covered {
            let cell = cells[index]
            let x = (cell.from.x + cell.to.x) / 2, y = (cell.from.y + cell.to.y) / 2
            let t = min(1, max(0, ((x - from.x) * dx + (y - from.y) * dy) / squared))
            guard hypot(x - from.x - t * dx, y - from.y - t * dy) <= radius else { continue }
            cells[index].covered = true
            coveredLength += cell.length
            changed = true
        }
        return changed
    }
}

struct PaintSegment {
    let from: PaintPoint
    let to: PaintPoint
    let length: Double
    let cumStart: Double
    let cumEnd: Double
    let brushWidth: Double
    let connectedFromPrev: Bool
    let pocketIndex: Int
}

struct PaintFillPlan {
    let segments: [PaintSegment]
    let pocketEnds: [Double]
    let totalLength: Double
    let brushWidth: Double

    func sample(_ distance: Double) -> PaintPoint {
        guard let first = segments.first, let last = segments.last else { return PaintPoint(x: 0, y: 0) }
        if distance <= 0 { return first.from }
        if distance >= totalLength { return last.to }
        var low = 0, high = segments.count - 1
        while low < high {
            let middle = (low + high) / 2
            if segments[middle].cumEnd < distance { low = middle + 1 } else { high = middle }
        }
        let segment = segments[low]
        return segment.from.interpolated(to: segment.to,
            fraction: min(1, max(0, (distance - segment.cumStart) / segment.length)))
    }

    func pocketEnd(_ distance: Double) -> Double {
        pocketEnds.first { distance < $0 - 0.0001 } ?? totalLength
    }
}

// Keep subdivision, row ordering and turn tests aligned with the pinned web sampler.
func buildPaintPlan(_ region: PaintGeometry, occluders: [PaintGeometry] = [], tilt: Double = 0.28) -> PaintFillPlan {
    let skewed = region.skewed(-tilt), upper = occluders.map { $0.skewed(-tilt) }
    let rowCount = max(3, Int(ceil(skewed.height / 10.5)))
    let step = skewed.height / Double(rowCount), brushWidth = max(11, step * 1.75)
    struct Span {
        let row: Int
        let y: Double
        let left: Double
        let right: Double
    }
    final class Pocket {
        var spans: [Span]
        init(_ span: Span) { spans = [span] }
    }
    var pockets: [Pocket] = [], active: [Pocket] = []
    func board(_ x: Double, _ y: Double) -> PaintPoint { PaintPoint(x: x, y: y + x * tilt) }
    for row in 0..<rowCount {
        let y = skewed.top + (Double(row) + 0.5) * step
        let cuts = upper.flatMap { occluder in
            occluder.intervals(at: y).map { span in
                let shrink = min(1.2, (span.right - span.left) * 0.15)
                return PaintInterval(left: span.left + shrink, right: span.right - shrink)
            }
        }
        let spans: [Span] = subtractPaintIntervals(skewed.intervals(at: y), cuts: cuts).compactMap { span in
            let width = span.right - span.left
            guard width >= 1.2 else { return nil }
            let inset = min(2.2, width * 0.25)
            return Span(row: row, y: y, left: span.left + inset, right: span.right - inset)
        }
        var next: [Pocket] = [], used: Set<ObjectIdentifier> = []
        for span in spans {
            var best: Pocket?, bestOverlap = 0.0
            for pocket in active where !used.contains(ObjectIdentifier(pocket)) {
                guard let last = pocket.spans.last, last.row == row - 1 else { continue }
                let overlap = min(span.right, last.right) - max(span.left, last.left)
                let midpoint = board((max(span.left, last.left) + min(span.right, last.right)) / 2, (span.y + last.y) / 2)
                if overlap > -2, overlap >= bestOverlap, region.contains(midpoint) {
                    best = pocket
                    bestOverlap = overlap
                }
            }
            if let best {
                used.insert(ObjectIdentifier(best))
                best.spans.append(span)
                next.append(best)
            } else {
                let created = Pocket(span)
                pockets.append(created)
                next.append(created)
            }
        }
        active = next
    }
    pockets.sort {
        let a = $0.spans[0], b = $1.spans[0]
        return a.row == b.row ? a.left < b.left : a.row < b.row
    }
    var segments: [PaintSegment] = [], ends: [Double] = [], cumulative = 0.0
    func push(_ from: PaintPoint, _ to: PaintPoint, _ connected: Bool, _ pocket: Int) {
        let length = max(0.5, from.distance(to: to))
        segments.append(PaintSegment(from: from, to: to, length: length,
            cumStart: cumulative, cumEnd: cumulative + length, brushWidth: brushWidth,
            connectedFromPrev: connected, pocketIndex: pocket))
        cumulative += length
    }
    for (index, pocket) in pockets.enumerated() {
        var previous: PaintPoint?
        for (row, span) in pocket.spans.enumerated() {
            let start = board(row.isMultiple(of: 2) ? span.left : span.right, span.y)
            let end = board(row.isMultiple(of: 2) ? span.right : span.left, span.y)
            var connected = false
            if let previous, previous.distance(to: start) <= step * 2.4 {
                connected = [0.3, 0.5, 0.7].allSatisfy {
                    let point = previous.interpolated(to: start, fraction: $0)
                    return region.contains(point) && !occluders.contains { $0.contains(point) }
                }
                if connected { push(previous, start, true, index) }
            }
            push(start, end, connected, index)
            previous = end
        }
        ends.append(cumulative)
    }
    if segments.isEmpty {
        let y = skewed.top + skewed.height * 0.5
        let point: PaintPoint
        if let span = skewed.intervals(at: y).first { point = board((span.left + span.right) * 0.5, y) }
        else { point = PaintPoint(x: region.left + region.width * 0.5, y: region.top + region.height * 0.5) }
        push(point, PaintPoint(x: point.x + 0.5, y: point.y), false, 0)
        ends.append(cumulative)
    }
    return PaintFillPlan(segments: segments, pocketEnds: ends, totalLength: max(0.5, cumulative), brushWidth: brushWidth)
}
