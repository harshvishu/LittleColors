import Foundation
import CoreGraphics
import ImageIO
import SQLite3
import Testing
import UIKit
@testable import LittleColorsFeature

private func withGalleryDirectory(_ body: (URL) async throws -> Void) async throws {
    let files = FileManager.default
    let cache = try #require(files.urls(for: .cachesDirectory, in: .userDomainMask).first)
    let root = cache.appendingPathComponent("GalleryTests-\(UUID().uuidString)", isDirectory: true)
    try files.createDirectory(at: root, withIntermediateDirectories: true)
    defer {
        do { try files.removeItem(at: root) }
        catch { Issue.record(error, "Could not remove test-owned Gallery directory") }
    }
    try await body(root)
}

private func galleryPNG(dark: Bool = false) throws -> Data {
    let pixels = Data([
        255, 0, 0, 255, 255, 0, 0, 255,
        0, 0, 255, 255, 0, 0, 255, 255
    ])
    return try KeepsakeRenderer.render(artwork: RasterArtwork(width: 2, height: 2, rgba: pixels),
                                       title: "Rainbow", modeLabel: "Freehand",
                                       date: Date(timeIntervalSince1970: 1_700_000_000), dark: dark)
}

private func galleryItem(id: UUID = UUID(), tag: String = "freehand", time: Double = 100,
                         created: Double = 10, title: String = "Rainbow") -> GalleryItem {
    GalleryItem(id: id, title: title, modeTag: tag, modeLabel: "A friendly mode",
                createdAt: Date(timeIntervalSince1970: created), updatedAt: Date(timeIntervalSince1970: time),
                darkMode: true, autoSaved: false)
}

private func gallerySQL(_ sql: String, root: URL) throws {
    var connection: OpaquePointer?
    let open = sqlite3_open(root.appendingPathComponent("gallery.sqlite").path, &connection)
    let database = try #require(connection)
    defer { sqlite3_close(database) }
    #expect(open == SQLITE_OK)
    guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
        throw GalleryError.database(String(cString: sqlite3_errmsg(database)))
    }
}

@Suite struct GalleryTests {
@Test func galleryRendererProducesFramedOpaquePNGOffMain() async throws {
    let (light, dark) = try await Task.detached {
        (try galleryPNG(), try galleryPNG(dark: true))
    }.value
    for data in [light, dark] {
        try GalleryPNG.validate(data)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 1080 && image.height == 960)
        let context = try #require(CGContext(
            data: nil, width: 1080, height: 960, bitsPerComponent: 8, bytesPerRow: 4320,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1080, height: 960))
        let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        let upper = 220 * 4320 + 540 * 4
        let lower = 620 * 4320 + 540 * 4
        #expect(pixels[upper] > 245 && pixels[upper + 2] < 10)
        #expect(pixels[lower] < 10 && pixels[lower + 2] > 245)
        #expect(pixels[3] == 255 && pixels[upper + 3] == 255)
        // The footer is framed content, not a crop of the supplied artwork.
        #expect(pixels[880 * 4320 + 500 * 4] != pixels[lower])
    }
    #expect(light != dark)
    #expect(throws: (any Error).self) {
        try KeepsakeRenderer.render(artwork: RasterArtwork(width: 2, height: 2, rgba: Data()),
                                    title: "Bad", modeLabel: "Freehand", date: Date(), dark: false)
    }
}

@Test func galleryPersistsMetadataOrdersFiltersAndDeletesOnlySelectedItem() async throws {
    try await withGalleryDirectory { root in
        let png = try galleryPNG()
        let store = try GalleryStore(rootURL: root)
        let tags = ["assisted", "follow", "freehand", "abc", "numbers"]
        var saved: [GalleryItem] = []
        for (index, tag) in tags.enumerated() {
            saved.append(try await store.save(png, item: galleryItem(tag: tag, time: Double(index + 100))))
        }
        let reopened = try GalleryStore(rootURL: root)
        let rows = try await reopened.list()
        #expect(rows == saved.reversed())
        #expect(rows.filter(GalleryFilter.coloring.accepts).count == 2)
        #expect(rows.filter(GalleryFilter.freehand.accepts).count == 1)
        #expect(rows.filter(GalleryFilter.learning.accepts).count == 2)
        #expect(rows.filter(GalleryFilter.all.accepts).count == 5)
        try await reopened.delete(saved[2].id)
        #expect(try await reopened.list().count == 4)
        #expect(try await reopened.imageData(saved[0].id) == png)
        await #expect(throws: GalleryError.self) { try await reopened.imageData(saved[2].id) }
        try await reopened.delete(saved[2].id)
        #expect(try await reopened.list().count == 4)
    }
}

@Test(arguments: GalleryFailurePoint.allCases)
func galleryFailedReplacementRetainsCommittedPNGAndMetadata(point: GalleryFailurePoint) async throws {
    try await withGalleryDirectory { root in
        let original = try galleryPNG()
        let replacement = try galleryPNG(dark: true)
        let initialStore = try GalleryStore(rootURL: root)
        let initial = try await initialStore.save(original, item: galleryItem())
        let failing = try GalleryStore(rootURL: root, failure: { current in
            if current == point { throw NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC)) }
        })
        await #expect(throws: (any Error).self) {
            try await failing.save(replacement, item: galleryItem(id: initial.id, time: 200, title: "Replacement"))
        }
        let reopened = try GalleryStore(rootURL: root)
        #expect(try await reopened.list() == [initial])
        #expect(try await reopened.imageData(initial.id) == original)
        let images = try FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("images"), includingPropertiesForKeys: nil)
        #expect(images.count == 1)
    }
}

@Test func galleryActualSQLFailureRollsBackReplacement() async throws {
    try await withGalleryDirectory { root in
        let store = try GalleryStore(rootURL: root)
        let png = try galleryPNG()
        let original = try await store.save(png, item: galleryItem())
        try gallerySQL("""
            CREATE TRIGGER reject_update BEFORE UPDATE ON keepsakes
            BEGIN SELECT RAISE(FAIL,'Injected SQL update failure'); END
            """, root: root)
        await #expect(throws: GalleryError.self) {
            try await store.save(galleryPNG(dark: true),
                                 item: galleryItem(id: original.id, time: 200, title: "New"))
        }
        #expect(try await store.list() == [original])
        #expect(try await store.imageData(original.id) == png)
        try gallerySQL("DROP TRIGGER reject_update", root: root)
        let next = try await store.save(galleryPNG(dark: true),
                                       item: galleryItem(id: original.id, time: 300, created: 999))
        #expect(next.createdAt == original.createdAt)
        #expect(next.updatedAt == Date(timeIntervalSince1970: 300))
        #expect(try await store.list().count == 1)
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: root.appendingPathComponent("images").path).count == 1)
    }
}

@Test func galleryRecoversOnlyProvenGenerationsAndPreservesImagesOnInvalidIndex() async throws {
    try await withGalleryDirectory { root in
        let store = try GalleryStore(rootURL: root)
        let png = try galleryPNG()
        let item = try await store.save(png, item: galleryItem())
        let images = root.appendingPathComponent("images")
        let orphan = images.appendingPathComponent("\(UUID().uuidString.lowercased()).png")
        let pending = images.appendingPathComponent("\(UUID().uuidString.lowercased()).pending")
        let unrelated = images.appendingPathComponent("family-note.png")
        for url in [orphan, pending, unrelated] { try png.write(to: url) }
        let recovered = try GalleryStore(rootURL: root)
        #expect(try await recovered.imageData(item.id) == png)
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
        #expect(!FileManager.default.fileExists(atPath: pending.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
        try png.write(to: orphan)
        try gallerySQL("UPDATE keepsakes SET image_name='../outside.png'", root: root)
        let invalid = try GalleryStore(rootURL: root)
        await #expect(throws: GalleryError.self) { try await invalid.list() }
        #expect(FileManager.default.fileExists(atPath: orphan.path))
    }
    try await withGalleryDirectory { root in
        let images = root.appendingPathComponent("images")
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        let original = images.appendingPathComponent("\(UUID().uuidString.lowercased()).png")
        try galleryPNG().write(to: original)
        let missing = try GalleryStore(rootURL: root)
        await #expect(throws: GalleryError.self) { try await missing.list() }
        #expect(FileManager.default.fileExists(atPath: original.path))
        try Data("not a SQLite database".utf8).write(to: root.appendingPathComponent("gallery.sqlite"))
        let corrupt = try GalleryStore(rootURL: root)
        await #expect(throws: GalleryError.self) { try await corrupt.list() }
        #expect(FileManager.default.fileExists(atPath: original.path))
    }
}

@Test func galleryExportResolvesIDAndCreatesImmutableValidatedExcludedCopy() async throws {
    try await withGalleryDirectory { root in
        let store = try GalleryStore(rootURL: root)
        let png = try galleryPNG()
        let item = try await store.save(png, item: galleryItem(title: "../../ Rainbow / ✨"))
        await #expect(throws: GalleryError.self) { try await store.exportURL(UUID()) }
        let url = try await store.exportURL(item.id)
        #expect(url.deletingLastPathComponent().deletingLastPathComponent() == root.appendingPathComponent("exports", isDirectory: true))
        #expect(url.lastPathComponent.hasPrefix("little-colors-rainbow-"))
        #expect(try Data(contentsOf: url) == png)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o400)
        let original = try #require(FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("images"), includingPropertiesForKeys: nil).first)
        for checked in [root, root.appendingPathComponent("images"),
                        root.appendingPathComponent("gallery.sqlite"), original,
                        url.deletingLastPathComponent(), url] {
            #expect(try checked.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        }
        try KeepsakeExportValidation.validate(url: url, guidedAccess: false)
        #expect(throws: GalleryError.self) { try KeepsakeExportValidation.validate(url: url, guidedAccess: true) }
        _ = try await store.save(galleryPNG(dark: true), item: galleryItem(id: item.id, time: 500))
        #expect(try Data(contentsOf: url) == png)
        try await store.delete(item.id)
        await #expect(throws: GalleryError.self) { try await store.exportURL(item.id) }
        #expect(try Data(contentsOf: url) == png)
    }
}

@Test func galleryRejectsInvalidPNGAndReportsMissingOriginalWithoutDiscardingMetadata() async throws {
    try await withGalleryDirectory { root in
        let store = try GalleryStore(rootURL: root)
        let png = try galleryPNG()
        let item = try await store.save(png, item: galleryItem())
        await #expect(throws: GalleryError.self) {
            try await store.save(Data(png.prefix(80)), item: galleryItem(id: item.id))
        }
        await #expect(throws: GalleryError.self) {
            try await store.save(png, item: galleryItem(id: item.id, tag: "invalid"))
        }
        #expect(try await store.imageData(item.id) == png)
        let image = try #require(FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("images"), includingPropertiesForKeys: nil).first)
        try Data("broken PNG".utf8).write(to: image)
        await #expect(throws: GalleryError.self) { try await store.exportURL(item.id) }
        #expect(try await store.list() == [item])
        try FileManager.default.removeItem(at: image)
        await #expect(throws: (any Error).self) { try await store.imageData(item.id) }
        #expect(try await store.list() == [item])
    }
}

@MainActor
@Test func galleryExportCallbacksDistinguishCancellationAndFailureWithoutDuplicateCompletion() {
    var documentOutcomes: [Result<Bool, Error>] = []
    let document = KeepsakeDocumentExporter.Coordinator { documentOutcomes.append($0) }
    document.documentPickerWasCancelled(UIDocumentPickerViewController(forOpeningContentTypes: [.png]))
    document.finish(.success(true))
    #expect(documentOutcomes.count == 1)
    if case .success(let delivered) = documentOutcomes.first { #expect(!delivered) }
    else { Issue.record("Cancellation must not report delivery") }

    var finishes = 0
    var failures = 0
    let share = KeepsakeShareSheet.Coordinator(onFinish: { finishes += 1 }, onError: { _ in failures += 1 })
    share.finish(error: GalleryError.guidedAccess)
    share.finish()
    #expect(finishes == 1 && failures == 1)
}
}
