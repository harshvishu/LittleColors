import UIKit

extension PaintPoint {
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

extension PaintGeometry {
    var cgPath: CGPath {
        let path = CGMutablePath()
        if commands.isEmpty {
            for contour in contours {
                guard let first = contour.points.first else { continue }
                path.move(to: first.cgPoint)
                for point in contour.points.dropFirst() { path.addLine(to: point.cgPoint) }
                if contour.closed { path.closeSubpath() }
            }
        } else {
            for command in commands {
                switch command {
                case .move(let point): path.move(to: point.cgPoint)
                case .line(let point): path.addLine(to: point.cgPoint)
                case .quad(let control, let end): path.addQuadCurve(to: end.cgPoint, control: control.cgPoint)
                case .cubic(let a, let b, let end): path.addCurve(to: end.cgPoint, control1: a.cgPoint, control2: b.cgPoint)
                case .close: path.closeSubpath()
                }
            }
        }
        return path
    }

    func prefixPath(_ distance: Double) -> CGPath {
        let path = CGMutablePath()
        var remaining = distance
        for contour in contours {
            guard remaining > 0 else { break }
            let points = contour.prefix(remaining)
            if let first = points.first {
                path.move(to: first.cgPoint)
                for point in points.dropFirst() { path.addLine(to: point.cgPoint) }
            }
            remaining -= contour.length
        }
        return path
    }
}

struct DrawingArtwork {
    let regions: [PaintGeometry]
    let paths: [CGPath]
    let marks: [(ArtworkColor, CGPath)]

    init(_ picture: ColoringPicture) throws {
        regions = try picture.regions.map { try PaintGeometry($0.path) }
        paths = regions.map(\.cgPath)
        marks = try picture.marks.map { ($0.color, try PaintGeometry($0.path).cgPath) }
    }
}

struct DrawingTransform {
    let scale: CGFloat
    let left: CGFloat
    let top: CGFloat

    init(size: CGSize) {
        scale = max(0.001, min(size.width / 300, size.height / 288))
        left = (size.width - 320 * scale) / 2
        top = (size.height - 300 * scale) / 2
    }

    func boardPoint(_ point: CGPoint) -> PaintPoint {
        PaintPoint(x: (point.x - left) / scale, y: (point.y - top) / scale)
    }

    func apply(to context: CGContext) {
        context.translateBy(x: left, y: top)
        context.scaleBy(x: scale, y: scale)
    }
}

@MainActor
enum DrawingRenderer {
    static let ink = UIColor(red: 48/255, green: 41/255, blue: 64/255, alpha: 1)
    static let eraserDiameter = 19.0
    private static let fallback = ArtworkColor(argb: 0xfffa7481)

    static func snapshot(engine: DrawingEngine, width: Int, height: Int, dark: Bool) throws -> RasterArtwork {
        guard width > 0, height > 0, width <= 8192, height <= 8192,
              width <= Int.max / max(1, height) / 4 else { throw DrawingError.invalidSnapshot }
        var bytes = Data(count: width * height * 4)
        let rendered = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return false
            }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            draw(engine: engine, context: context, size: CGSize(width: width, height: height),
                 dark: dark, decorations: false)
            return true
        }
        guard rendered else { throw DrawingError.invalidSnapshot }
        return RasterArtwork(width: width, height: height, rgba: bytes)
    }

    static func paper(dark: Bool) -> UIColor {
        color(dark ? 0xff263348 : 0xfffffefa)
    }

    static func draw(engine: DrawingEngine, context c: CGContext, size: CGSize, dark: Bool, decorations: Bool = true) {
        c.saveGState()
        c.setFillColor(paper(dark: dark).cgColor)
        c.fill(CGRect(origin: .zero, size: size))
        DrawingTransform(size: size).apply(to: c)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        guard let artwork = engine.artwork else { c.restoreGState(); return }
        let boardInk = color(dark ? 0xfff3f5f7 : 0xff18243a)
        if engine.lesson != nil {
            let lessonInk = color(dark ? 0xffa9b8ff : 0xff2d4fce)
            for outline in engine.outlines {
                stroke(outline.cgPath, c, color: color(dark ? 0xff8291a6 : 0xff7d899a), width: 4, dotted: true)
            }
            outlineProgress(engine, c, color: lessonInk, width: 12)
            if decorations, !engine.status.done {
                crayon(c, at: engine.outlineTip(), color: lessonInk, variant: 1)
                finger(engine, c, dark: dark)
            }
            c.restoreGState()
            return
        }
        if decorations, engine.status.done { bounce(c, age: engine.completionAge, freehand: engine.status.freehand) }
        if engine.status.done, !engine.status.freehand {
            illustration(artwork, c, colors: engine.filledColors, ink: boardInk)
        } else {
            for (index, path) in artwork.paths.enumerated() {
                let fill: UIColor
                if index < engine.filledColors.count { fill = engine.filledColors[index].uiColor }
                else if !engine.status.freehand, engine.outlineDistance >= engine.totalOutlineLength,
                        index == engine.filledColors.count {
                    fill = color(dark ? 0xff35455d : 0xfffff1d6)
                } else { fill = color(dark ? 0xff263348 : 0xffffffff) }
                c.setFillColor(fill.cgColor)
                c.addPath(path)
                c.drawPath(using: .eoFill)
                if !engine.status.freehand, index == engine.filledColors.count, engine.fillDistance > 0,
                   let selected = engine.status.selected {
                    if engine.mode == .follow {
                        c.saveGState()
                        c.addPath(path)
                        c.clip(using: .evenOdd)
                        covered(engine.fillCoverage[index], c, color: selected.uiColor, width: engine.fillCoverage[index].radius * 2)
                        c.restoreGState()
                    } else {
                        paint(c, path: path, plan: engine.plans[index], distance: engine.fillDistance, color: selected.uiColor)
                    }
                }
            }
            if engine.status.freehand || engine.outlineDistance >= engine.totalOutlineLength {
                c.saveGState()
                if !engine.status.freehand {
                    for path in artwork.paths.dropFirst(engine.filledColors.count) {
                        c.addRect(CGRect(x: -2048, y: -2048, width: 4096, height: 4096))
                        c.addPath(path)
                        c.clip(using: .evenOdd)
                    }
                }
                marks(artwork, c)
                c.restoreGState()
            }
            for path in artwork.paths {
                stroke(path, c, color: color(dark ? 0xff8291a6 : 0xff7d899a), width: 2.6,
                       dotted: !engine.status.freehand)
            }
            if engine.status.freehand { freehand(engine, c) }
            else { outlineProgress(engine, c, color: boardInk, width: 4.8) }
        }
        if engine.status.done { sparkles(c) }
        if decorations, !engine.status.done {
            if engine.status.freehand {
                if let point = engine.toolPosition {
                    if engine.status.erasing { eraser(c, at: point, active: engine.isTouchActive, dark: dark) }
                    else { crayon(c, at: point, color: (engine.status.selected ?? fallback).uiColor, variant: engine.strokes.count % 3) }
                }
            } else if engine.outlineDistance < engine.totalOutlineLength || engine.status.selected != nil {
                let tracing = engine.outlineDistance < engine.totalOutlineLength
                let point = engine.mode == .follow ? engine.toolPosition ?? engine.guidePoint() :
                    tracing ? engine.outlineTip() : engine.plans[engine.filledColors.count].sample(engine.fillDistance)
                crayon(c, at: point, color: (engine.status.selected ?? fallback).uiColor, variant: engine.filledColors.count % 3)
            }
            finger(engine, c, dark: dark)
        }
        c.restoreGState()
    }

    static func thumbnail(_ artwork: DrawingArtwork, picture: ColoringPicture, context c: CGContext, size: CGSize, dark: Bool) {
        c.saveGState()
        DrawingTransform(size: size).apply(to: c)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        illustration(artwork, c, colors: picture.regions.map(\.color), ink: color(dark ? 0xfff3f5f7 : 0xff18243a))
        c.restoreGState()
    }

    private static func illustration(_ artwork: DrawingArtwork, _ c: CGContext, colors: [ArtworkColor], ink: UIColor) {
        for (index, path) in artwork.paths.enumerated() {
            c.setFillColor((index < colors.count ? colors[index] : fallback).uiColor.cgColor)
            c.addPath(path)
            c.drawPath(using: .eoFill)
        }
        marks(artwork, c)
        for path in artwork.paths { stroke(path, c, color: ink, width: 4.8) }
    }

    private static func marks(_ artwork: DrawingArtwork, _ c: CGContext) {
        for (color, path) in artwork.marks {
            c.setFillColor(color.uiColor.cgColor)
            c.addPath(path)
            c.drawPath(using: .eoFill)
        }
    }

    private static func outlineProgress(_ engine: DrawingEngine, _ c: CGContext, color: UIColor, width: CGFloat) {
        var remaining = engine.outlineDistance
        for (index, path) in engine.outlines.enumerated() {
            if engine.mode == .follow, engine.lesson == nil, remaining < path.totalLength {
                covered(engine.outlineCoverage[index], c, color: color, width: width)
            } else if remaining > 0 {
                stroke(remaining >= path.totalLength ? path.cgPath : path.prefixPath(remaining), c, color: color, width: width)
            }
            remaining -= path.totalLength
        }
    }

    private static func covered(_ coverage: TargetCoverage, _ c: CGContext, color: UIColor, width: CGFloat) {
        c.setStrokeColor(color.cgColor)
        c.setLineWidth(width)
        c.setLineDash(phase: 0, lengths: [])
        c.beginPath()
        for cell in coverage.cells where cell.covered {
            c.move(to: cell.from.cgPoint)
            c.addLine(to: cell.to.cgPoint)
        }
        c.strokePath()
    }

    private static func paint(_ c: CGContext, path: CGPath, plan: PaintFillPlan, distance: Double, color: UIColor) {
        c.saveGState()
        c.addPath(path)
        c.clip(using: .evenOdd)
        c.setStrokeColor(color.cgColor)
        c.setFillColor(color.cgColor)
        c.setLineWidth(plan.brushWidth)
        var open = false
        c.beginPath()
        for segment in plan.segments where segment.cumStart < distance {
            if !segment.connectedFromPrev || !open {
                if open { c.strokePath() }
                c.move(to: segment.from.cgPoint)
                open = true
            }
            let fraction = min(1, max(0, (distance - segment.cumStart) / segment.length))
            c.addLine(to: segment.from.interpolated(to: segment.to, fraction: fraction).cgPoint)
            if fraction < 1 { break }
        }
        if open { c.strokePath() }
        let point = plan.sample(distance)
        circle(c, at: point, radius: plan.brushWidth / 2, color: color)
        c.restoreGState()
    }

    private static func freehand(_ engine: DrawingEngine, _ c: CGContext) {
        // Erasing clears only this transparent ink layer, never the illustration beneath it.
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        for stroke in engine.strokes {
            guard let first = stroke.points.first else { continue }
            c.setBlendMode(stroke.erase ? .clear : .normal)
            let width = stroke.erase ? eraserDiameter : 5.5
            c.setStrokeColor(stroke.color.uiColor.cgColor)
            c.setFillColor(stroke.color.uiColor.cgColor)
            c.setLineWidth(width)
            if stroke.points.count == 1 { circle(c, at: first, radius: width / 2, color: stroke.color.uiColor) }
            else {
                c.beginPath()
                c.move(to: first.cgPoint)
                for point in stroke.points.dropFirst() { c.addLine(to: point.cgPoint) }
                c.strokePath()
            }
        }
        c.setBlendMode(.normal)
        c.endTransparencyLayer()
    }

    private static func stroke(_ path: CGPath, _ c: CGContext, color: UIColor, width: CGFloat, dotted: Bool = false) {
        c.setStrokeColor(color.cgColor)
        c.setLineWidth(width)
        c.setLineDash(phase: 0, lengths: dotted ? [0.4, 6.2] : [])
        c.addPath(path)
        c.strokePath()
        c.setLineDash(phase: 0, lengths: [])
    }

    private static func crayon(_ c: CGContext, at point: PaintPoint?, color: UIColor, variant: Int) {
        guard let point else { return }
        c.saveGState()
        c.translateBy(x: point.x, y: point.y)
        c.rotate(by: -.pi * 48 / 180)
        rounded(c, rect: CGRect(x: 7, y: -5.8, width: 36, height: 11.6), radius: 3, color: ink)
        rounded(c, rect: CGRect(x: 8, y: -4.8, width: 34, height: 9.6), radius: 2, color: color)
        polygon(c, points: [PaintPoint(x: 0, y: 0), PaintPoint(x: 9, y: -4.8), PaintPoint(x: 9, y: 4.8)], color: self.color(0xffffdea9))
        polygon(c, points: [PaintPoint(x: 0, y: 0), PaintPoint(x: 3.6, y: -2), PaintPoint(x: 3.6, y: 2)], color: color)
        c.setFillColor(UIColor.white.cgColor)
        c.fill(CGRect(x: 13, y: -4.7, width: 2, height: 9.4))
        switch variant {
        case 1:
            for x in [21.0, 35.0] { star(c, x: x, y: 0, size: 0.4, color: .white) }
            circle(c, at: PaintPoint(x: 42, y: 0), radius: 5, color: self.color(0xffffce55))
        case 2:
            for (index, color) in [UInt32(0xff58ca94), 0xff58bcf2, 0xffaf86ee, 0xffff995e].enumerated() {
                circle(c, at: PaintPoint(x: 19 + Double(index) * 7, y: 0), radius: 5.5, color: self.color(color))
            }
            circle(c, at: PaintPoint(x: 40, y: -2), radius: 1, color: ink)
        default:
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineWidth(2)
            for x in stride(from: 19.0, through: 36, by: 7) {
                c.move(to: CGPoint(x: x, y: 4))
                c.addLine(to: CGPoint(x: x + 4, y: -4))
                c.strokePath()
            }
        }
        c.restoreGState()
    }

    private static func eraser(_ c: CGContext, at point: PaintPoint, active: Bool, dark: Bool) {
        c.saveGState()
        c.translateBy(x: point.x, y: point.y)
        circle(c, at: PaintPoint(x: 0, y: 0), radius: eraserDiameter / 2,
               color: color(active ? 0x3dff9bb3 : 0x24302940))
        let ring = CGPath(ellipseIn: CGRect(x: -9.5, y: -9.5, width: 19, height: 19), transform: nil)
        stroke(ring, c, color: dark ? color(0xff121b2b) : .white, width: 2.6)
        stroke(ring, c, color: active ? color(dark ? 0xff8da2ff : 0xff3457e8) : color(dark ? 0xfff3f5f7 : 0xff18243a),
               width: 1.6, dotted: !active)
        c.rotate(by: -.pi * 40 / 180)
        c.translateBy(x: 5.2, y: 0)
        rounded(c, rect: CGRect(x: -1, y: -7.8, width: 30, height: 15.6), radius: 4.4, color: ink)
        rounded(c, rect: CGRect(x: 0.6, y: -6.2, width: 12, height: 12.4), radius: 3.2, color: color(0xffff9bb3))
        rounded(c, rect: CGRect(x: 13.6, y: -6.2, width: 13.8, height: 12.4), radius: 3, color: color(0xff63bef7))
        c.setFillColor(UIColor.white.cgColor)
        c.fill(CGRect(x: 11.4, y: -6.2, width: 2.6, height: 12.4))
        star(c, x: 20.6, y: 0, size: 0.32, color: .white)
        c.restoreGState()
    }

    private static func finger(_ engine: DrawingEngine, _ c: CGContext, dark: Bool) {
        guard !engine.isTouchActive, !engine.status.done, !engine.status.choosing,
              !engine.status.erasing, let point = engine.guidePoint(phase: (sin(engine.guideAge / 550) + 1) / 2) else { return }
        c.saveGState()
        c.translateBy(x: point.x, y: point.y)
        let pulse = 1 + sin(engine.guideAge / 220) * 0.15
        circle(c, at: PaintPoint(x: 0, y: 0), radius: 8 * pulse, color: color(0x447353ad))
        c.rotate(by: -.pi / 9)
        c.scaleBy(x: 0.65, y: 0.65)
        let hand = CGMutablePath()
        hand.move(to: CGPoint(x: -4, y: 14))
        hand.addLine(to: CGPoint(x: -4, y: 1))
        hand.addCurve(to: CGPoint(x: 4, y: 0), control1: CGPoint(x: -4, y: -4), control2: CGPoint(x: 3, y: -5))
        hand.addLine(to: CGPoint(x: 6, y: 12))
        hand.addQuadCurve(to: CGPoint(x: 13, y: 12), control: CGPoint(x: 9, y: 7))
        hand.addQuadCurve(to: CGPoint(x: 20, y: 15), control: CGPoint(x: 17, y: 9))
        hand.addQuadCurve(to: CGPoint(x: 27, y: 20), control: CGPoint(x: 27, y: 13))
        hand.addLine(to: CGPoint(x: 26, y: 32))
        hand.addQuadCurve(to: CGPoint(x: 13, y: 42), control: CGPoint(x: 24, y: 43))
        hand.addQuadCurve(to: CGPoint(x: 2, y: 36), control: CGPoint(x: 7, y: 42))
        hand.addLine(to: CGPoint(x: -10, y: 23))
        hand.addCurve(to: CGPoint(x: -6, y: 17), control1: CGPoint(x: -15, y: 17), control2: CGPoint(x: -10, y: 13))
        hand.addLine(to: CGPoint(x: -3, y: 20))
        hand.closeSubpath()
        c.addPath(hand)
        c.setFillColor(color(0xffffdea9).cgColor)
        c.fillPath()
        stroke(hand, c, color: dark ? .white : ink, width: 2.4)
        c.restoreGState()
    }

    private static func bounce(_ c: CGContext, age: Double, freehand: Bool) {
        guard age < 420 else { return }
        let progress = age / 420
        let pop = 1 + (freehand ? 0.08 : 0.1) * sin(.pi * progress) * exp(-progress * 1.4)
        let wiggle = (freehand ? 0.045 : 0.055) * sin(progress * .pi * 3) * (1 - progress)
        c.translateBy(x: 160, y: 150)
        c.rotate(by: wiggle)
        c.scaleBy(x: pop, y: pop)
        c.translateBy(x: -160, y: -150)
    }

    private static func sparkles(_ c: CGContext) {
        for (index, point) in [PaintPoint(x: 45, y: 105), PaintPoint(x: 59, y: 86),
                               PaintPoint(x: 260, y: 175), PaintPoint(x: 274, y: 193)].enumerated() {
            star(c, x: point.x, y: point.y, size: index.isMultiple(of: 2) ? 1.15 : 0.55,
                 color: color(index.isMultiple(of: 2) ? 0xffffbf46 : 0xffaf86ee))
        }
    }

    private static func star(_ c: CGContext, x: Double, y: Double, size: Double, color: UIColor) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.scaleBy(x: size, y: size)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -9))
        path.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 1, y: -1))
        path.addQuadCurve(to: CGPoint(x: 0, y: 9), control: CGPoint(x: 1, y: 1))
        path.addQuadCurve(to: CGPoint(x: -7, y: 0), control: CGPoint(x: -1, y: 1))
        path.addQuadCurve(to: CGPoint(x: 0, y: -9), control: CGPoint(x: -1, y: -1))
        c.addPath(path)
        c.setFillColor(color.cgColor)
        c.fillPath()
        c.restoreGState()
    }

    private static func circle(_ c: CGContext, at point: PaintPoint, radius: Double, color: UIColor) {
        c.setFillColor(color.cgColor)
        c.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func polygon(_ c: CGContext, points: [PaintPoint], color: UIColor) {
        guard let first = points.first else { return }
        c.move(to: first.cgPoint)
        for point in points.dropFirst() { c.addLine(to: point.cgPoint) }
        c.closePath()
        c.setFillColor(color.cgColor)
        c.fillPath()
    }

    private static func rounded(_ c: CGContext, rect: CGRect, radius: CGFloat, color: UIColor) {
        c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        c.setFillColor(color.cgColor)
        c.fillPath()
    }

    private static func color(_ argb: UInt32) -> UIColor { ArtworkColor(argb: argb).uiColor }
}
