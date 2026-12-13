import Foundation
import Observation
import SwiftUI
import UIKit

enum ExportSheet: Identifiable {
    case guidance, share(URL), document(URL)
    var id: String {
        switch self {
        case .guidance: "guidance"
        case .share(let url): "share-\(url.absoluteString)"
        case .document(let url): "document-\(url.absoluteString)"
        }
    }
}

@MainActor @Observable
final class PlaySession {
    let catalog: ArtworkCatalog
    let galleryStore: GalleryStore
    let coloring = DrawingEngine()
    let tracing = DrawingEngine()
    var preferences: PlayPreferences {
        didSet {
            do { try preferences.save(defaults: defaults) } catch { report(error) }
            if !preferences.autoSaveGallery { debounce?.cancel(); debounce = nil }
            syncAudio()
        }
    }
    var playing = false
    var active = true
    var revealed = false
    var introVisible = false
    var flipAngle = 0.0
    var transitioning = false
    var countState = LessonCountState(total: 1)
    var bounceSlot: Int?
    var bounceAll = false
    var celebration = 0
    var holdFeedback: HoldFeedback?
    var galleryVisible = false
    var galleryCount = 0
    var galleryRefresh = UUID()
    var helpVisible = false
    var privacyVisible = false
    var errorMessage: String?
    var toast: String?
    var shutter = false
    var exportSheet: ExportSheet?
    var exportFromGallery = false
    var exportInformation = ""
    var preparingExport: UUID?
    var resumeRequired = false
    var guidedAccess = UIAccessibility.isGuidedAccessEnabled
    @ObservationIgnored private var drawingID = UUID()
    @ObservationIgnored private var bounceID = UUID()
    @ObservationIgnored private var lastCamera = -Double.infinity
    @ObservationIgnored private(set) var introTask: Task<Void, Never>?
    @ObservationIgnored private(set) var transitionTask: Task<Void, Never>?
    @ObservationIgnored private var speechTask: Task<Void, Never>?
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private(set) var lastSave: Task<GalleryItem?, Never>?
    @ObservationIgnored private(set) var exportTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let setIdleTimer: @MainActor (Bool) -> Void
    @ObservationIgnored private var pendingExport: (id: UUID, item: UUID, share: Bool)?
    @ObservationIgnored private var nextExportSheet: ExportSheet?
    @ObservationIgnored private lazy var audio = AudioService { [weak self] in self?.errorMessage = $0 }

    init(defaults: UserDefaults = .standard, galleryStore: GalleryStore? = nil,
         setIdleTimer: @escaping @MainActor (Bool) -> Void = { UIApplication.shared.isIdleTimerDisabled = $0 }) throws {
        self.defaults = defaults
        self.setIdleTimer = setIdleTimer
        catalog = try ArtworkCatalog.load()
        preferences = try PlayPreferences.load(defaults: defaults)
        self.galleryStore = try galleryStore ?? GalleryStore()
        coloring.onEvent = { [weak self] in self?.handle($0) }
        tracing.onEvent = { [weak self] in self?.handle($0) }
        audio.onPlaybackInterrupted = { [weak self] in self?.interrupt() }
    }

    var engine: DrawingEngine { preferences.learningSelected ? tracing : coloring }
    var picture: ColoringPicture { catalog.pictures[preferences.page] }
    var lesson: LearningLesson { catalog.lessons(preferences.learningBook)[preferences.lessonIndex] }
    var theme: StudioTheme { StudioTheme(dark: preferences.darkMode) }
    var acceptingInput: Bool { playing && active && !resumeRequired && exportSheet == nil && !introVisible && !transitioning && !revealed }
    var currentTitle: String { preferences.learningSelected ? lesson.revealCaption : picture.name }

    func refreshGallery() async {
        do { galleryCount = try await galleryStore.list().count }
        catch { report(error) }
    }

    func start() {
        flushDebounce()
        cancelTimers()
        drawingID = UUID()
        revealed = false
        bounceSlot = nil
        bounceAll = false
        bounceID = UUID()
        transitioning = false
        flipAngle = 0
        resumeRequired = false
        playing = true
        if preferences.learningSelected {
            countState = LessonCountState(total: lesson.count)
            tracing.open(lesson: lesson, mode: preferences.learningFollow ? .follow : .assisted)
            introVisible = true
        } else {
            introVisible = false
            coloring.open(picture: picture, mode: preferences.mode)
        }
        audio.nextDrawing()
        syncAudio()
        if introVisible {
            audio.speak(lesson.introAudio)
            scheduleIntroEnd()
        }
        setIdleTimer(true)
    }

    func home(endPlay: Bool = false) {
        flushDebounce()
        engine.cancelTouch()
        cancelTimers()
        holdFeedback = nil
        playing = false
        resumeRequired = false
        audio.stop()
        setIdleTimer(false)
        if endPlay && guidedAccess { helpVisible = true }
    }

    func next() {
        flushDebounce()
        if preferences.learningSelected {
            let index = preferences.lessonIndex + 1
            if index >= catalog.lessons(preferences.learningBook).count { home(); return }
            preferences.lessonIndex = index
        } else {
            preferences.page = (preferences.page + 1) % catalog.pictures.count
        }
        start()
    }

    func clear() {
        flushDebounce()
        drawingID = UUID()
        engine.clear()
    }

    func toggleTheme() {
        engine.cancelTouch()
        preferences.darkMode.toggle()
    }

    func setFeedback(_ value: HoldFeedback?) {
        if value != nil && holdFeedback == nil { engine.cancelTouch() }
        if holdFeedback != value { holdFeedback = value }
    }

    func pick(_ swatch: PaletteSwatch) {
        engine.pick(swatch.color)
        audio.speak("audio/coloring/colors/\(Self.slug(swatch.name)).wav")
    }

    func replay() {
        if preferences.learningSelected {
            audio.speak(revealed ? lesson.revealAudio : lesson.introAudio)
            if revealed { bounce(slot: nil) }
        } else if engine.status.done {
            audio.speak("audio/coloring/speech/\(Self.slug(picture.name)).wav")
        }
    }

    func count(_ slot: Int) {
        let value = countState.tap(slot)
        bounce(slot: slot)
        audio.speak("audio/learning/speech/count_\(value).wav")
    }

    func manualCapture() {
        let now = CACurrentMediaTime()
        guard now - lastCamera >= 0.9 else { return }
        lastCamera = now
        _ = capture(autoSaved: false, reuseSession: false, announce: true)
    }

    func shareCurrent() {
        let identity = drawingID
        guard let save = capture(autoSaved: false, reuseSession: preferences.mode == .freehand && !preferences.learningSelected) else { return }
        Task {
            if let item = await save.value, playing, active, drawingID == identity {
                requestExport(item, share: true, fromGallery: false)
            }
        }
    }

    func requestExport(_ item: GalleryItem, share: Bool, fromGallery: Bool) {
        guard pendingExport == nil else { return }
        flushDebounce()
        engine.cancelTouch()
        cancelTimers()
        audio.stop()
        exportFromGallery = fromGallery
        pendingExport = (UUID(), item.id, share)
        resumeRequired = playing
        setIdleTimer(false)
        guidedAccessChanged()
        if guidedAccess {
            exportInformation = "End Guided Access with the system side or Home button shortcut and your passcode. Then tap Continue here."
            exportSheet = .guidance
        } else { continueExport() }
    }

    func continueExport() {
        guidedAccessChanged()
        guard !guidedAccess else {
            exportInformation = "Guided Access is still active. End it using the system controls before continuing."
            return
        }
        guard let request = pendingExport, preparingExport == nil else { return }
        preparingExport = request.id
        exportTask = Task {
            defer { if preparingExport == request.id { preparingExport = nil } }
            guard !Task.isCancelled, pendingExport?.id == request.id else { return }
            do {
                let url = try await galleryStore.exportURL(request.item)
                guard !Task.isCancelled, pendingExport?.id == request.id else { return }
                guard !UIAccessibility.isGuidedAccessEnabled else {
                    exportInformation = "Guided Access was enabled. End it before continuing."
                    exportSheet = .guidance
                    return
                }
                guard active else { pendingExport = nil; exportSheet = nil; return }
                let destination: ExportSheet = request.share ? .share(url) : .document(url)
                if exportSheet != nil {
                    nextExportSheet = destination
                    exportSheet = nil
                } else { exportSheet = destination }
            } catch {
                report(error)
                exportSheet = nil
                pendingExport = nil
            }
        }
    }

    func exportFinished() {
        exportTask?.cancel()
        exportTask = nil
        pendingExport = nil
        preparingExport = nil
        nextExportSheet = nil
        exportSheet = nil
    }

    func exportDismissed() {
        if let next = nextExportSheet {
            nextExportSheet = nil
            exportSheet = next
            return
        }
        pendingExport = nil
        preparingExport = nil
        exportSheet = nil
        exportTask?.cancel()
        exportTask = nil
        if playing { resumeRequired = true }
    }

    func resume() {
        resumeRequired = false
        setIdleTimer(playing && active)
        guidedAccessChanged()
        syncAudio()
        if introVisible { scheduleIntroEnd() }
        if engine.status.traceComplete && !revealed { reveal() }
    }

    func guidedAccessChanged() { guidedAccess = UIAccessibility.isGuidedAccessEnabled }

    func setActive(_ value: Bool) {
        active = value
        guidedAccessChanged()
        if !value {
            flushDebounce()
            engine.cancelTouch()
            cancelTimers()
            holdFeedback = nil
            audio.stop()
        } else {
            syncAudio()
            if introVisible && !resumeRequired { scheduleIntroEnd() }
            if playing && engine.status.traceComplete && !revealed && !resumeRequired { reveal() }
        }
        setIdleTimer(playing && value && !resumeRequired)
    }

    func interrupt() {
        engine.cancelTouch()
        flushDebounce()
        cancelTimers()
        holdFeedback = nil
        resumeRequired = playing
        setIdleTimer(false)
        audio.stop()
    }

    func report(_ error: Error) { errorMessage = error.localizedDescription }

    private func syncAudio() {
        if revealed { audio.suspendForReveal() }
        audio.sync(playing: playing, active: active && !resumeRequired && exportSheet == nil,
                   sounds: preferences.sounds, music: preferences.music)
    }

    private func scheduleIntroEnd() {
        introTask?.cancel()
        let identity = drawingID
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(1200))
        introTask = Task {
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            guard !Task.isCancelled, drawingID == identity, active, playing, !resumeRequired else { return }
            introVisible = false
        }
    }

    private func handle(_ event: BoardEvent) {
        guard playing else { return }
        switch event {
        case .cue(let cue): audio.cue(cue)
        case .pencil(let moving): audio.pencil(moving && acceptingInput)
        case .replay: replay()
        case .traceCompleted: reveal()
        case .completed:
            celebration += 1
            debounce?.cancel()
            debounce = nil
            if preferences.autoSaveGallery {
                _ = capture(autoSaved: true, reuseSession: preferences.mode == .freehand)
            }
            let identity = drawingID
            speechTask = Task {
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                guard !Task.isCancelled, playing, active, !resumeRequired, drawingID == identity else { return }
                replay()
            }
        case .freehandStrokeEnded:
            guard preferences.autoSaveGallery else { return }
            debounce?.cancel()
            let identity = drawingID
            debounce = Task {
                do { try await Task.sleep(for: .milliseconds(900)) } catch { return }
                guard !Task.isCancelled, identity == drawingID, preferences.autoSaveGallery else { return }
                debounce = nil
                _ = capture(autoSaved: true, reuseSession: true)
            }
        }
    }

    private func reveal() {
        guard !revealed, !transitioning, playing, active, !resumeRequired else { return }
        transitioning = true
        audio.suspendForReveal()
        let identity = drawingID
        transitionTask = Task {
            guard !Task.isCancelled, drawingID == identity, active, playing, !resumeRequired else { return }
            withAnimation(.easeIn(duration: 0.17)) { flipAngle = 90 }
            do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
            guard !Task.isCancelled, drawingID == identity, active, playing, !resumeRequired else { return }
            revealed = true
            if preferences.autoSaveGallery { _ = capture(autoSaved: true, reuseSession: false) }
            flipAngle = -90
            withAnimation(.easeOut(duration: 0.17)) { flipAngle = 0 }
            do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
            guard !Task.isCancelled, drawingID == identity, active, playing, !resumeRequired else { return }
            transitioning = false
            celebration += 1
            audio.cue(.ready)
            audio.speak(lesson.revealAudio)
        }
    }

    private func bounce(slot: Int?) {
        let identity = UUID()
        bounceID = identity
        bounceSlot = slot
        bounceAll = slot == nil
        Task {
            do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
            guard identity == bounceID else { return }
            bounceSlot = nil
            bounceAll = false
        }
    }

    private func flushDebounce() {
        guard debounce != nil else { return }
        debounce?.cancel()
        debounce = nil
        if preferences.autoSaveGallery { _ = capture(autoSaved: true, reuseSession: true) }
    }

    private func cancelTimers() {
        introTask?.cancel()
        transitionTask?.cancel()
        speechTask?.cancel()
        introTask = nil
        transitionTask = nil
        speechTask = nil
        transitioning = false
        flipAngle = 0
    }

    private func capture(autoSaved: Bool, reuseSession: Bool, announce: Bool = false) -> Task<GalleryItem?, Never>? {
        do {
            let image = try revealed && preferences.learningSelected
                ? revealRaster() : engine.snapshot(width: 960, height: 900, dark: preferences.darkMode)
            let date = Date()
            let title = currentTitle
            let label = preferences.learningSelected ? "\(preferences.learningBook.label) Learning" : preferences.mode.label
            let tag = preferences.learningSelected ? preferences.learningBook.rawValue : preferences.mode.rawValue
            let dark = preferences.darkMode
            let item = GalleryItem(id: reuseSession ? drawingID : UUID(), title: title, modeTag: tag,
                                   modeLabel: label, createdAt: date, updatedAt: date,
                                   darkMode: dark, autoSaved: autoSaved)
            let prior = lastSave
            let save = Task<GalleryItem?, Never> {
                _ = await prior?.value
                do {
                    let png = try await Task.detached(priority: .utility) {
                        try KeepsakeRenderer.render(artwork: image, title: title, modeLabel: label, date: date, dark: dark)
                    }.value
                    let saved = try await galleryStore.save(png, item: item)
                    galleryRefresh = UUID()
                    await refreshGallery()
                    if announce { notify("Saved snapshot to Gallery") }
                    return saved
                } catch { report(error); return nil }
            }
            lastSave = save
            return save
        } catch { report(error); return nil }
    }

    private func revealRaster() throws -> RasterArtwork {
        try LearningRevealRenderer.render(lesson: lesson, dark: preferences.darkMode, width: 960, height: 700)
    }

    private func notify(_ message: String) {
        toastTask?.cancel()
        toast = message
        shutter = true
        toastTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                shutter = false
                try await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                toast = nil
            } catch { return }
        }
    }

    static func slug(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "_")
    }
}
