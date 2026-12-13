import AVFAudio
import Foundation
import Testing
@testable import LittleColorsFeature

@Suite(.serialized)
@MainActor
struct AudioTests {
    @Test func soundAndMusicPreferencesAreIndependent() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start(sounds: false)
        let music = try #require(h.voices.first)
        h.clock.advance(by: 0.9)
        #expect(music.loop && music.isPlaying)
        #expect(abs(music.volume - 0.5) < 0.001)
        h.service.cue(.ready)
        h.service.pencil(true)
        h.service.speak("audio/learning/speech/abc_a_intro.wav")
        h.clock.advance(by: 1)
        #expect(h.voices.count == 1)
        h.service.sync(playing: true, active: true, sounds: true, music: false)
        #expect(music.stopped)
        h.service.cue(.ready)
        #expect(h.voices.last?.volume == 0.25)
        h.service.pencil(true)
        h.clock.advance(by: 0.12)
        #expect(abs((h.voices.last?.volume ?? 0) - 0.18) < 0.001)
        h.service.sync(playing: true, active: true, sounds: false, music: false)
        #expect(h.voices.allSatisfy { $0.stopped })
        #expect(h.clock.pendingCount == 0)
    }

    @Test func touchIsThrottledButOtherCuesReplaceImmediately() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start(music: false)
        h.service.cue(.touch)
        let first = try #require(h.voices.first)
        h.clock.advance(by: 0.2)
        h.service.cue(.touch)
        #expect(h.voices.count == 1)
        h.service.cue(.swatch)
        #expect(first.stopped)
        #expect(h.voices.last?.path == "audio/raw/swatch.wav")
        h.clock.advance(by: 0.251)
        h.service.cue(.touch)
        #expect(h.voices.count == 3)
        #expect(h.voices.last?.volume == 0.25)
    }

    @Test func musicCrossfadesAndNeverImmediatelyRepeats() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start()
        let old = try #require(h.voices.first)
        h.clock.advance(by: 0.9)
        h.service.nextDrawing()
        let new = try #require(h.voices.last)
        #expect(old.path != new.path)
        #expect(old.isPlaying && new.isPlaying)
        #expect(new.volume == 0)
        h.clock.advance(by: 0.33)
        #expect(abs(old.volume - 0.5 * (1 - 0.33 / 0.65)) < 0.025)
        #expect(abs(new.volume - 0.5 * 0.33 / 0.85) < 0.025)
        h.clock.advance(by: 0.34)
        #expect(old.stopped && new.isPlaying)
        h.clock.advance(by: 0.22)
        #expect(abs(new.volume - 0.5) < 0.001)
        for _ in 0..<15 {
            let previous = try #require(h.voices.last?.path)
            h.service.nextDrawing()
            #expect(h.voices.last?.path != previous)
            h.clock.advance(by: 0.9)
        }
        #expect(h.clock.pendingCount == 0)
        for current in 0..<5 {
            for value in 0..<4 {
                let next = pickNextAudioTrack(total: 5, current: current, random: { _ in value })
                #expect(next != current && (0..<5).contains(next))
            }
        }
        #expect(pickNextAudioTrack(total: 5, current: -1, random: { $0 - 1 }) == 4)
        #expect(pickNextAudioTrack(total: 1, current: 0, random: { _ in 0 }) == 0)
    }

    @Test func speechDucksAllTracksAndCompletionOnlyUnducks() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start()
        h.clock.advance(by: 0.9)
        let first = try #require(h.voices.first)
        h.service.nextDrawing()
        h.clock.advance(by: 0.15)
        let second = try #require(h.voices.last)
        let beforeFirst = first.volume
        let beforeSecond = second.volume
        h.service.speak("audio/coloring/colors/apple.wav")
        h.clock.advance(by: 0)
        let speech = try #require(h.voices.last)
        #expect(h.service.isSpeaking)
        #expect(speech.volume == 0.25 && !speech.loop)
        #expect(abs(first.volume / beforeFirst - 0.34 / 0.5) < 0.001)
        #expect(abs(second.volume / beforeSecond - 0.34 / 0.5) < 0.001)
        speech.completion?()
        #expect(!h.service.isSpeaking && speech.stopped)
        #expect(first.isPlaying && second.isPlaying)
        #expect(abs(first.volume - beforeFirst) < 0.001)
        #expect(abs(second.volume - beforeSecond) < 0.001)
    }

    @Test func staleSpeechCannotPlayOrUnduckItsReplacement() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start()
        h.clock.advance(by: 0.9)
        let music = try #require(h.voices.first)
        h.service.speak("first.wav")
        h.service.speak("second.wav")
        h.clock.fireCancelled()
        h.clock.advance(by: 0)
        #expect(h.voices.filter { $0.path == "first.wav" }.isEmpty)
        let old = try #require(h.voices.last)
        let staleCompletion = old.completion
        let staleFailure = old.failure
        h.service.speak("third.wav")
        h.clock.advance(by: 0)
        #expect(old.stopped && h.service.isSpeaking)
        staleCompletion?()
        staleFailure?("Stale failure")
        #expect(h.service.isSpeaking)
        #expect(music.volume == 0.34)
        #expect(h.errors.isEmpty)
        h.service.stopSpeech()
        #expect(!h.service.isSpeaking && music.volume == 0.5 && music.isPlaying)
    }

    @Test func soundsOffCancelsQueuedAndActiveSpeechWithoutStoppingMusic() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start()
        h.clock.advance(by: 0.9)
        let music = try #require(h.voices.first)
        h.service.speak("queued.wav")
        h.service.sync(playing: true, active: true, sounds: false, music: true)
        h.clock.fireCancelled()
        h.clock.advance(by: 0.1)
        #expect(h.voices.count == 1)
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        h.service.speak("active.wav")
        h.clock.advance(by: 0)
        let speech = try #require(h.voices.last)
        h.service.sync(playing: true, active: true, sounds: false, music: true)
        #expect(speech.stopped && !h.service.isSpeaking)
        #expect(music.isPlaying && music.volume == 0.5)
    }

    @Test func pencilStopsQuicklyAndDoesNotRestartAfterCancellation() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start(music: false)
        h.service.pencil(false)
        #expect(h.voices.isEmpty)
        h.service.pencil(true)
        let pencil = try #require(h.voices.first)
        #expect(pencil.volume == 0 && pencil.loop)
        h.clock.advance(by: 0.09)
        #expect(abs(pencil.volume - 0.18) < 0.001)
        h.service.pencil(false)
        h.clock.advance(by: 0.06)
        #expect(pencil.volume > 0 && pencil.volume < 0.18)
        h.service.pencil(true)
        h.clock.advance(by: 0.09)
        #expect(h.voices.count == 1 && !pencil.stopped)
        #expect(abs(pencil.volume - 0.18) < 0.001)
        h.service.pencil(false)
        h.clock.advance(by: 0.121)
        #expect(pencil.stopped && h.clock.pendingCount == 0)
        h.clock.fireCancelled()
        #expect(h.voices.count == 1)
    }

    @Test func revealShortensEveryOutgoingFadeAndPersistsUntilNewDrawing() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start()
        h.clock.advance(by: 0.9)
        h.service.nextDrawing()
        h.clock.advance(by: 0.1)
        h.service.nextDrawing()
        h.clock.advance(by: 0.1)
        let music = h.voices
        #expect(music.count == 3 && music.allSatisfy { $0.isPlaying })
        h.service.suspendForReveal()
        h.clock.advance(by: 0.24)
        #expect(music.allSatisfy { $0.stopped })
        h.service.sync(playing: true, active: true, sounds: false, music: true)
        h.service.sync(playing: true, active: false, sounds: true, music: true)
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        h.service.speak("reveal.wav")
        h.clock.advance(by: 0)
        h.voices.last?.completion?()
        #expect(h.voices.filter { $0.loop }.count == 3)
        h.service.nextDrawing()
        #expect(h.voices.last?.loop == true)
        #expect(h.voices.last?.isPlaying == true)
        #expect(h.clock.pendingCount == 1)
    }

    @Test(arguments: [false, true])
    func pauseAndStopKillAllCrossfadesTimersAndQueuedSpeech(endSession: Bool) throws {
        let h = AudioHarness()
        h.start()
        h.clock.advance(by: 0.9)
        h.service.nextDrawing()
        h.service.pencil(true)
        h.service.cue(.finish)
        h.service.speak("queued.wav")
        let count = h.voices.count
        if endSession {
            h.service.stop()
        } else {
            h.service.sync(playing: true, active: false, sounds: true, music: true)
        }
        #expect(h.voices.allSatisfy { $0.stopped })
        #expect(h.clock.pendingCount == 0)
        h.clock.fireCancelled()
        h.clock.advance(by: 5)
        #expect(h.voices.count == count)
        #expect(h.session.deactivations == 1)
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        #expect(h.voices.count == count + 1)
        #expect(h.voices.last?.loop == true)
        #expect(!h.service.isSpeaking)
        h.service.stop()
    }

    @Test func navigationCancelsSpeechAndPencilEvenWhileMusicIsDisabled() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.start(music: false)
        h.service.pencil(true)
        h.service.speak("queued.wav")
        h.service.nextDrawing()
        h.clock.fireCancelled()
        h.clock.advance(by: 1)
        #expect(h.voices.count == 1 && h.voices[0].stopped)
        #expect(h.clock.pendingCount == 0)
    }

    @Test func interruptionAndHeadphoneRemovalCancelInputAndNeverResumeSpeech() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        var cancellations = 0
        h.service.onPlaybackInterrupted = { cancellations += 1 }
        h.start()
        h.service.nextDrawing()
        h.service.pencil(true)
        h.service.speak("queued.wav")
        h.session.onEvent?(.interruptionBegan)
        #expect(cancellations == 1 && h.voices.allSatisfy { $0.stopped })
        #expect(h.clock.pendingCount == 0)
        let count = h.voices.count
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        h.clock.fireCancelled()
        #expect(h.voices.count == count)
        h.session.onEvent?(.interruptionEnded(shouldResume: true))
        #expect(h.voices.count == count + 1 && h.voices.last?.loop == true)
        h.session.onEvent?(.routeLost)
        #expect(cancellations == 2 && h.voices.allSatisfy { $0.stopped })
        h.clock.advance(by: 2)
        #expect(h.voices.count == count + 1)
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        #expect(h.voices.count == count + 2)
        #expect(!h.service.isSpeaking)
        h.session.onEvent?(.interruptionBegan)
        h.session.onEvent?(.interruptionEnded(shouldResume: false))
        #expect(h.voices.allSatisfy { $0.stopped })
        h.service.sync(playing: true, active: false, sounds: true, music: true)
        h.session.onEvent?(.interruptionEnded(shouldResume: true))
        #expect(h.voices.allSatisfy { $0.stopped })
    }

    @Test func loadPreparationPlaybackAndSessionFailuresAreReportedAndCleanedUp() throws {
        let h = AudioHarness()
        defer { h.service.stop() }
        h.failLoading = true
        h.start()
        #expect(h.errors.count == 1 && h.voices.isEmpty)
        h.service.speak("bad.wav")
        h.clock.advance(by: 0)
        #expect(h.errors.count == 2 && !h.service.isSpeaking)
        h.failLoading = false
        h.failPlaying = true
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        #expect(h.errors.count == 3 && h.voices.allSatisfy { $0.stopped })
        h.failPlaying = false
        h.service.sync(playing: true, active: true, sounds: true, music: true)
        let music = try #require(h.voices.last)
        music.failure?("Decoder failure")
        #expect(music.stopped && h.errors.last == "Decoder failure")
        h.service.stop()
        h.session.failActivation = true
        let count = h.voices.count
        h.start()
        #expect(h.voices.count == count)
        #expect(h.errors.last?.contains("activate") == true)
        h.session.failActivation = false
        h.start()
        h.session.failDeactivation = true
        h.service.stop()
        #expect(h.errors.last?.contains("deactivate") == true)
        #expect(h.clock.pendingCount == 0)
    }

    @Test func everyBundledWAVDecodesWithPositiveFramesAndPCMEnergy() throws {
        let session = AmbientAudioSession()
        try session.activate()
        defer {
            do { try session.deactivate() } catch { Issue.record(error) }
        }
        let directory = try ArtworkCatalog.resourceURL("audio")
        let paths = try FileManager.default.subpathsOfDirectory(atPath: directory.path)
            .filter { $0.lowercased().hasSuffix(".wav") }.sorted()
        #expect(paths.count == 254)
        var verified = 0
        for relativePath in paths {
            let path = "audio/\(relativePath)"
            do {
                let voice = try BundledAudioVoice(path: path)
                defer { voice.stop() }
                #expect(voice.duration > 0, "\(path) has a positive AVAudioPlayer duration")
                let file = try AVAudioFile(forReading: ArtworkCatalog.resourceURL(path),
                                           commonFormat: .pcmFormatFloat32, interleaved: false)
                #expect(file.length > 0, "\(path) has decoded PCM frames")
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                           frameCapacity: 4096))
                var frames: AVAudioFramePosition = 0
                var energy: Double = 0
                while file.framePosition < file.length {
                    try file.read(into: buffer)
                    let length = Int(buffer.frameLength)
                    guard length > 0 else {
                        Issue.record("Decoder stopped before the end of \(path)")
                        break
                    }
                    let channels = try #require(buffer.floatChannelData)
                    for channel in 0..<Int(file.processingFormat.channelCount) {
                        for sample in UnsafeBufferPointer(start: channels[channel], count: length) {
                            energy += Double(sample) * Double(sample)
                        }
                    }
                    frames += AVAudioFramePosition(length)
                }
                #expect(frames == file.length, "\(path) decoded completely")
                #expect(energy.isFinite && energy > 0, "\(path) has finite, nonzero PCM energy")
                verified += 1
            } catch {
                Issue.record("Could not decode \(path): \(error.localizedDescription)")
            }
        }
        #expect(verified == 254)
    }

    @Test func actualBundledTracksCuesAndSpeechDecodeAndAdvance() async throws {
        let session = AmbientAudioSession()
        try session.activate()
        defer {
            do { try session.deactivate() } catch { Issue.record(error) }
        }
        #expect(AVAudioSession.sharedInstance().category == .ambient)
        #expect(AVAudioSession.sharedInstance().categoryOptions.contains(.mixWithOthers))
        let paths = AudioService.musicPaths + [
            "audio/raw/touch.wav", "audio/raw/swatch.wav", "audio/raw/ready.wav",
            "audio/raw/finish.wav", "audio/raw/pencil.wav",
            "audio/coloring/speech/apple.wav", "audio/coloring/speech/birthday_cake.wav",
            "audio/learning/speech/abc_a_intro.wav", "audio/learning/speech/numbers_3_reveal.wav",
            "audio/coloring/colors/apple.wav", "audio/learning/speech/count_1.wav",
        ]
        for path in paths {
            let voice = try BundledAudioVoice(path: path)
            defer { voice.stop() }
            #expect(voice.duration > 0.05, "\(path) has decoded frames")
            voice.volume = 0
            voice.loop = true
            try voice.play()
            try await Task.sleep(for: .milliseconds(90))
            #expect(voice.isPlaying, "\(path) started on AVAudioPlayer")
            #expect(voice.currentTime > 0.015, "\(path) advanced through actual audio frames")
            voice.stop()
            #expect(!voice.isPlaying)
        }
    }

    @Test func realServiceSpeechCompletionUnducksAndPauseStopsOutgoingPlayers() async throws {
        let session = AmbientAudioSession()
        var voices = [(String, BundledAudioVoice)]()
        var errors = [String]()
        let service = AudioService(clock: SystemAudioClock(), session: session, makeVoice: { path in
            let voice = try BundledAudioVoice(path: path)
            voices.append((path, voice))
            return voice
        }, random: { _ in 0 }, onError: { errors.append($0) })
        defer { service.stop() }
        service.sync(playing: true, active: true, sounds: true, music: true)
        try await Task.sleep(for: .milliseconds(900))
        let music = try #require(voices.first?.1)
        service.speak("audio/learning/speech/count_1.wav")
        try await waitUntil { service.isSpeaking }
        #expect(abs(music.volume - 0.34) < 0.01)
        let speech = try #require(voices.last?.1)
        #expect(speech.isPlaying && speech.duration > 0)
        try await waitUntil(timeout: speech.duration + 2) { !service.isSpeaking }
        #expect(music.isPlaying && abs(music.volume - 0.5) < 0.01)
        service.nextDrawing()
        service.nextDrawing()
        service.pencil(true)
        service.cue(.ready)
        try await Task.sleep(for: .milliseconds(90))
        #expect(voices.filter { $0.0.contains("lullaby") && $0.1.isPlaying }.count == 3)
        service.sync(playing: true, active: false, sounds: true, music: true)
        #expect(voices.allSatisfy { !$0.1.isPlaying })
        service.speak("audio/learning/speech/abc_a_intro.wav")
        try await Task.sleep(for: .milliseconds(100))
        #expect(!service.isSpeaking && voices.allSatisfy { !$0.1.isPlaying })
        #expect(errors.isEmpty)
    }

    @Test func missingAndSyntheticMalformedAndZeroFrameRecordingsSurfaceErrors() async throws {
        var errors = [String]()
        // Mono 22.05 kHz, 16-bit PCM with an empty data chunk.
        let zeroFrameWAV = Data([
            0x52, 0x49, 0x46, 0x46, 36, 0, 0, 0, 0x57, 0x41, 0x56, 0x45,
            0x66, 0x6d, 0x74, 0x20, 16, 0, 0, 0, 1, 0, 1, 0,
            0x22, 0x56, 0, 0, 0x44, 0xac, 0, 0, 2, 0, 16, 0,
            0x64, 0x61, 0x74, 0x61, 0, 0, 0, 0,
        ])
        let synthetic = [
            "synthetic/malformed.wav": Data("Not a WAV recording".utf8),
            "synthetic/zero-frames.wav": zeroFrameWAV,
        ]
        let service = AudioService(clock: SystemAudioClock(), session: AmbientAudioSession(),
                                   makeVoice: { path in
            if let data = synthetic[path] { return try BundledAudioVoice(data: data, path: path) }
            return try BundledAudioVoice(path: path)
        }, random: { _ in 0 }, onError: { errors.append($0) })
        defer { service.stop() }
        service.sync(playing: true, active: true, sounds: true, music: false)
        for (index, path) in [
            "audio/learning/speech/missing.wav", "synthetic/malformed.wav", "synthetic/zero-frames.wav",
        ].enumerated() {
            service.speak(path)
            try await waitUntil { errors.count == index + 1 }
            #expect(errors.last?.contains(path) == true)
            #expect(!service.isSpeaking)
        }
    }

    @Test func systemNotificationsStopRealPlayersAndNotifyTheBoardOwner() async throws {
        let center = NotificationCenter()
        let session = AmbientAudioSession(center: center)
        var voices = [BundledAudioVoice]()
        var errors = [String]()
        var cancellations = 0
        let unrelatedClock = FakeAudioClock()
        var unrelatedVoices = [FakeAudioVoice]()
        var unrelatedCancellations = 0
        let unrelated = AudioService(clock: unrelatedClock, session: AmbientAudioSession(),
                                     makeVoice: { path in
            let voice = FakeAudioVoice(path: path)
            unrelatedVoices.append(voice)
            return voice
        }, random: { _ in 0 }, onError: { errors.append($0) })
        defer { unrelated.stop() }
        unrelated.onPlaybackInterrupted = { unrelatedCancellations += 1 }
        unrelated.sync(playing: true, active: true, sounds: true, music: false)
        unrelated.speak("unrelated-intro.wav")
        unrelatedClock.advance(by: 0)
        #expect(unrelated.isSpeaking)
        let service = AudioService(clock: SystemAudioClock(), session: session, makeVoice: { path in
            let voice = try BundledAudioVoice(path: path)
            voices.append(voice)
            return voice
        }, random: { _ in 0 }, onError: { errors.append($0) })
        defer { service.stop() }
        service.onPlaybackInterrupted = { cancellations += 1 }
        service.sync(playing: true, active: true, sounds: true, music: true)
        service.nextDrawing()
        service.speak("audio/learning/speech/abc_a_intro.wav")
        try await waitUntil { service.isSpeaking }
        center.post(name: AVAudioSession.interruptionNotification,
                    object: AVAudioSession.sharedInstance(),
                    userInfo: [AVAudioSessionInterruptionTypeKey:
                        AVAudioSession.InterruptionType.began.rawValue])
        try await waitUntil { cancellations == 1 }
        #expect(voices.allSatisfy { !$0.isPlaying })
        #expect(!service.isSpeaking)
        #expect(unrelated.isSpeaking && unrelatedCancellations == 0)
        center.post(name: AVAudioSession.interruptionNotification,
                    object: AVAudioSession.sharedInstance(),
                    userInfo: [
                        AVAudioSessionInterruptionTypeKey:
                            AVAudioSession.InterruptionType.ended.rawValue,
                        AVAudioSessionInterruptionOptionKey:
                            AVAudioSession.InterruptionOptions.shouldResume.rawValue,
                    ])
        try await waitUntil { voices.last?.isPlaying == true }
        #expect(!service.isSpeaking)
        center.post(name: AVAudioSession.routeChangeNotification,
                    object: AVAudioSession.sharedInstance(),
                    userInfo: [AVAudioSessionRouteChangeReasonKey:
                        AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        try await waitUntil { cancellations == 2 }
        #expect(voices.allSatisfy { !$0.isPlaying })
        #expect(unrelated.isSpeaking && unrelatedCancellations == 0)
        #expect(unrelatedVoices.last?.isPlaying == true)
        #expect(errors.isEmpty)
    }

    private func waitUntil(timeout: TimeInterval = 2,
                           _ condition: @MainActor () -> Bool) async throws {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while !condition(), ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(condition())
    }
}

@MainActor
private final class FakeAudioClock: AudioClock {
    private final class Scheduled {
        let deadline: TimeInterval
        let action: @MainActor () -> Void
        var cancelled = false
        init(deadline: TimeInterval, action: @escaping @MainActor () -> Void) {
            self.deadline = deadline
            self.action = action
        }
    }

    private(set) var now: TimeInterval = 0
    private var scheduled = [Scheduled]()
    var pendingCount: Int { scheduled.filter { !$0.cancelled }.count }

    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> AudioCancellation {
        let item = Scheduled(deadline: now + delay, action: action)
        scheduled.append(item)
        return { item.cancelled = true }
    }

    func advance(by delta: TimeInterval) {
        let target = now + delta
        while let item = scheduled.filter({ !$0.cancelled && $0.deadline <= target })
            .min(by: { $0.deadline < $1.deadline }) {
            scheduled.removeAll { $0 === item }
            now = item.deadline
            item.action()
        }
        now = target
    }

    func fireCancelled() {
        let cancelled = scheduled.filter(\.cancelled)
        scheduled.removeAll { $0.cancelled }
        for item in cancelled { item.action() }
    }
}

@MainActor
private final class FakeAudioVoice: AudioVoice {
    let path: String
    var volume: Float = 0
    var loop = false
    var completion: (@MainActor () -> Void)?
    var failure: (@MainActor (String) -> Void)?
    var failPlaying = false
    private(set) var isPlaying = false
    private(set) var stopped = false

    init(path: String) { self.path = path }
    func play() throws {
        if failPlaying { throw AudioPlaybackError.start(path) }
        isPlaying = true
    }
    func stop() {
        stopped = true
        isPlaying = false
        completion = nil
        failure = nil
    }
}

@MainActor
private final class FakeAudioSession: AudioSessionControlling {
    var onEvent: (@MainActor (AudioSessionEvent) -> Void)?
    var failActivation = false
    var failDeactivation = false
    private(set) var activations = 0
    private(set) var deactivations = 0
    func activate() throws {
        if failActivation { throw AudioPlaybackError.start("session") }
        activations += 1
    }
    func deactivate() throws {
        if failDeactivation { throw AudioPlaybackError.start("session") }
        deactivations += 1
    }
}

@MainActor
private final class AudioHarness {
    let clock = FakeAudioClock()
    let session = FakeAudioSession()
    var voices = [FakeAudioVoice]()
    var errors = [String]()
    var failLoading = false
    var failPlaying = false
    lazy var service = AudioService(clock: clock, session: session, makeVoice: { [unowned self] path in
        if failLoading { throw AudioPlaybackError.preparation(path) }
        let voice = FakeAudioVoice(path: path)
        voice.failPlaying = failPlaying
        voices.append(voice)
        return voice
    }, random: { _ in 0 }, onError: { [weak self] in self?.errors.append($0) })

    func start(sounds: Bool = true, music: Bool = true) {
        service.sync(playing: true, active: true, sounds: sounds, music: music)
    }
}
