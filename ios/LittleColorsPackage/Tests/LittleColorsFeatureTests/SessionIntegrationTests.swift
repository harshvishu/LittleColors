import Foundation
import Testing
@testable import LittleColorsFeature

@MainActor struct SessionIntegrationTests {
    private func withSession(autoSave: Bool = true, setIdleTimer: @escaping @MainActor (Bool) -> Void = { _ in },
                             _ body: (PlaySession) async throws -> Void) async throws {
        let suite = "LittleColors.session.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            if FileManager.default.fileExists(atPath: root.path) {
                do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) }
            }
        }
        var preferences = PlayPreferences()
        preferences.mode = .freehand
        preferences.sounds = false
        preferences.music = false
        preferences.autoSaveGallery = autoSave
        try preferences.save(defaults: defaults)
        let session = try PlaySession(defaults: defaults, galleryStore: GalleryStore(rootURL: root),
                                      setIdleTimer: setIdleTimer)
        do {
            try await body(session)
        } catch {
            session.home()
            _ = await session.lastSave?.value
            throw error
        }
        session.home()
        _ = await session.lastSave?.value
    }

    private func stroke(_ session: PlaySession, offset: Double = 0) {
        session.coloring.beginTouch(at: PaintPoint(x: 20 + offset, y: 20))
        session.coloring.moveTouch(to: PaintPoint(x: 40 + offset, y: 40))
        session.coloring.endTouch()
    }

    @Test func navigationSavesTheOldDrawingBeforeOpeningTheNext() async throws {
        try await withSession { session in
            session.start()
            stroke(session)
            session.next()
            let save = try #require(session.lastSave)
            let item = try #require(await save.value)
            #expect(item.title == "Balloon")
            #expect(session.picture.name == "Apple")
            #expect(try await session.galleryStore.list().count == 1)
            #expect(session.errorMessage == nil)
        }
    }

    @Test func completedFreehandReplacesItsEarlierSnapshotWithoutDuplicates() async throws {
        try await withSession { session in
            session.start()
            stroke(session)
            session.setActive(false)
            let firstTask = try #require(session.lastSave)
            let first = try #require(await firstTask.value)
            let before = try await session.galleryStore.imageData(first.id)
            session.setActive(true)
            stroke(session, offset: 140)
            session.coloring.finish()
            let lastTask = try #require(session.lastSave)
            let last = try #require(await lastTask.value)
            #expect(first.id == last.id)
            #expect(try await session.galleryStore.list().count == 1)
            #expect(try await session.galleryStore.imageData(last.id) != before)
            #expect(session.errorMessage == nil)
        }
    }

    @Test func autoSaveOffStillAllowsOneThrottledManualCapture() async throws {
        try await withSession(autoSave: false) { session in
            session.start()
            stroke(session)
            #expect(session.lastSave == nil)
            session.manualCapture()
            session.manualCapture()
            let task = try #require(session.lastSave)
            let item = try #require(await task.value)
            #expect(!item.autoSaved)
            #expect(try await session.galleryStore.list().count == 1)
            #expect(session.errorMessage == nil)
        }
    }

    @Test func interruptedVisibleRevealStillAutoSavesExactlyOnce() async throws {
        try await withSession { session in
            session.preferences.learningSelected = true
            session.preferences.learningBook = .numbers
            session.preferences.lessonIndex = 2
            session.start()
            let intro = try #require(session.introTask)
            await intro.value
            #expect(!session.introVisible)
            #expect(!session.resumeRequired)
            session.tracing.beginTouch(at: PaintPoint(x: 160, y: 150))
            for _ in 0..<120 { session.tracing.advance(milliseconds: 64) }
            session.tracing.endTouch()
            let deadline = ContinuousClock.now.advanced(by: .seconds(3))
            while !session.revealed && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(session.revealed)
            session.setActive(false)
            let task = try #require(session.lastSave)
            let item = try #require(await task.value)
            #expect(item.modeTag == LearningBook.numbers.rawValue)
            session.setActive(true)
            try await Task.sleep(for: .milliseconds(250))
            #expect(try await session.galleryStore.list().count == 1)
            #expect(session.errorMessage == nil)
        }
    }

    @Test func interruptionRequiresResumeWithoutLosingInkOrKeepingTheScreenAwake() async throws {
        var awake: Bool?
        try await withSession(autoSave: false, setIdleTimer: { awake = $0 }) { session in
            session.start()
            stroke(session)
            let before = try session.coloring.snapshot(width: 320, height: 300, dark: false)
            session.interrupt()
            #expect(session.resumeRequired)
            #expect(awake == false)
            session.resume()
            #expect(!session.resumeRequired)
            #expect(awake == true)
            #expect(try session.coloring.snapshot(width: 320, height: 300, dark: false).rgba == before.rgba)
        }
    }

    @Test func cancelledExportCannotPresentAQueuedSystemSheet() async throws {
        try await withSession(autoSave: false) { session in
            session.start()
            session.manualCapture()
            let save = try #require(session.lastSave)
            let item = try #require(await save.value)
            session.requestExport(item, share: true, fromGallery: false)
            let export = try #require(session.exportTask)
            session.exportFinished()
            await export.value
            #expect(session.exportSheet == nil)
            #expect(session.preparingExport == nil)
            #expect(session.resumeRequired)
            #expect(session.errorMessage == nil)
        }
    }
}
