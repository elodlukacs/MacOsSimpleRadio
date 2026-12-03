import AVFoundation
import Combine
import MediaPlayer

final class RadioPlayer: NSObject, ObservableObject, AVPlayerItemMetadataOutputPushDelegate {
    @Published var isPlaying = false
    @Published var currentStation: RadioStation?
    @Published var nowPlayingTitle: String?
    @Published var connectionState: ConnectionState = .idle

    enum ConnectionState {
        case idle, connecting, connected, error(String)
    }

    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var statusObserver: NSKeyValueObservation?
    private var timeControlObserver: NSKeyValueObservation?
    /// Guards against an endless primary → fallback → primary retry loop when
    /// both URLs for a station are down.
    private var didTryFallback = false
    private var volume: Float = 1.0

    /// Set by `PlaybackCoordinator.connect` — it owns the remote commands and
    /// stops the podcast before the radio starts.
    weak var coordinator: PlaybackCoordinator?

    deinit {
        statusObserver?.invalidate()
        timeControlObserver?.invalidate()
        player?.pause()
    }

    func applyVolume(_ newValue: Float) {
        volume = newValue
        player?.volume = newValue
    }

    func play(station: RadioStation) {
        stop()
        coordinator?.radioWillStart()

        currentStation = station
        connectionState = .connecting
        didTryFallback = false

        let item = AVPlayerItem(url: station.streamURL)
        playerItem = item

        // Set up metadata output
        let metadataOutput = AVPlayerItemMetadataOutput(identifiers: nil)
        metadataOutput.setDelegate(self, queue: .main)
        item.add(metadataOutput)

        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.volume = volume
        player = avPlayer

        observePlayerItem(item, station: station)

        avPlayer.play()
        isPlaying = true
        updateNowPlayingInfo()

        UserDefaults.standard.set(station.id, forKey: "lastStationId")
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func resume() {
        // After `stop()` there is no player left, so restart the last station
        // rather than silently doing nothing.
        guard let player = player else {
            if let station = currentStation {
                play(station: station)
            }
            return
        }
        coordinator?.radioWillStart()
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func stop() {
        player?.pause()
        statusObserver?.invalidate()
        timeControlObserver?.invalidate()
        statusObserver = nil
        timeControlObserver = nil
        player = nil
        playerItem = nil
        isPlaying = false
        nowPlayingTitle = nil
        connectionState = .idle
        didTryFallback = false

        coordinator?.didStop(.radio)

        // Otherwise Control Center keeps advertising a station that stopped.
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    // MARK: - AVPlayerItemMetadataOutputPushDelegate

    func metadataOutput(_ output: AVPlayerItemMetadataOutput,
                        didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
                        from track: AVPlayerItemTrack?) {
        // Only title-bearing items matter. Previously every item spawned its own
        // Task, so `nowPlayingTitle` ended up as whichever one finished last —
        // often a stream URL or bitrate field rather than the song.
        let titleIdentifiers: Set<AVMetadataIdentifier> = [
            .commonIdentifierTitle,
            .icyMetadataStreamTitle,
            .id3MetadataTitleDescription,
            .quickTimeMetadataTitle
        ]

        let titleItems = groups
            .flatMap { $0.items }
            .filter { identifier in
                guard let id = identifier.identifier else { return false }
                return titleIdentifiers.contains(id)
            }

        guard !titleItems.isEmpty else { return }

        Task { @MainActor in
            for item in titleItems {
                if let title = try? await item.load(.stringValue),
                   !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.nowPlayingTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.updateNowPlayingInfo()
                }
            }
        }
    }

    // MARK: - Private

    private func observePlayerItem(_ item: AVPlayerItem, station: RadioStation) {
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                switch item.status {
                case .readyToPlay:
                    self?.connectionState = .connected
                case .failed:
                    let message = item.error?.localizedDescription ?? "Unknown error"
                    self?.connectionState = .error(message)
                    if let fallback = station.fallbackURL, self?.didTryFallback == false {
                        self?.didTryFallback = true
                        self?.tryFallback(url: fallback)
                    }
                default:
                    break
                }
            }
        }

        timeControlObserver = player?.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            DispatchQueue.main.async {
                switch player.timeControlStatus {
                case .playing:
                    self?.isPlaying = true
                    self?.connectionState = .connected
                case .paused:
                    self?.isPlaying = false
                case .waitingToPlayAtSpecifiedRate:
                    self?.connectionState = .connecting
                @unknown default:
                    break
                }
            }
        }
    }

    private func tryFallback(url: URL) {
        statusObserver?.invalidate()
        statusObserver = nil

        let item = AVPlayerItem(url: url)
        playerItem = item

        let metadataOutput = AVPlayerItemMetadataOutput(identifiers: nil)
        metadataOutput.setDelegate(self, queue: .main)
        item.add(metadataOutput)

        player?.volume = volume
        player?.replaceCurrentItem(with: item)
        observePlayerItem(item, station: currentStation ?? .radio1)
        player?.play()
    }

    private func updateNowPlayingInfo() {
        var info = [String: Any]()
        info[MPMediaItemPropertyTitle] = nowPlayingTitle ?? currentStation?.name ?? "MagyarRádió"
        info[MPMediaItemPropertyArtist] = currentStation?.name ?? ""
        info[MPNowPlayingInfoPropertyIsLiveStream] = true
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        // macOS ignores the info dict unless playbackState is also set.
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
}
