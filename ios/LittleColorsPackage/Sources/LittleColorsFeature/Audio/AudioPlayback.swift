import AVFAudio
import Foundation
import OSLog

typealias AudioCancellation = @MainActor () -> Void

@MainActor
protocol AudioClock: AnyObject {
    var now: TimeInterval { get }
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> AudioCancellation
}

@MainActor
final class SystemAudioClock: AudioClock {
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> AudioCancellation {
        let task = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(max(0, delay)))
            } catch is CancellationError {
                return
            } catch {
                Logger(subsystem: "family.littlecolors", category: "Audio")
                    .error("Audio clock failed: \(error.localizedDescription, privacy: .public)")
                return
            }
            guard !Task.isCancelled else { return }
            action()
        }
        return { task.cancel() }
    }
}

@MainActor
protocol AudioVoice: AnyObject {
    var volume: Float { get set }
    var loop: Bool { get set }
    var completion: (@MainActor () -> Void)? { get set }
    var failure: (@MainActor (String) -> Void)? { get set }
    func play() throws
    func stop()
}

enum AudioPlaybackError: LocalizedError {
    case preparation(String)
    case start(String)

    var errorDescription: String? {
        switch self {
        case .preparation(let path): "Could not decode or prepare audio: \(path)"
        case .start(let path): "Could not start audio: \(path)"
        }
    }
}

@MainActor
final class BundledAudioVoice: NSObject, AudioVoice, AVAudioPlayerDelegate {
    private let player: AVAudioPlayer
    private let path: String
    var completion: (@MainActor () -> Void)?
    var failure: (@MainActor (String) -> Void)?

    var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }
    var loop: Bool {
        get { player.numberOfLoops == -1 }
        set { player.numberOfLoops = newValue ? -1 : 0 }
    }
    var duration: TimeInterval { player.duration }
    var currentTime: TimeInterval { player.currentTime }
    var isPlaying: Bool { player.isPlaying }

    convenience init(path: String) throws {
        try self.init(player: AVAudioPlayer(contentsOf: ArtworkCatalog.resourceURL(path)), path: path)
    }

    convenience init(data: Data, path: String) throws {
        try self.init(player: AVAudioPlayer(data: data), path: path)
    }

    private init(player: AVAudioPlayer, path: String) throws {
        self.path = path
        self.player = player
        super.init()
        guard player.duration.isFinite, player.duration > 0, player.prepareToPlay() else {
            throw AudioPlaybackError.preparation(path)
        }
        player.delegate = self
    }

    func play() throws {
        guard player.play() else { throw AudioPlaybackError.start(path) }
    }

    func stop() {
        completion = nil
        failure = nil
        player.delegate = nil
        player.stop()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if flag {
                completion?()
            } else {
                failure?("Audio playback did not finish successfully: \(path)")
            }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        let description = error?.localizedDescription ?? "Unknown decoder error"
        Task { @MainActor [weak self] in
            guard let self else { return }
            failure?("Could not decode \(path): \(description)")
        }
    }
}

enum AudioSessionEvent: Sendable {
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case routeLost
}

@MainActor
protocol AudioSessionControlling: AnyObject {
    var onEvent: (@MainActor (AudioSessionEvent) -> Void)? { get set }
    func activate() throws
    func deactivate() throws
}

@MainActor
final class AmbientAudioSession: AudioSessionControlling {
    private let session: AVAudioSession
    private var observations: AudioSessionObservations?
    var onEvent: (@MainActor (AudioSessionEvent) -> Void)?

    init(session: AVAudioSession = .sharedInstance(), center: NotificationCenter = .default) {
        self.session = session
        observations = AudioSessionObservations(session: session, center: center) { [weak self] event in
            self?.onEvent?(event)
        }
    }

    func activate() throws {
        try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
    }

    func deactivate() throws {
        try session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}

private final class AudioSessionObservations {
    private let center: NotificationCenter
    private var tokens = [NSObjectProtocol]()

    init(session: AVAudioSession, center: NotificationCenter = .default,
         onEvent: @escaping @MainActor (AudioSessionEvent) -> Void) {
        self.center = center
        tokens.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                         object: session, queue: .main) { notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let event: AudioSessionEvent
            switch type {
            case .began: event = .interruptionBegan
            case .ended:
                let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                event = .interruptionEnded(shouldResume:
                    AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume))
            @unknown default: return
            }
            Task { @MainActor in onEvent(event) }
        })
        tokens.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                         object: session, queue: .main) { notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            Task { @MainActor in onEvent(.routeLost) }
        })
    }

    deinit {
        for token in tokens { center.removeObserver(token) }
    }
}

func pickNextAudioTrack(total: Int, current: Int, random: (Int) -> Int) -> Int {
    guard total > 1 else { return 0 }
    if !(0..<total).contains(current) { return min(total - 1, max(0, random(total))) }
    return (current + 1 + min(total - 2, max(0, random(total - 1)))) % total
}
