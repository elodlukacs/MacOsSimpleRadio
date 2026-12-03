import Foundation
import AVFoundation
import Combine
import MediaPlayer

@MainActor
class PodcastPlayer: ObservableObject {
    @Published var isPlaying = false
    @Published var currentEpisode: PodcastEpisode?
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isLoading = false
    @Published var error: String?

    /// Set by `PlaybackCoordinator.connect` — it stops the radio before an
    /// episode starts and routes the media keys here while one is playing.
    weak var coordinator: PlaybackCoordinator?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var cancellables = Set<AnyCancellable>()
    private var volume: Float = 1.0
    /// Cleared by `pause()`, so pausing while an episode is still buffering
    /// isn't overridden when the item finally reports `.readyToPlay`.
    private var shouldAutoplay = false

    func applyVolume(_ newValue: Float) {
        volume = newValue
        player?.volume = newValue
    }

    func play(episode: PodcastEpisode) {
        if currentEpisode?.id == episode.id {
            if isPlaying {
                pause()
            } else {
                resume()
            }
            return
        }

        stop()
        coordinator?.podcastWillStart()
        currentEpisode = episode
        isLoading = true
        error = nil
        shouldAutoplay = true

        let playerItem = AVPlayerItem(url: episode.audioURL)
        let avPlayer = AVPlayer(playerItem: playerItem)
        avPlayer.volume = volume
        player = avPlayer

        setupTimeObserver()

        // Scoped to this item and delivered on the main queue. The previous
        // selector-based observer used `object: nil`, so it fired for any item
        // in the process, on whatever thread posted the notification.
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.currentTime = 0
                self?.shouldAutoplay = false
                self?.updateNowPlayingInfo()
            }
        }

        playerItem.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                guard let self = self else { return }
                switch status {
                case .readyToPlay:
                    self.isLoading = false
                    if self.shouldAutoplay {
                        self.player?.play()
                        self.isPlaying = true
                    }
                    // `duration.seconds` is NaN until known, and Int(NaN) traps.
                    let seconds = playerItem.duration.seconds
                    self.duration = seconds.isFinite && seconds > 0 ? seconds : 0
                    self.updateNowPlayingInfo()
                case .failed:
                    // Without this the episode sits at 0:00 with a dead play
                    // button and no explanation — a spinner that never ends.
                    self.isLoading = false
                    self.isPlaying = false
                    self.shouldAutoplay = false
                    self.error = playerItem.error?.localizedDescription
                        ?? "This episode could not be played."
                    // Next tick: `stop()` drops the cancellable that owns this
                    // very sink, which must not happen mid-delivery.
                    DispatchQueue.main.async { [weak self] in self?.stop() }
                default:
                    break
                }
            }
            .store(in: &cancellables)
    }

    func pause() {
        player?.pause()
        isPlaying = false
        shouldAutoplay = false
        updateNowPlayingInfo()
    }

    func resume() {
        guard player != nil else { return }
        coordinator?.podcastWillStart()
        shouldAutoplay = true
        player?.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func stop() {
        // Order matters: an AVPlayer must not be released while it still has a
        // periodic time observer attached.
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
        }
        timeObserver = nil

        if let endObserver = endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil

        cancellables.removeAll()

        player?.pause()
        player = nil

        currentEpisode = nil
        isPlaying = false
        shouldAutoplay = false
        currentTime = 0
        duration = 0

        coordinator?.didStop(.podcast)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    func seek(to time: TimeInterval) {
        guard time.isFinite else { return }
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        player?.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func updateNowPlayingInfo() {
        guard let episode = currentEpisode else { return }

        var info = [String: Any]()
        info[MPMediaItemPropertyTitle] = episode.title
        info[MPMediaItemPropertyArtist] = PodcastShow.balazsek.name
        info[MPNowPlayingInfoPropertyIsLiveStream] = false
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        // macOS ignores the info dict unless playbackState is also set.
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    private func setupTimeObserver() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player?.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                let seconds = time.seconds
                self?.currentTime = seconds.isFinite ? seconds : 0
            }
        }
    }
}
