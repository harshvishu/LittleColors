import CoreText
import UIKit

@MainActor
enum LearningRevealRenderer {
    static func render(lesson: LearningLesson, dark: Bool, width: Int, height: Int) throws -> RasterArtwork {
        guard width > 24, height > 94, width <= 8192, height <= 8192,
              (1...10).contains(lesson.count) else { throw DrawingError.invalidSnapshot }
        let artwork = try DrawingArtwork(lesson.illustration)
        let inner = CGRect(x: 12, y: 12, width: width - 24, height: height - 24)
        let columns = min(lesson.count, width >= height ? 5 : 3)
        let rows = (lesson.count + columns - 1) / columns
        let objectAreaHeight = inner.height - 70
        let edge = min(inner.width / CGFloat(columns), objectAreaHeight / CGFloat(rows))
        let objectHeight = edge * 0.94
        let top = inner.minY + (objectAreaHeight - objectHeight * CGFloat(rows)) / 2
        var rgba = Data(count: width * height * 4)
        let rendered = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return false
            }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.setFillColor(ArtworkColor(argb: dark ? 0xff2b253c : 0xfffffdf8).uiColor.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for row in 0..<rows {
                let count = min(columns, lesson.count - row * columns)
                let left = inner.midX - CGFloat(count) * edge / 2
                for column in 0..<count {
                    let rect = CGRect(x: left + CGFloat(column) * edge,
                                      y: top + CGFloat(row) * objectHeight,
                                      width: edge, height: objectHeight)
                    context.saveGState()
                    context.clip(to: rect)
                    context.translateBy(x: rect.minX, y: rect.minY)
                    DrawingRenderer.thumbnail(artwork, picture: lesson.illustration,
                        context: context, size: rect.size, dark: dark)
                    context.restoreGState()
                }
            }
            drawCaption(lesson.revealCaption, dark: dark, context: context,
                rect: CGRect(x: inner.minX, y: inner.maxY - 44, width: inner.width, height: 44))
            return true
        }
        guard rendered else { throw DrawingError.invalidSnapshot }
        return RasterArtwork(width: width, height: height, rgba: rgba)
    }

    private static func drawCaption(_ text: String, dark: Bool, context: CGContext, rect: CGRect) {
        let system = UIFont.systemFont(ofSize: 28, weight: .heavy)
        let descriptor = system.fontDescriptor.withDesign(.rounded) ?? system.fontDescriptor
        let color = ArtworkColor(argb: dark ? 0xfff0ebf8 : 0xff302940).uiColor
        func line(fontSize: CGFloat) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                .font: UIFont(descriptor: descriptor, size: fontSize),
                .foregroundColor: color,
            ]))
        }
        var caption = line(fontSize: 28)
        let fullWidth = CTLineGetTypographicBounds(caption, nil, nil, nil)
        if fullWidth > rect.width {
            caption = line(fontSize: 28 * max(0.6, rect.width / fullWidth))
        }
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let lineWidth = CTLineGetTypographicBounds(caption, &ascent, &descent, nil)
        context.saveGState()
        context.clip(to: rect)
        context.textMatrix = .identity
        context.translateBy(x: rect.midX - lineWidth / 2, y: rect.midY + (ascent - descent) / 2)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(caption, context)
        context.restoreGState()
    }
}
