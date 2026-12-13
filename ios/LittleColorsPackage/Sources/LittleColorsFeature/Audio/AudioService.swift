import Foundation
import OSLog

/// Main-actor owner of every voice and envelope. Call `stop()` when ending the owning session.
@MainActor
final class AudioService {
    static let musicPaths = [
        "audio/raw/lullaby.wav",
        "audio/raw/lullaby_starlight.wav",
        "audio/raw/lullaby_cradle.wav",
        "audio/raw/lullaby_kalimba.wav",
        "audio/raw/lullaby_meadow.wav",
    ]

    var onPlaybackInterrupted: (() -> Void)?
    private(set) var isSpeaking = false

    private struct Fade {
        let started: TimeInterval
        let duration: TimeInterval
        let from: Float
        let to: Float

        func progress(at time: TimeInterval) -> Float {
            if time >= started + duration { return 1 }
            return Float(min(1, max(0, (time - started) / duration)))
        }

        func value(at time: TimeInterval) -> Float { from + (to - from) * progress(at: time) }
    }

    private final class Track {
        let voice: any AudioVoice
        var gain: Float = 0
        var fade: Fade?
        var outgoing = false

        init(voice: any AudioVoice, fade: Fade) {
            self.voice = voice
            self.fade = fade
        }
    }

    private let clock: any AudioClock
    private let session: any AudioSessionControlling
    private let makeVoice: (String) throws -> any AudioVoice
    private let random: (Int) -> Int
    private let onError: (String) -> Void
    private let logger = Logger(subsystem: "family.littlecolors", category: "Audio")
    private var playing = false
    private var active = false
    private var sounds = true
    private var music = true
    private var interrupted = false
    private var awaitingExplicitResume = false
    private var sessionActive = false
    private var revealSuspended = false
    private var trackIndex = -1
    private var tracks = [Track]()
    private var currentTrack: Track?
    private var cueVoice: (any AudioVoice)?
    private var pencilTrack: Track?
    private var pencilWanted = false
    private var speechVoice: (any AudioVoice)?
    private var lastTouch: TimeInterval = -.infinity
    private var speechGeneration = 0
    private var cancelSpeech: AudioCancellation?
    private var tickGeneration = 0
    private var cancelTick: AudioCancellation?

    convenience init(onError: @escaping (String) -> Void) {
        self.init(clock: SystemAudioClock(), session: AmbientAudioSession(),
                  makeVoice: { try BundledAudioVoice(path: $0) },
                  random: { Int.random(in: 0..<$0) }, onError: onError)
    }

    init(clock: any AudioClock, session: any AudioSessionControlling,
         makeVoice: @escaping (String) throws -> any AudioVoice,
         random: @escaping (Int) -> Int, onError: @escaping (String) -> Void) {
        self.clock = clock
        self.session = session
        self.makeVoice = makeVoice
        self.random = random
        self.onError = onError
        session.onEvent = { [weak self] event in self?.receive(event) }
    }

    private var eligible: Bool { playing && active && !interrupted && !awaitingExplicitResume }
    private var effectsAllowed: Bool { eligible && sounds }
    private var musicAllowed: Bool { eligible && music && !revealSuspended }

    func sync(playing: Bool, active: Bool, sounds: Bool, music: Bool) {
        self.playing = playing
        self.active = active
        self.sounds = sounds
        self.music = music
        awaitingExplicitResume = false
        if !playing { revealSuspended = false }
        reconcile()
    }

    func cue(_ cue: SoundCue) {
        guard effectsAllowed, ensureSession() else { return }
        if cue == .touch, clock.now - lastTouch < 0.45 { return }
        cueVoice?.stop()
        cueVoice = nil
        let path = "audio/raw/\(cue.rawValue).wav"
        guard let voice = open(path) else { return }
        cueVoice = voice
        voice.volume = 0.25
        voice.loop = false
        voice.completion = { [weak self, weak voice] in
            guard let self, let voice, self.cueVoice === voice else { return }
            self.cueVoice = nil
            voice.stop()
        }
        voice.failure = { [weak self, weak voice] message in
            guard let self, let voice, self.cueVoice === voice else { return }
            self.cueVoice = nil
            voice.stop()
            self.report(message)
        }
        do {
            try voice.play()
            if cue == .touch { lastTouch = clock.now }
        } catch {
            cueVoice = nil
            voice.stop()
            report("Could not play \(path): \(error.localizedDescription)")
        }
    }

    /// The board supplies actual motion, not merely a held finger.
    func pencil(_ active: Bool) {
        let wanted = active && effectsAllowed
        guard wanted != pencilWanted else { return }
        updateEnvelopes()
        pencilWanted = wanted
        if wanted, pencilTrack == nil {
            guard ensureSession(), let voice = open("audio/raw/pencil.wav") else {
                pencilWanted = false
                return
            }
            let track = Track(voice: voice, fade: fade(from: 0, to: 0.18, duration: 0.085))
            pencilTrack = track
            voice.volume = 0
            voice.loop = true
            voice.failure = { [weak self, weak track] message in
                guard let self, let track, self.pencilTrack === track else { return }
                self.clearPencil()
                self.queueTick()
                self.report(message)
            }
            do {
                try voice.play()
            } catch {
                clearPencil()
                report("Could not play audio/raw/pencil.wav: \(error.localizedDescription)")
            }
        } else if let track = pencilTrack {
            track.fade = fade(from: track.gain, to: wanted ? 0.18 : 0, duration: wanted ? 0.085 : 0.115)
        }
        queueTick()
    }

    func speak(_ relativePath: String) {
        clearSpeech()
        updateEnvelopes()
        queueTick()
        guard effectsAllowed else { return }
        let generation = speechGeneration
        cancelSpeech = clock.schedule(after: 0) { [weak self] in
            guard let self, generation == self.speechGeneration, self.effectsAllowed else { return }
            self.cancelSpeech = nil
            guard self.ensureSession(), let voice = self.open(relativePath) else { return }
            self.speechVoice = voice
            voice.volume = 0.25
            voice.loop = false
            voice.completion = { [weak self] in self?.finishSpeech(generation: generation) }
            voice.failure = { [weak self] message in
                guard let self, generation == self.speechGeneration else { return }
                self.finishSpeech(generation: generation)
                self.report(message)
            }
            do {
                try voice.play()
                self.isSpeaking = true
                self.updateEnvelopes()
                self.queueTick()
            } catch {
                self.finishSpeech(generation: generation)
                self.report("Could not play \(relativePath): \(error.localizedDescription)")
            }
        }
    }

    func stopSpeech() {
        clearSpeech()
        updateEnvelopes()
        queueTick()
    }

    func nextDrawing() {
        clearSpeech()
        clearEffects()
        revealSuspended = false
        updateEnvelopes()
        if let currentTrack { fadeOut(currentTrack, duration: 0.65) }
        currentTrack = nil
        trackIndex = pickNextAudioTrack(total: Self.musicPaths.count, current: trackIndex, random: random)
        if musicAllowed, ensureSession() {
            startMusic()
        } else {
            clearMusic()
        }
        updateEnvelopes()
        queueTick()
    }

    func suspendForReveal() {
        clearPencil()
        guard !revealSuspended else { return }
        revealSuspended = true
        updateEnvelopes()
        for track in tracks { fadeOut(track, duration: 0.22) }
        currentTrack = nil
        queueTick()
    }

    func stop() {
        playing = false
        active = false
        revealSuspended = false
        awaitingExplicitResume = false
        stopAllPlayback()
        deactivateSession()
    }

    private func reconcile() {
        guard eligible else {
            stopAllPlayback()
            deactivateSession()
            return
        }
        if !sounds {
            clearEffects()
            clearSpeech()
        }
        if !music { clearMusic() }
        if !sounds && !music {
            deactivateSession()
        } else if ensureSession(), musicAllowed, currentTrack == nil {
            if trackIndex < 0 {
                trackIndex = pickNextAudioTrack(total: Self.musicPaths.count, current: -1, random: random)
            }
            startMusic()
        }
        updateEnvelopes()
        queueTick()
    }

    private func startMusic() {
        let path = Self.musicPaths[trackIndex]
        guard let voice = open(path) else { return }
        let track = Track(voice: voice, fade: fade(from: 0, to: 1, duration: 0.85))
        tracks.append(track)
        currentTrack = track
        voice.volume = 0
        voice.loop = true
        voice.failure = { [weak self, weak track] message in
            guard let self, let track, self.tracks.contains(where: { $0 === track }) else { return }
            self.removeMusic(track)
            self.queueTick()
            self.report(message)
        }
        do {
            try voice.play()
        } catch {
            removeMusic(track)
            report("Could not play \(path): \(error.localizedDescription)")
        }
    }

    private func fade(from: Float, to: Float, duration: TimeInterval) -> Fade {
        Fade(started: clock.now, duration: duration, from: from, to: to)
    }

    private func fadeOut(_ track: Track, duration: TimeInterval) {
        let remaining = track.outgoing
            ? max(0.001, (track.fade.map { $0.started + $0.duration } ?? clock.now) - clock.now)
            : duration
        track.outgoing = true
        track.fade = fade(from: track.gain, to: 0, duration: min(duration, remaining))
    }

    private func updateEnvelopes() {
        let time = clock.now
        let musicVolume: Float = isSpeaking ? 0.34 : 0.5
        for track in tracks {
            if let fade = track.fade {
                track.gain = fade.value(at: time)
                if fade.progress(at: time) >= 1 { track.fade = nil }
            }
            if track.outgoing && track.fade == nil {
                removeMusic(track)
            } else {
                track.voice.volume = track.gain * musicVolume
            }
        }
        if let track = pencilTrack {
            if let fade = track.fade {
                track.gain = fade.value(at: time)
                if fade.progress(at: time) >= 1 { track.fade = nil }
            }
            if !pencilWanted && track.fade == nil {
                clearPencil()
            } else {
                track.voice.volume = track.gain
            }
        }
    }

    private func queueTick() {
        cancelTick?()
        cancelTick = nil
        tickGeneration += 1
        var fades = tracks.compactMap(\.fade)
        if let fade = pencilTrack?.fade { fades.append(fade) }
        guard let remaining = fades.map({ max(0.000001, $0.started + $0.duration - clock.now) }).min() else {
            return
        }
        let generation = tickGeneration
        cancelTick = clock.schedule(after: min(0.03, remaining)) { [weak self] in
            guard let self, generation == self.tickGeneration else { return }
            self.cancelTick = nil
            self.updateEnvelopes()
            self.queueTick()
        }
    }

    private func finishSpeech(generation: Int) {
        guard generation == speechGeneration else { return }
        clearSpeech()
        updateEnvelopes()
        queueTick()
    }

    private func clearSpeech() {
        speechGeneration += 1
        cancelSpeech?()
        cancelSpeech = nil
        let previous = speechVoice
        speechVoice = nil
        isSpeaking = false
        previous?.stop()
    }

    private func clearPencil() {
        let previous = pencilTrack
        pencilTrack = nil
        pencilWanted = false
        previous?.voice.stop()
    }

    private func clearEffects() {
        clearPencil()
        let previous = cueVoice
        cueVoice = nil
        previous?.stop()
        lastTouch = -.infinity
    }

    private func removeMusic(_ track: Track) {
        tracks.removeAll { $0 === track }
        if currentTrack === track { currentTrack = nil }
        track.voice.stop()
    }

    private func clearMusic() {
        let previous = tracks
        tracks.removeAll()
        currentTrack = nil
        for track in previous { track.voice.stop() }
    }

    private func stopAllPlayback() {
        tickGeneration += 1
        cancelTick?()
        cancelTick = nil
        clearSpeech()
        clearEffects()
        clearMusic()
    }

    private func ensureSession() -> Bool {
        if sessionActive { return true }
        do {
            try session.activate()
            sessionActive = true
            return true
        } catch {
            report("Could not activate audio: \(error.localizedDescription)")
            return false
        }
    }

    private func deactivateSession() {
        guard sessionActive else { return }
        sessionActive = false
        do {
            try session.deactivate()
        } catch {
            report("Could not deactivate audio: \(error.localizedDescription)")
        }
    }

    private func open(_ path: String) -> (any AudioVoice)? {
        do {
            return try makeVoice(path)
        } catch {
            report("Could not load \(path): \(error.localizedDescription)")
            return nil
        }
    }

    private func report(_ message: String) {
        logger.error("\(message, privacy: .public)")
        onError(message)
    }

    private func receive(_ event: AudioSessionEvent) {
        switch event {
        case .interruptionBegan:
            interrupted = true
            stopAllPlayback()
            deactivateSession()
            onPlaybackInterrupted?()
        case .interruptionEnded(let shouldResume):
            interrupted = false
            awaitingExplicitResume = !shouldResume
            reconcile()
        case .routeLost:
            awaitingExplicitResume = true
            stopAllPlayback()
            deactivateSession()
            onPlaybackInterrupted?()
        }
    }
}
