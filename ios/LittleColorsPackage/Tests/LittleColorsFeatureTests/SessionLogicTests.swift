import Foundation
import Testing
@testable import LittleColorsFeature

struct SessionLogicTests {
    @Test func countUsesTapOrderAndReplayDoesNotResetIt() {
        var state = LessonCountState(total: 3)
        #expect(state.tap(2) == 1)
        #expect(state.tap(2) == 1)
        #expect(state.tap(0) == 2)
        #expect(state.assigned == [2, 0, 1])
        #expect(state.tap(1) == 3)
        #expect(state.tap(0) == 1)
        #expect(state.assigned == [1, 0, 0])
    }

    @Test func holdCancellationAndThresholdCannotCompleteTwice() {
        var timing = HoldTiming()
        timing.begin(at: 10)
        let early = timing.complete(at: 11.999, duration: 2)
        #expect(!early)
        timing.cancel()
        let canceled = timing.complete(at: 20, duration: 2)
        #expect(!canceled)
        timing.begin(at: 30)
        let finished = timing.complete(at: 32, duration: 2)
        let repeated = timing.complete(at: 33, duration: 2)
        #expect(finished)
        #expect(!repeated)
    }

    @Test func localPreferencesRetainIndependentBookSelections() throws {
        let suite = "LittleColors.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var value = try PlayPreferences.load(defaults: defaults)
        value.learningAbcLesson = 25
        value.learningNumbersLesson = 9
        value.learningBook = .numbers
        value.mode = .freehand
        value.music = true
        value.sounds = false
        value.darkMode = true
        value.autoSaveGallery = false
        try value.save(defaults: defaults)
        #expect(try PlayPreferences.load(defaults: defaults) == value)
        value.learningBook = .abc
        #expect(value.lessonIndex == 25)
        value.learningBook = .numbers
        #expect(value.lessonIndex == 9)
    }

    @Test func invalidSavedSelectionIsReportedInsteadOfResetSilently() throws {
        let suite = "LittleColors.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var value = PlayPreferences()
        value.page = 100
        try value.save(defaults: defaults)
        #expect(throws: LittleColorsError.self) { try PlayPreferences.load(defaults: defaults) }
    }

    @Test @MainActor func everyCatalogAudioReferenceResolvesInTheBuiltBundle() throws {
        let catalog = try ArtworkCatalog.load()
        for picture in catalog.pictures {
            #expect(try ArtworkCatalog.resourceURL("audio/coloring/speech/\(PlaySession.slug(picture.name)).wav").isFileURL)
            for swatch in picture.swatches {
                #expect(try ArtworkCatalog.resourceURL("audio/coloring/colors/\(PlaySession.slug(swatch.name)).wav").isFileURL)
            }
        }
        for lesson in catalog.abc + catalog.numbers {
            #expect(try ArtworkCatalog.resourceURL(lesson.introAudio).isFileURL)
            #expect(try ArtworkCatalog.resourceURL(lesson.revealAudio).isFileURL)
        }
        for count in 1...10 {
            #expect(try ArtworkCatalog.resourceURL("audio/learning/speech/count_\(count).wav").isFileURL)
        }
    }
}
