import Foundation

struct PaintPoint: Equatable, Sendable {
    var x: Double
    var y: Double

    func distance(to other: PaintPoint) -> Double { hypot(other.x - x, other.y - y) }
    func interpolated(to other: PaintPoint, fraction: Double) -> PaintPoint {
        PaintPoint(x: x + (other.x - x) * fraction, y: y + (other.y - y) * fraction)
    }
}

enum DrawingError: LocalizedError {
    case invalidPath(String)
    case invalidSnapshot

    var errorDescription: String? {
        switch self {
        case .invalidPath(let command): "Invalid artwork command: \(command)"
        case .invalidSnapshot: "Could not capture the drawing"
        }
    }
}

enum VectorCommand {
    case move(PaintPoint), line(PaintPoint), quad(PaintPoint, PaintPoint)
    case cubic(PaintPoint, PaintPoint, PaintPoint), close
}

struct PaintContour {
    let points: [PaintPoint]
    let cumulative: [Double]
    let length: Double
    let closed: Bool

    init(points: [PaintPoint], closed: Bool) {
        var points = points
        if closed, let first = points.first, let last = points.last,
           first.distance(to: last) > 0.0001 { points.append(first) }
        var cumulative = Array(repeating: 0.0, count: points.count)
        if points.count > 1 {
            for index in 1..<points.count {
                cumulative[index] = cumulative[index - 1] + points[index - 1].distance(to: points[index])
            }
        }
        self.points = points
        self.cumulative = cumulative
        length = cumulative.last ?? 0
        self.closed = closed
    }

    func sample(_ distance: Double) -> (point: PaintPoint, tangent: PaintPoint) {
        guard let first = points.first else { return (PaintPoint(x: 0, y: 0), PaintPoint(x: 1, y: 0)) }
        guard points.count > 1, length > 0 else { return (first, PaintPoint(x: 1, y: 0)) }
        let distance = min(length, max(0, distance))
        var low = 0, high = points.count - 2
        while low < high {
            let middle = (low + high + 1) / 2
            if cumulative[middle] <= distance { low = middle } else { high = middle - 1 }
        }
        let a = points[low], b = points[low + 1]
        let length = cumulative[low + 1] - cumulative[low]
        let fraction = length > 0.000001 ? min(1, max(0, (distance - cumulative[low]) / length)) : 0
        let magnitude = max(a.distance(to: b), Double.leastNonzeroMagnitude)
        return (a.interpolated(to: b, fraction: fraction),
                PaintPoint(x: (b.x - a.x) / magnitude, y: (b.y - a.y) / magnitude))
    }

    func prefix(_ distance: Double) -> [PaintPoint] {
        guard distance > 0, let first = points.first else { return [] }
        if distance >= length { return points }
        var result = [first]
        for index in 1..<points.count {
            if cumulative[index] < distance { result.append(points[index]) }
            else {
                result.append(sample(distance).point)
                break
            }
        }
        return result
    }
}

struct PaintGeometry {
    let contours: [PaintContour]
    let commands: [VectorCommand]
    let totalLength: Double
    let isClosed: Bool
    let left: Double
    let right: Double
    let top: Double
    let bottom: Double
    var width: Double { max(0.001, right - left) }
    var height: Double { max(0.001, bottom - top) }

    init(contours: [PaintContour], commands: [VectorCommand] = []) {
        self.contours = contours
        self.commands = commands
        totalLength = contours.reduce(0) { $0 + $1.length }
        let points = contours.flatMap(\.points)
        left = points.map(\.x).min() ?? 0
        right = points.map(\.x).max() ?? 0
        top = points.map(\.y).min() ?? 0
        bottom = points.map(\.y).max() ?? 0
        if let contour = contours.first, contours.count == 1 {
            isClosed = contour.closed || (contour.points.count > 2 &&
                contour.points[0].distance(to: contour.points[contour.points.count - 1]) < 1.5)
        } else { isClosed = false }
    }

    init(_ raw: String) throws {
        let tokens = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        var index = 0
        func number() throws -> Double {
            guard index < tokens.count, let value = Double(tokens[index]), value.isFinite else {
                throw DrawingError.invalidPath(index < tokens.count ? tokens[index] : "end of path")
            }
            index += 1
            return value
        }
        func point() throws -> PaintPoint { try PaintPoint(x: number(), y: number()) }
        var contours: [PaintContour] = [], commands: [VectorCommand] = []
        var points: [PaintPoint] = []
        var current = PaintPoint(x: 0, y: 0), start = current
        func flush(_ closed: Bool) {
            if !points.isEmpty {
                contours.append(PaintContour(points: points, closed: closed))
                points = []
            }
        }
        while index < tokens.count {
            let command = tokens[index]
            index += 1
            switch command {
            case "M":
                flush(false)
                current = try point()
                start = current
                points = [current]
                commands.append(.move(current))
            case "L":
                if points.isEmpty { points.append(current) }
                current = try point()
                points.append(current)
                commands.append(.line(current))
            case "Q":
                let a = current, b = try point(), c = try point()
                let count = max(6, min(48, Int(ceil((a.distance(to: b) + b.distance(to: c)) / 3))))
                for step in 1...count {
                    let t = Double(step) / Double(count), u = 1 - t
                    points.append(PaintPoint(x: u*u*a.x + 2*u*t*b.x + t*t*c.x,
                                             y: u*u*a.y + 2*u*t*b.y + t*t*c.y))
                }
                commands.append(.quad(b, c))
                current = c
            case "C":
                let a = current, b = try point(), c = try point(), d = try point()
                let count = max(8, min(64, Int(ceil((a.distance(to: b) + b.distance(to: c) + c.distance(to: d)) / 3))))
                for step in 1...count {
                    let t = Double(step) / Double(count), u = 1 - t
                    points.append(PaintPoint(x: u*u*u*a.x + 3*u*u*t*b.x + 3*u*t*t*c.x + t*t*t*d.x,
                                             y: u*u*u*a.y + 3*u*u*t*b.y + 3*u*t*t*c.y + t*t*t*d.y))
                }
                commands.append(.cubic(b, c, d))
                current = d
            case "Z":
                flush(true)
                commands.append(.close)
                current = start
            default: throw DrawingError.invalidPath(command)
            }
        }
        flush(false)
        self.init(contours: contours, commands: commands)
    }

    func skewed(_ tilt: Double) -> PaintGeometry {
        PaintGeometry(contours: contours.map {
            PaintContour(points: $0.points.map { PaintPoint(x: $0.x, y: $0.y + tilt * $0.x) }, closed: $0.closed)
        })
    }

    func sample(_ distance: Double) -> (point: PaintPoint, tangent: PaintPoint) {
        var remaining = min(totalLength, max(0, distance))
        for (index, contour) in contours.enumerated() {
            if remaining <= contour.length || index == contours.count - 1 { return contour.sample(remaining) }
            remaining -= contour.length
        }
        return (PaintPoint(x: 0, y: 0), PaintPoint(x: 1, y: 0))
    }

    func intervals(at y: Double) -> [PaintInterval] {
        var xs: [Double] = []
        for contour in contours where contour.points.count > 1 {
            for index in 0..<(contour.points.count - 1) {
                let a = contour.points[index], b = contour.points[index + 1]
                if (a.y <= y && b.y > y) || (b.y <= y && a.y > y) {
                    xs.append(a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x))
                }
            }
        }
        xs.sort()
        return stride(from: 0, to: max(0, xs.count - 1), by: 2).compactMap {
            xs[$0 + 1] - xs[$0] > 0.0001 ? PaintInterval(left: xs[$0], right: xs[$0 + 1]) : nil
        }
    }

    func contains(_ point: PaintPoint) -> Bool {
        guard point.x >= left - 0.001, point.x <= right + 0.001,
              point.y >= top - 0.001, point.y <= bottom + 0.001 else { return false }
        var inside = false
        for contour in contours where contour.points.count > 1 {
            for index in 0..<(contour.points.count - 1) {
                let a = contour.points[index], b = contour.points[index + 1]
                if (a.y > point.y) != (b.y > point.y) {
                    if point.x < a.x + (point.y - a.y) * (b.x - a.x) / (b.y - a.y) { inside.toggle() }
                }
            }
        }
        return inside
    }

    func orientedLoop(start: PaintPoint, toward point: PaintPoint, radius: Double = 54) -> PaintGeometry? {
        guard isClosed, totalLength > 0 else { return nil }
        let count = max(12, Int(ceil(totalLength / 2)))
        var closest = 0, error = Double.infinity
        for index in 0..<count {
            let separation = sample(totalLength * Double(index) / Double(count)).point.distance(to: start)
            if separation < error { closest = index; error = separation }
        }
        guard error <= radius else { return nil }
        let tangent = sample(totalLength * Double(closest) / Double(count)).tangent
        let direction = (point.x - start.x) * tangent.x + (point.y - start.y) * tangent.y >= 0 ? 1 : -1
        let points = (0..<count).map { index in
            sample(totalLength * Double((closest + direction * index + count) % count) / Double(count)).point
        }
        return PaintGeometry(contours: [PaintContour(points: points, closed: true)])
    }
}

struct PaintInterval {
    let left: Double
    let right: Double
}

func subtractPaintIntervals(_ base: [PaintInterval], cuts: [PaintInterval]) -> [PaintInterval] {
    var current = base
    for cut in cuts where cut.right > cut.left {
        current = current.flatMap { span in
            if cut.right <= span.left || cut.left >= span.right { return [span] }
            var result: [PaintInterval] = []
            if cut.left > span.left { result.append(PaintInterval(left: span.left, right: cut.left)) }
            if cut.right < span.right { result.append(PaintInterval(left: cut.right, right: span.right)) }
            return result
        }
    }
    return current
}
