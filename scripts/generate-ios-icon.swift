import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let destination = URL(fileURLWithPath: "ios/LittleColors/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
guard let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                              bytesPerRow: 4096, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    fatalError("Could not create icon context")
}
func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
context.setFillColor(color(0xf4eefb))
context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
for (x, y, radius, hex): (Double, Double, Double, UInt32) in [
    (345, 680, 178, 0xfa7481), (685, 690, 162, 0xffbf46),
    (360, 335, 165, 0x58ca94), (680, 350, 180, 0x58bcf2),
    (515, 515, 116, 0x7d66ba)
] {
    context.setFillColor(color(hex))
    context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}
guard let image = context.makeImage(),
      let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Could not open the icon destination")
}
CGImageDestinationAddImage(output, image, nil)
guard CGImageDestinationFinalize(output) else { fatalError("Could not write app icon") }
