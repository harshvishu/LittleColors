import Foundation
import SwiftUI
import UIKit

enum LittleColorsError: LocalizedError {
    case resource(String)
    case image(String)

    var errorDescription: String? {
        switch self {
        case .resource(let message), .image(let message): message
        }
    }
}

struct ArtworkColor: Equatable, Hashable, Sendable {
    let argb: UInt32

    init(argb: UInt32) { self.argb = argb }

    init(hex: String) throws {
        let text = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard (text.count == 6 || text.count == 8), let value = UInt32(text, radix: 16) else {
            throw LittleColorsError.resource("Invalid artwork color: \(hex)")
        }
        argb = text.count == 6 ? value | 0xff000000 : value
    }

    var uiColor: UIColor {
        UIColor(red: CGFloat((argb >> 16) & 255) / 255,
                green: CGFloat((argb >> 8) & 255) / 255,
                blue: CGFloat(argb & 255) / 255, alpha: CGFloat(argb >> 24) / 255)
    }

    var color: Color { Color(uiColor: uiColor) }
}

struct ColoredVector: Sendable {
    let color: ArtworkColor
    let path: String
}

struct PaletteSwatch: Sendable {
    let name: String
    let color: ArtworkColor
}

struct ColoringPicture: Identifiable, Sendable {
    let name: String
    let regions: [ColoredVector]
    let marks: [ColoredVector]
    let swatches: [PaletteSwatch]
    var id: String { name }
}

enum DrawingMode: String, CaseIterable, Codable, Sendable {
    case assisted, follow, freehand
    var label: String {
        switch self {
        case .assisted: "Assisted"
        case .follow: "Follow Along"
        case .freehand: "Freehand"
        }
    }
}

enum LearningBook: String, Codable, CaseIterable, Sendable {
    case abc, numbers
    var label: String { self == .abc ? "ABC" : "123" }
}

struct LearningLesson: Identifiable, Sendable {
    let book: LearningBook
    let symbol: String
    let caption: String
    let illustration: ColoringPicture
    let count: Int
    let strokes: [String]
    var id: String { "\(book.rawValue)-\(symbol)" }
    var revealCaption: String { book == .abc ? "\(symbol) \(symbol.lowercased()) · \(caption)" : caption }
    var introAudio: String { "audio/learning/speech/\(book.rawValue)_\(symbol.lowercased())_intro.wav" }
    var revealAudio: String { "audio/learning/speech/\(book.rawValue)_\(symbol.lowercased())_reveal.wav" }
}

struct ArtworkCatalog: Sendable {
    let pictures: [ColoringPicture]
    let abc: [LearningLesson]
    let numbers: [LearningLesson]

    func lessons(_ book: LearningBook) -> [LearningLesson] { book == .abc ? abc : numbers }

    static func resourceURL(_ path: String, bundle: Bundle? = nil) throws -> URL {
        guard !path.contains(".."), !path.hasPrefix("/"),
              let url = (bundle ?? .module).url(forResource: path, withExtension: nil, subdirectory: "Bundled") else {
            throw LittleColorsError.resource("Missing bundled resource: \(path)")
        }
        return url
    }

    static func load() throws -> ArtworkCatalog {
        let decoder = JSONDecoder()
        func read<T: Decodable>(_ path: String, as type: T.Type) throws -> T {
            try decoder.decode(type, from: Data(contentsOf: resourceURL(path)))
        }
        let names = try read("catalog.json", as: [String].self)
        let pages = try read("pages.json", as: [String: RawPage].self)
        let extras = try read("illustrations.json", as: [String: [[String]]].self)
        let books = try read("lessons.json", as: [String: [RawLesson]].self)
        func vectors(_ pairs: [[String]]) throws -> [ColoredVector] {
            try pairs.map {
                guard $0.count == 2 else { throw LittleColorsError.resource("Invalid artwork layer") }
                return ColoredVector(color: try ArtworkColor(hex: $0[0]), path: $0[1])
            }
        }
        let pictures = try names.map { name -> ColoringPicture in
            guard let page = pages[name] else { throw LittleColorsError.resource("Missing picture: \(name)") }
            let swatches = try page.palette.map { pair -> PaletteSwatch in
                guard pair.count == 2 else { throw LittleColorsError.resource("Invalid palette: \(name)") }
                return PaletteSwatch(name: pair[0], color: try ArtworkColor(hex: pair[1]))
            }
            return ColoringPicture(name: name, regions: try vectors(page.regions),
                                   marks: try vectors(page.marks), swatches: swatches)
        }
        var illustrations = Dictionary(uniqueKeysWithValues: pictures.map { ($0.name, $0) })
        for (name, layers) in extras {
            illustrations[name] = ColoringPicture(name: name, regions: try vectors(layers), marks: [], swatches: [])
        }
        func lessons(_ book: LearningBook) throws -> [LearningLesson] {
            guard let rows = books[book.rawValue] else { throw LittleColorsError.resource("Missing book: \(book.label)") }
            return try rows.map { row in
                guard let picture = illustrations[row.illustration],
                      let count = book == .abc ? 1 : Int(row.symbol) else {
                    throw LittleColorsError.resource("Invalid lesson: \(row.symbol)")
                }
                return LearningLesson(book: book, symbol: row.symbol, caption: row.caption,
                                      illustration: picture, count: count, strokes: row.strokes)
            }
        }
        guard names.count == 100, Set(names).count == 100,
              pictures.reduce(0, { $0 + $1.regions.count }) == 323,
              pictures.allSatisfy({ $0.swatches.count == 6 }) else {
            throw LittleColorsError.resource("Bundled coloring catalog is incomplete")
        }
        let abc = try lessons(.abc), numbers = try lessons(.numbers)
        guard abc.count == 26, numbers.count == 10 else {
            throw LittleColorsError.resource("Bundled learning catalog is incomplete")
        }
        return ArtworkCatalog(pictures: pictures, abc: abc, numbers: numbers)
    }
}

private struct RawPage: Decodable {
    let regions: [[String]]
    let marks: [[String]]
    let palette: [[String]]
}

private struct RawLesson: Decodable {
    let symbol: String
    let caption: String
    let illustration: String
    let strokes: [String]

    init(from decoder: Decoder) throws {
        var row = try decoder.unkeyedContainer()
        symbol = try row.decode(String.self)
        caption = try row.decode(String.self)
        illustration = try row.decode(String.self)
        strokes = try row.decode([String].self)
        guard row.isAtEnd else { throw LittleColorsError.resource("Unexpected lesson fields") }
    }
}

struct RasterArtwork: Sendable {
    let width: Int
    let height: Int
    let rgba: Data

    func cgImage() throws -> CGImage {
        guard width > 0, height > 0, rgba.count == width * height * 4,
              let provider = CGDataProvider(data: rgba as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8,
                                  bitsPerPixel: 32, bytesPerRow: width * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
            throw LittleColorsError.image("Could not read the captured artwork")
        }
        return image
    }
}

enum SoundCue: String, Sendable { case touch, swatch, ready, finish }

enum BoardEvent {
    case cue(SoundCue), pencil(Bool), completed, traceCompleted, freehandStrokeEnded, replay
}

struct BoardStatus: Equatable {
    var choosing = false
    var done = false
    var traceComplete = false
    var freehand = false
    var erasing = false
    var selected: ArtworkColor?
    var suggested: ArtworkColor?
    var hint = "Touch and hold to draw"
}
