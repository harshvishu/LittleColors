import Foundation
import Testing
import UIKit
@testable import LittleColorsFeature

@MainActor
struct DrawingLearningRevealTests {
    @Test(arguments: [false, true])
    func singleObjectAndCaptionHaveVisiblePixels(dark: Bool) throws {
        let catalog = try ArtworkCatalog.load()
        let lesson = try #require(catalog.abc.first)
        #expect(lesson.count == 1)
        for size in [CGSize(width: 960, height: 700), CGSize(width: 320, height: 480)] {
            try checkRenderedSlots(lesson, dark: dark, size: size)
        }
    }

    @Test(arguments: [false, true])
    func everyOneOfTenObjectsHasColoredPixelsIncludingCenteredLastRow(dark: Bool) throws {
        let catalog = try ArtworkCatalog.load()
        let lesson = try #require(catalog.numbers.first { $0.count == 10 })
        for size in [CGSize(width: 960, height: 700), CGSize(width: 320, height: 480)] {
            try checkRenderedSlots(lesson, dark: dark, size: size)
        }
    }

    @Test func rejectsUnrenderableDimensions() throws {
        let lesson = try #require(ArtworkCatalog.load().abc.first)
        for size in [(0, 700), (960, 0), (24, 700), (960, 94), (8193, 700)] {
            #expect(throws: DrawingError.self) {
                try LearningRevealRenderer.render(lesson: lesson, dark: false, width: size.0, height: size.1)
            }
        }
    }

    private func checkRenderedSlots(_ lesson: LearningLesson, dark: Bool, size: CGSize) throws {
        let width = Int(size.width), height = Int(size.height)
        let raster = try LearningRevealRenderer.render(lesson: lesson, dark: dark, width: width, height: height)
        #expect(raster.width == width && raster.height == height)
        let bytes = [UInt8](raster.rgba)
        let background: [UInt8] = dark ? [0x2b, 0x25, 0x3c, 0xff] : [0xff, 0xfd, 0xf8, 0xff]
        #expect(Array(bytes[0..<4]) == background)
        let colors = Set(lesson.illustration.regions.compactMap { vector -> UInt32? in
            let rgb = vector.color.argb & 0x00ffffff
            let components = [Int(rgb >> 16), Int((rgb >> 8) & 255), Int(rgb & 255)]
            return (components.max() ?? 0) - (components.min() ?? 0) > 30 ? rgb : nil
        })
        #expect(!colors.isEmpty)
        let columns = min(lesson.count, width >= height ? 5 : 3)
        let rows = Int(ceil(Double(lesson.count) / Double(columns)))
        let innerWidth = size.width - 24, areaHeight = size.height - 24 - 70
        let edge = min(innerWidth / CGFloat(columns), areaHeight / CGFloat(rows))
        let objectHeight = edge * 0.94
        let gridTop = 12 + (areaHeight - objectHeight * CGFloat(rows)) / 2
        for slot in 0..<lesson.count {
            let row = slot / columns, column = slot % columns
            let countInRow = min(columns, lesson.count - row * columns)
            let left = (size.width - CGFloat(countInRow) * edge) / 2 + CGFloat(column) * edge
            let rect = CGRect(x: left, y: gridTop + CGFloat(row) * objectHeight, width: edge, height: objectHeight)
            var foreground = 0, colored = 0
            for y in Int(ceil(rect.minY))..<Int(floor(rect.maxY)) {
                for x in Int(ceil(rect.minX))..<Int(floor(rect.maxX)) {
                    let offset = (y * width + x) * 4
                    if bytes[offset] != background[0] || bytes[offset + 1] != background[1] ||
                        bytes[offset + 2] != background[2] { foreground += 1 }
                    let rgb = UInt32(bytes[offset]) << 16 | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2])
                    if bytes[offset + 3] == 255, colors.contains(rgb) { colored += 1 }
                }
            }
            let minimum = max(10, Int(rect.width * rect.height * 0.005))
            #expect(foreground > minimum, "Object \(slot + 1) has no visible artwork at \(size)")
            #expect(colored > minimum, "Object \(slot + 1) has no illustration fill at \(size)")
        }
        let ink: [UInt8] = dark ? [0xf0, 0xeb, 0xf8] : [0x30, 0x29, 0x40]
        var captionPixels = 0, leftmost = width, rightmost = 0
        for y in (height - 56)..<(height - 12) {
            for x in 12..<(width - 12) {
                let offset = (y * width + x) * 4
                if (0..<3).allSatisfy({ abs(Int(bytes[offset + $0]) - Int(ink[$0])) <= 3 }) {
                    captionPixels += 1
                    leftmost = min(leftmost, x)
                    rightmost = max(rightmost, x)
                }
            }
        }
        #expect(captionPixels > 40, "Reveal caption is missing")
        #expect(abs(Double(leftmost + rightmost) / 2 - size.width / 2) <= 5, "Caption is not centered")
    }
}
