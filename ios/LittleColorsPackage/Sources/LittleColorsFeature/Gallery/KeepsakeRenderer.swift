import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

enum KeepsakeRenderer {
    static func render(artwork: RasterArtwork, title: String, modeLabel: String,
                       date: Date, dark: Bool) throws -> Data {
        guard artwork.width > 0, artwork.height > 0,
              artwork.width <= Int.max / artwork.height / 4 else {
            throw GalleryError.invalidImage
        }
        let source = try artwork.cgImage()
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: 1080, height: 960, bitsPerComponent: 8,
                                      bytesPerRow: 1080 * 4, space: space,
                                      bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue |
                                        CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw GalleryError.storage("Could not allocate the keepsake canvas.")
        }
        context.translateBy(x: 0, y: 960)
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(color(dark ? 0x1b1726 : 0xf4eefb))
        context.fill(CGRect(x: 0, y: 0, width: 1080, height: 960))
        let glows: [(CGFloat, CGFloat, CGFloat, UInt32, CGFloat)] = dark
            ? [(160, 140, 340, 0x7d66ba, 0.2), (920, 180, 320, 0x4880b2, 0.16),
               (880, 820, 340, 0xa85c80, 0.14)]
            : [(160, 140, 340, 0xffbf46, 0.2), (920, 180, 320, 0x58bcf2, 0.18),
               (880, 820, 340, 0xfa7481, 0.16)]
        for (x, y, radius, rgb, alpha) in glows {
            guard let gradient = CGGradient(colorsSpace: space,
                                            colors: [color(rgb, alpha), color(rgb, 0)] as CFArray,
                                            locations: [0, 1]) else {
                throw GalleryError.storage("Could not render the keepsake background.")
            }
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: x, y: y), startRadius: 0,
                                       endCenter: CGPoint(x: x, y: y), endRadius: radius, options: [])
        }
        let card = CGPath(roundedRect: CGRect(x: 36, y: 36, width: 1008, height: 888),
                          cornerWidth: 40, cornerHeight: 40, transform: nil)
        context.addPath(card)
        context.setFillColor(color(dark ? 0x252035 : 0xfffdf8))
        context.fillPath()
        context.addPath(card)
        context.setStrokeColor(color(dark ? 0x3f3758 : 0xdfd4ec))
        context.setLineWidth(4)
        context.strokePath()

        let stage = CGRect(x: 60, y: 60, width: 960, height: 728)
        context.saveGState()
        context.addPath(CGPath(roundedRect: stage, cornerWidth: 28, cornerHeight: 28, transform: nil))
        context.setFillColor(color(dark ? 0x2b253c : 0xfffdf8))
        context.drawPath(using: .fill)
        context.addPath(CGPath(roundedRect: stage, cornerWidth: 28, cornerHeight: 28, transform: nil))
        context.clip()
        let scale = min((stage.width - 24) / CGFloat(source.width),
                        (stage.height - 24) / CGFloat(source.height))
        let size = CGSize(width: CGFloat(source.width) * scale, height: CGFloat(source.height) * scale)
        let target = CGRect(x: stage.midX - size.width / 2, y: stage.midY - size.height / 2,
                            width: size.width, height: size.height)
        context.interpolationQuality = .high
        // A CGImage has bottom-left drawing coordinates; the framing uses top-left coordinates.
        context.translateBy(x: target.minX, y: target.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(source, in: CGRect(origin: .zero, size: size))
        context.restoreGState()

        context.setStrokeColor(color(dark ? 0x352e4a : 0xf1eaf8))
        context.setLineWidth(2)
        context.move(to: CGPoint(x: 68, y: 804))
        context.addLine(to: CGPoint(x: 1012, y: 804))
        context.strokePath()
        let dots: [(CGFloat, CGFloat, CGFloat, UInt32)] = [
            (-7, -6, 6, 0xfa7481), (7, -6, 5.5, 0xffbf46),
            (-6, 7, 5.5, 0x58ca94), (7, 7, 6, 0x58bcf2)
        ]
        for (dx, dy, radius, rgb) in dots {
            context.setFillColor(color(rgb))
            context.fillEllipse(in: CGRect(x: 90 + dx - radius, y: 864 + dy - radius,
                                           width: radius * 2, height: radius * 2))
        }
        let ink: UInt32 = dark ? 0xf0ebf8 : 0x302940
        text(title, x: 122, baseline: 862, size: 32, color: color(ink), maxWidth: 510, context: context)
        text(modeLabel, x: 122, baseline: 890, size: 20,
             color: color(dark ? 0xb79cf7 : 0x655099), maxWidth: 510, context: context)
        text("Little Colors", x: 1006, baseline: 861, size: 21,
             color: color(ink, dark ? 0.85 : 0.82), maxWidth: 325, right: true, context: context)
        text(GalleryItem.timestamp(date), x: 1006, baseline: 889, size: 18,
             color: color(ink, 0.62), maxWidth: 325, right: true, context: context)

        guard let output = context.makeImage() else {
            throw GalleryError.storage("Could not finish rendering the keepsake.")
        }
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
            throw GalleryError.storage("Could not create the PNG encoder.")
        }
        CGImageDestinationAddImage(destination, output, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw GalleryError.storage("PNG encoding failed.")
        }
        return bytes as Data
    }

    private static func color(_ rgb: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    private static func text(_ value: String, x: CGFloat, baseline: CGFloat, size: CGFloat,
                             color: CGColor, maxWidth: CGFloat, right: Bool = false, context: CGContext) {
        let font = CTFontCreateWithName("ArialRoundedMTBold" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let original = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: attributes))
        let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
        let line = CTLineGetTypographicBounds(original, nil, nil, nil) > maxWidth
            ? CTLineCreateTruncatedLine(original, Double(maxWidth), .end, ellipsis) ?? ellipsis : original
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.saveGState()
        context.translateBy(x: right ? x - width : x, y: baseline)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }
}
