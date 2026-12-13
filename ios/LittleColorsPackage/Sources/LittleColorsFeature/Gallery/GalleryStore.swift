import Foundation
import ImageIO
import UniformTypeIdentifiers
import SQLite3
import Darwin
import OSLog

struct GalleryItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    let modeTag: String
    let modeLabel: String
    let createdAt: Date
    let updatedAt: Date
    let darkMode: Bool
    let autoSaved: Bool

    init(id: UUID = UUID(), title: String, modeTag: String, modeLabel: String,
         createdAt: Date = Date(), updatedAt: Date = Date(),
         darkMode: Bool, autoSaved: Bool) {
        self.id = id
        self.title = title
        self.modeTag = modeTag
        self.modeLabel = modeLabel
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.darkMode = darkMode
        self.autoSaved = autoSaved
    }

    var timestampLabel: String { Self.timestamp(updatedAt) }

    static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d, yyyy · h:mm a"
        return formatter.string(from: date)
    }

    var filename: String {
        let words = title.lowercased().unicodeScalars.map {
            CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789").contains($0) ? String($0) : "-"
        }.joined().split(separator: "-").joined(separator: "-")
        let slug = words.isEmpty ? "drawing" : String(words.prefix(80))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "little-colors-\(slug)-\(formatter.string(from: createdAt)).png"
    }
}

enum GalleryFilter: String, CaseIterable, Identifiable, Sendable {
    case all, coloring, freehand, learning
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    func accepts(_ item: GalleryItem) -> Bool {
        switch self {
        case .all: true
        case .coloring: item.modeTag == "assisted" || item.modeTag == "follow"
        case .freehand: item.modeTag == "freehand"
        case .learning: item.modeTag == "abc" || item.modeTag == "numbers"
        }
    }
}

enum GalleryError: LocalizedError, Sendable {
    case storage(String)
    case database(String)
    case invalidMetadata
    case invalidImage
    case itemNotFound
    case guidedAccess
    case export(String)

    var errorDescription: String? {
        switch self {
        case .storage(let detail): "Keepsake storage failed: \(detail)"
        case .database(let detail): "The keepsake database could not be read or updated: \(detail)"
        case .invalidMetadata: "This keepsake has invalid details."
        case .invalidImage: "This keepsake is not a readable 1080 × 960 PNG."
        case .itemNotFound: "This keepsake is no longer in the Gallery."
        case .guidedAccess: "End Guided Access using the system controls before sharing or saving to Files."
        case .export(let detail): "The keepsake could not be exported: \(detail)"
        }
    }
}

extension Notification.Name {
    static let galleryStoreDidChange = Notification.Name("LittleColors.GalleryStoreDidChange")
}

enum GalleryFailurePoint: Sendable, Equatable, CaseIterable {
    case beforeImageWrite, afterImageFlush, afterImageRename, beforeMetadataCommit
}

actor GalleryStore {
    private let rootURL: URL?
    private let failure: (@Sendable (GalleryFailurePoint) throws -> Void)?
    private var connection: GalleryDatabase?

    init(rootURL: URL? = nil) throws {
        if let rootURL, !rootURL.isFileURL { throw GalleryError.storage("Expected a local storage directory.") }
        self.rootURL = rootURL
        failure = nil
    }

    // Kept internal for deterministic I/O/transaction failure tests.
    init(rootURL: URL, failure: @escaping @Sendable (GalleryFailurePoint) throws -> Void) throws {
        guard rootURL.isFileURL else { throw GalleryError.storage("Expected a local storage directory.") }
        self.rootURL = rootURL
        self.failure = failure
    }

    // Opening/recovery can scan a large library, so defer it to the actor's I/O executor.
    private func database() throws -> GalleryDatabase {
        if let connection { return connection }
        let opened = try GalleryDatabase(rootURL: rootURL, failure: failure)
        connection = opened
        return opened
    }

    func list() throws -> [GalleryItem] { try database().rows().map(\.item) }

    func save(_ png: Data, item: GalleryItem) throws -> GalleryItem {
        let saved = try database().save(png, item: item)
        NotificationCenter.default.post(name: .galleryStoreDidChange, object: nil)
        return saved
    }

    func delete(_ id: UUID) throws {
        try database().delete(id)
        NotificationCenter.default.post(name: .galleryStoreDidChange, object: nil)
    }

    func imageData(_ id: UUID) throws -> Data { try database().imageData(id) }

    func exportURL(_ id: UUID) throws -> URL { try database().exportURL(id) }
}

enum GalleryPNG {
    static func validate(_ data: Data) throws {
        guard data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1,
              CGImageSourceGetStatus(source) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue == 1080,
              (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue == 960,
              let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              image.width == 1080, image.height == 960,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else {
            throw GalleryError.invalidImage
        }
    }
}

// This connection never leaves its owning GalleryStore actor. Its destructor owns the SQLite handle.
private final class GalleryDatabase {
    fileprivate struct Row {
        let item: GalleryItem
        let imageName: String
    }

    private let root: URL
    private let images: URL
    private let exports: URL
    private let connection: OpaquePointer
    private let failure: (@Sendable (GalleryFailurePoint) throws -> Void)?
    private let files = FileManager.default
    private let logger = Logger(subsystem: "family.littlecolors", category: "Gallery")
    private static let modes: Set<String> = ["assisted", "follow", "freehand", "abc", "numbers"]

    init(rootURL: URL?, failure: (@Sendable (GalleryFailurePoint) throws -> Void)?) throws {
        let base = try rootURL ?? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true).appendingPathComponent("LittleColors/Keepsakes", isDirectory: true)
        root = base
        images = base.appendingPathComponent("images", isDirectory: true)
        exports = base.appendingPathComponent("exports", isDirectory: true)
        self.failure = failure
        try Self.makePrivateDirectory(root)
        try Self.makePrivateDirectory(images)
        try Self.makePrivateDirectory(exports)
        let databaseURL = base.appendingPathComponent("gallery.sqlite")
        let existed = files.fileExists(atPath: databaseURL.path)
        if existed {
            try Self.requireRegularFile(databaseURL)
        } else {
            // A missing database is not evidence that existing originals are disposable.
            let existing = try files.contentsOfDirectory(at: images, includingPropertiesForKeys: nil)
            guard !existing.contains(where: {
                Self.generation($0.lastPathComponent, extension: "png")
            }) else {
                throw GalleryError.database("The index is missing; existing images have been preserved.")
            }
        }
        var handle: OpaquePointer?
        let result = sqlite3_open_v2(databaseURL.path, &handle,
                                     SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let handle else {
            let detail = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open the database."
            if let handle { sqlite3_close(handle) }
            throw GalleryError.database(detail)
        }
        connection = handle
        sqlite3_busy_timeout(handle, 5_000)
        try execute("PRAGMA synchronous=FULL")
        try execute("PRAGMA journal_mode=DELETE")
        try excludeDatabaseFiles()
        let version = try scalar("PRAGMA user_version")
        if !existed {
            try transaction {
                try execute("""
                    CREATE TABLE keepsakes (
                      id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, mode_tag TEXT NOT NULL,
                      mode_label TEXT NOT NULL, created_at REAL NOT NULL, updated_at REAL NOT NULL,
                      dark_mode INTEGER NOT NULL CHECK(dark_mode IN (0,1)),
                      auto_saved INTEGER NOT NULL CHECK(auto_saved IN (0,1)), image_name TEXT NOT NULL
                    )
                    """)
                try execute("CREATE INDEX keepsakes_newest ON keepsakes(updated_at DESC, created_at DESC)")
                try execute("PRAGMA user_version=1")
            }
            try Self.syncDirectory(root)
        } else if version != "1" {
            throw GalleryError.database("Unsupported database version \(version). No data was reset.")
        }
        try transaction {
            guard try scalar("PRAGMA quick_check") == "ok" else {
                throw GalleryError.database("Integrity check failed. No images were removed.")
            }
            let referenced = Set(try rows().map(\.imageName))
            try recoverOrphans(referenced: referenced)
        }
        try excludeDatabaseFiles()
    }

    deinit { sqlite3_close(connection) }

    fileprivate func rows() throws -> [Row] {
        let statement = try prepare("""
            SELECT id,title,mode_tag,mode_label,created_at,updated_at,dark_mode,auto_saved,image_name
            FROM keepsakes ORDER BY updated_at DESC,created_at DESC,id ASC
            """)
        defer { sqlite3_finalize(statement) }
        var result: [Row] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return result }
            guard step == SQLITE_ROW else { throw databaseError() }
            result.append(try read(statement))
        }
    }

    private func find(_ id: UUID) throws -> Row {
        let statement = try prepare("""
            SELECT id,title,mode_tag,mode_label,created_at,updated_at,dark_mode,auto_saved,image_name
            FROM keepsakes WHERE id=?
            """)
        defer { sqlite3_finalize(statement) }
        try bind(id.uuidString.lowercased(), at: 1, to: statement)
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return try read(statement)
        case SQLITE_DONE: throw GalleryError.itemNotFound
        default: throw databaseError()
        }
    }

    func save(_ png: Data, item: GalleryItem) throws -> GalleryItem {
        try Self.validate(item)
        try GalleryPNG.validate(png)
        let generation = UUID().uuidString.lowercased()
        let pending = images.appendingPathComponent("\(generation).pending")
        let image = images.appendingPathComponent("\(generation).png")
        var oldImage: String?
        var saved = item
        do {
            try transaction {
                let previous: Row?
                do { previous = try find(item.id) }
                catch GalleryError.itemNotFound { previous = nil }
                oldImage = previous?.imageName
                saved = GalleryItem(id: item.id, title: item.title, modeTag: item.modeTag,
                                    modeLabel: item.modeLabel, createdAt: previous?.item.createdAt ?? item.createdAt,
                                    updatedAt: item.updatedAt, darkMode: item.darkMode, autoSaved: item.autoSaved)
                try failure?(.beforeImageWrite)
                try Self.writeFlushed(png, to: pending)
                try failure?(.afterImageFlush)
                guard Darwin.rename(pending.path, image.path) == 0 else { throw Self.ioError("Rename image") }
                try Self.syncDirectory(images)
                try failure?(.afterImageRename)
                let statement = try prepare("""
                    INSERT INTO keepsakes
                    (id,title,mode_tag,mode_label,created_at,updated_at,dark_mode,auto_saved,image_name)
                    VALUES (?,?,?,?,?,?,?,?,?)
                    ON CONFLICT(id) DO UPDATE SET title=excluded.title,mode_tag=excluded.mode_tag,
                    mode_label=excluded.mode_label,updated_at=excluded.updated_at,dark_mode=excluded.dark_mode,
                    auto_saved=excluded.auto_saved,image_name=excluded.image_name
                    """)
                defer { sqlite3_finalize(statement) }
                for (offset, text) in [saved.id.uuidString.lowercased(), saved.title,
                                       saved.modeTag, saved.modeLabel].enumerated() {
                    try bind(text, at: Int32(offset + 1), to: statement)
                }
                guard sqlite3_bind_double(statement, 5, saved.createdAt.timeIntervalSince1970) == SQLITE_OK,
                      sqlite3_bind_double(statement, 6, saved.updatedAt.timeIntervalSince1970) == SQLITE_OK,
                      sqlite3_bind_int(statement, 7, saved.darkMode ? 1 : 0) == SQLITE_OK,
                      sqlite3_bind_int(statement, 8, saved.autoSaved ? 1 : 0) == SQLITE_OK else {
                    throw databaseError()
                }
                try bind(image.lastPathComponent, at: 9, to: statement)
                guard sqlite3_step(statement) == SQLITE_DONE else { throw databaseError() }
                try failure?(.beforeMetadataCommit)
            }
        } catch {
            removeUnused(pending)
            // If COMMIT/rollback failed, only delete a generation proven unreferenced by a valid query.
            do {
                if !(try rows()).contains(where: { $0.imageName == image.lastPathComponent }) {
                    removeUnused(image)
                }
            } catch {
                logger.error("Failed save cleanup deferred because the index could not be read: \(error.localizedDescription, privacy: .public)")
            }
            throw error
        }
        if let oldImage { removeUnused(images.appendingPathComponent(oldImage)) }
        return saved
    }

    func delete(_ id: UUID) throws {
        var removed: Row?
        try transaction {
            do { removed = try find(id) }
            catch GalleryError.itemNotFound { return }
            let statement = try prepare("DELETE FROM keepsakes WHERE id=?")
            defer { sqlite3_finalize(statement) }
            try bind(id.uuidString.lowercased(), at: 1, to: statement)
            guard sqlite3_step(statement) == SQLITE_DONE else { throw databaseError() }
        }
        if let removed { removeUnused(images.appendingPathComponent(removed.imageName)) }
    }

    func imageData(_ id: UUID) throws -> Data {
        let row = try find(id)
        let url = images.appendingPathComponent(row.imageName)
        try Self.requireRegularFile(url)
        let data = try Data(contentsOf: url)
        try GalleryPNG.validate(data)
        return data
    }

    func exportURL(_ id: UUID) throws -> URL {
        let row = try find(id)
        let data = try imageData(id)
        let directory = exports.appendingPathComponent(UUID().uuidString.lowercased(), isDirectory: true)
        try Self.makePrivateDirectory(directory)
        let destination = directory.appendingPathComponent(row.item.filename)
        do {
            try Self.writeFlushed(data, to: destination)
            guard Darwin.chmod(destination.path, 0o400) == 0 else { throw Self.ioError("Protect export copy") }
            try Self.syncDirectory(directory)
            try Self.syncDirectory(exports)
            return destination
        } catch {
            removeUnused(destination)
            removeUnused(directory)
            throw error
        }
    }

    private static func validate(_ item: GalleryItem) throws {
        guard modes.contains(item.modeTag), !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !item.modeLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !item.title.contains("\0"), !item.modeLabel.contains("\0"),
              item.createdAt.timeIntervalSince1970.isFinite, item.updatedAt.timeIntervalSince1970.isFinite else {
            throw GalleryError.invalidMetadata
        }
    }

    private func read(_ statement: OpaquePointer) throws -> Row {
        func text(_ column: Int32) throws -> String {
            guard sqlite3_column_type(statement, column) == SQLITE_TEXT,
                  let bytes = sqlite3_column_text(statement, column) else {
                throw GalleryError.database("Invalid keepsake row.")
            }
            let value = String(cString: bytes)
            guard value.utf8.count == sqlite3_column_bytes(statement, column) else {
                throw GalleryError.database("Invalid text in a keepsake row.")
            }
            return value
        }
        guard let id = UUID(uuidString: try text(0)) else { throw GalleryError.invalidMetadata }
        for column: Int32 in [4, 5, 6, 7] {
            guard [SQLITE_FLOAT, SQLITE_INTEGER].contains(sqlite3_column_type(statement, column)) else {
                throw GalleryError.database("Invalid numeric keepsake details.")
            }
        }
        guard [0, 1].contains(sqlite3_column_int(statement, 6)),
              [0, 1].contains(sqlite3_column_int(statement, 7)) else { throw GalleryError.invalidMetadata }
        let item = GalleryItem(id: id, title: try text(1), modeTag: try text(2), modeLabel: try text(3),
                               createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
                               updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 5)),
                               darkMode: sqlite3_column_int(statement, 6) == 1,
                               autoSaved: sqlite3_column_int(statement, 7) == 1)
        try Self.validate(item)
        let name = try text(8)
        guard Self.generation(name, extension: "png") else {
            throw GalleryError.database("Invalid image reference. No files were removed.")
        }
        return Row(item: item, imageName: name)
    }

    private func recoverOrphans(referenced: Set<String>) throws {
        let candidates = try files.contentsOfDirectory(at: images, includingPropertiesForKeys: nil)
        for url in candidates where
            (Self.generation(url.lastPathComponent, extension: "png") ||
             Self.generation(url.lastPathComponent, extension: "pending")) &&
            !referenced.contains(url.lastPathComponent) {
            try Self.requireRegularFile(url)
            try files.removeItem(at: url)
        }
        try Self.syncDirectory(images)
    }

    private static func generation(_ name: String, extension suffix: String) -> Bool {
        guard name.hasSuffix(".\(suffix)") else { return false }
        let stem = String(name.dropLast(suffix.count + 1))
        return UUID(uuidString: stem)?.uuidString.lowercased() == stem
    }

    private func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            try excludeDatabaseFiles()
            let result = try body()
            try excludeDatabaseFiles()
            try execute("COMMIT")
            return result
        } catch {
            let primary = error
            if sqlite3_get_autocommit(connection) == 0 {
                do { try execute("ROLLBACK") }
                catch {
                    throw GalleryError.database("\(primary.localizedDescription) Rollback also failed: \(error.localizedDescription)")
                }
            }
            throw primary
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw databaseError()
        }
        return statement
    }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK else { throw databaseError() }
    }

    private func scalar(_ sql: String) throws -> String {
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let value = sqlite3_column_text(statement, 0) else {
            throw databaseError()
        }
        return String(cString: value)
    }

    private func bind(_ text: String, at index: Int32, to statement: OpaquePointer) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, index, text, -1, transient) == SQLITE_OK else { throw databaseError() }
    }

    private func databaseError() -> GalleryError {
        .database(String(cString: sqlite3_errmsg(connection)))
    }

    private func excludeDatabaseFiles() throws {
        for suffix in ["", "-journal", "-wal", "-shm"] {
            var url = root.appendingPathComponent("gallery.sqlite\(suffix)")
            if files.fileExists(atPath: url.path) { try Self.excludeFromBackup(&url) }
        }
    }

    private static func excludeFromBackup(_ url: inout URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    private static func makePrivateDirectory(_ url: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: url, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700,
                                               .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let type = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard type.isDirectory == true, type.isSymbolicLink != true else {
            throw GalleryError.storage("Expected a private directory.")
        }
        var excluded = url
        try excludeFromBackup(&excluded)
    }

    private static func requireRegularFile(_ url: URL) throws {
        let type = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard type.isRegularFile == true, type.isSymbolicLink != true else {
            throw GalleryError.storage("A keepsake file is missing or is not a regular file.")
        }
    }

    private static func writeFlushed(_ data: Data, to url: URL) throws {
        let descriptor = Darwin.open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw ioError("Create image") }
        defer { Darwin.close(descriptor) }
        var excluded = url
        try excludeFromBackup(&excluded)
        try data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { throw GalleryError.invalidImage }
            var offset = 0
            while offset < bytes.count {
                let written = Darwin.write(descriptor, start.advanced(by: offset), bytes.count - offset)
                if written < 0 && errno == EINTR { continue }
                guard written > 0 else { throw ioError("Write image") }
                offset += written
            }
        }
        guard Darwin.fsync(descriptor) == 0 else { throw ioError("Flush image") }
    }

    private static func syncDirectory(_ url: URL) throws {
        let descriptor = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw ioError("Open storage directory") }
        defer { Darwin.close(descriptor) }
        guard Darwin.fsync(descriptor) == 0 else { throw ioError("Flush storage directory") }
    }

    private static func ioError(_ operation: String) -> GalleryError {
        .storage("\(operation): \(String(cString: strerror(errno)))")
    }

    private func removeUnused(_ url: URL) {
        guard files.fileExists(atPath: url.path) else { return }
        do { try files.removeItem(at: url) }
        catch {
            logger.error("Unused Gallery file cleanup deferred: \(error.localizedDescription, privacy: .public)")
        }
    }
}
