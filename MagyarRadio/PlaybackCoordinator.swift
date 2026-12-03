import Foundation
import MediaPlayer

/// Single owner of "what is playing right now".
///
/// Radio and podcast are two independent `AVPlayer`s; without a referee they
/// happily mix into the same output device. Every start goes through here so
/// the other source is stopped first, and the media keys, Control Center and
/// the sleep timer all act on whichever source is actually active.
///
/// Not `@MainActor`: `RadioPlayer` is non-isolated and has to call in
/// synchronously. Every entry point runs on the main thread — the views, the
/// hotkey monitors and the remote-command hops all guarantee it — so the
/// `assumeIsolated` bridges to `PodcastPlayer` are sound.
final class PlaybackCoordinator: ObservableObject {
    enum Source {
        case none, radio, podcast
    }

    @Published private(set) var activeSource: Source = .none

    /// 0...1, shared by both players and persisted across launches.
    @Published var volume: Float {
        didSet {
            let clamped = min(max(volume, 0), 1)
            if clamped != volume {
                volume = clamped
                return
            }
            radioPlayer?.applyVolume(clamped)
            MainActor.assumeIsolated { podcastPlayer?.applyVolume(clamped) }
            // Stored as Double: reading a Double-backed NSNumber back as
            // Float fails whenever the value isn't exactly representable,
            // which would silently reset the volume on the next launch.
            UserDefaults.standard.set(Double(clamped), forKey: Self.volumeKey)
        }
    }

    private static let volumeKey = "playbackVolume"

    weak var radioPlayer: RadioPlayer?
    weak var podcastPlayer: PodcastPlayer?

    /// Only the targets this instance registered, so `deinit` can't tear down
    /// commands belonging to anything else in the process.
    private var commandTargets: [(MPRemoteCommand, Any)] = []

    init() {
        // `object(forKey:)` rather than `double(forKey:)`: the latter returns 0
        // for a missing key, which would start every fresh install muted.
        if let stored = UserDefaults.standard.object(forKey: Self.volumeKey) as? Double {
            volume = Float(min(max(stored, 0), 1))
        } else {
            volume = 1.0
        }
    }

    func connect(radioPlayer: RadioPlayer, podcastPlayer: PodcastPlayer) {
        self.radioPlayer = radioPlayer
        self.podcastPlayer = podcastPlayer
        radioPlayer.coordinator = self
        MainActor.assumeIsolated {
            podcastPlayer.coordinator = self
            podcastPlayer.applyVolume(volume)
        }
        radioPlayer.applyVolume(volume)
        setupRemoteCommands()
    }

    // MARK: - Handoff

    /// Called by `RadioPlayer` before it starts. Pauses the podcast rather than
    /// stopping it, so the listener keeps their place in the episode.
    func radioWillStart() {
        MainActor.assumeIsolated {
            if podcastPlayer?.isPlaying == true { podcastPlayer?.pause() }
        }
        activeSource = .radio
    }

    /// Called by `PodcastPlayer` before it starts. The radio is a live stream
    /// with nothing to return to, so it is stopped outright and its connection
    /// released.
    func podcastWillStart() {
        radioPlayer?.stop()
        activeSource = .podcast
    }

    func didStop(_ source: Source) {
        if activeSource == source { activeSource = .none }
    }

    // MARK: - Commands acting on the active source

    func pauseActive() {
        switch activeSource {
        case .radio: radioPlayer?.pause()
        case .podcast: MainActor.assumeIsolated { podcastPlayer?.pause() }
        case .none: break
        }
    }

    func resumeActive() {
        switch activeSource {
        case .radio: radioPlayer?.resume()
        case .podcast: MainActor.assumeIsolated { podcastPlayer?.resume() }
        case .none: break
        }
    }

    func togglePlayPauseActive() {
        switch activeSource {
        case .radio:
            radioPlayer?.togglePlayPause()
        case .podcast:
            MainActor.assumeIsolated {
                guard let podcastPlayer = podcastPlayer else { return }
                if podcastPlayer.isPlaying { podcastPlayer.pause() } else { podcastPlayer.resume() }
            }
        case .none:
            break
        }
    }

    // MARK: - Remote commands

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        addTarget(center.playCommand) { [weak self] in self?.resumeActive() }
        addTarget(center.pauseCommand) { [weak self] in self?.pauseActive() }
        addTarget(center.togglePlayPauseCommand) { [weak self] in self?.togglePlayPauseActive() }
    }

    /// `MPRemoteCommandCenter` makes no promise about which thread it calls
    /// back on, and every handler here ends up writing `@Published` state.
    private func addTarget(_ command: MPRemoteCommand, handler: @escaping () -> Void) {
        command.isEnabled = true
        let token = command.addTarget { _ in
            if Thread.isMainThread {
                handler()
            } else {
                DispatchQueue.main.async { handler() }
            }
            return .success
        }
        commandTargets.append((command, token))
    }

    deinit {
        for (command, token) in commandTargets {
            command.removeTarget(token)
        }
    }
}
